import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../data/school.dart';
import 'barcode_repair.dart';
import 'categories.dart';
import 'promotion.dart';
import 'reports.dart';

class ImportResult {
  int added = 0, merged = 0, skipped = 0, existing = 0, badBarcodes = 0;
  @override
  String toString() => '$added kayıt eklendi, $skipped satır atlandı.${existing > 0 ? ' $existing üye zaten kayıtlı, eklenmedi.' : ''}${merged > 0 ? ' $merged satır kayıtlı kitaba adet olarak eklendi.' : ''}${badBarcodes > 0 ? ' $badBarcodes kitabın barkodu rakam olmadığı için boş bırakıldı (Ayarlar > Barkod Onarımı ile atanır).' : ''}';
}

/// Excel (.xlsx) içe/dışa aktarım. Sütun sırası eski şablonlarla aynı.
class ExcelService {
  ExcelService(this.repo);
  final Repo repo;

  static String _cell(Data? d) {
    final v = d?.value;
    if (v == null) return '';
    if (v is TextCellValue) return v.value.text?.trim() ?? '';
    if (v is DoubleCellValue) {
      return v.value == v.value.roundToDouble() ? v.value.round().toString() : v.value.toString();
    }
    if (v is DateCellValue) return v.asDateTimeLocal().toIso8601String().substring(0, 10);
    return v.toString().trim();
  }

  /// Excel seri numarası (37539) veya metin tarihi -> yyyy-MM-dd
  static String? _date(Data? d) {
    final v = d?.value;
    if (v == null) return null;
    if (v is DateCellValue) return v.asDateTimeLocal().toIso8601String().substring(0, 10);
    final s = _cell(d);
    if (s.isEmpty) return null;
    final n = double.tryParse(s);
    if (n != null && n > 1000) {
      return DateTime(1899, 12, 30).add(Duration(days: n.round())).toIso8601String().substring(0, 10);
    }
    final m = RegExp(r'^(\d{1,2})[./](\d{1,2})[./](\d{4})$').firstMatch(s);
    if (m != null) return ymd(DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!)));
    return DateTime.tryParse(s)?.toIso8601String().substring(0, 10);
  }

  List<List<Data?>> _rows(String path) {
    final xl = Excel.decodeBytes(File(path).readAsBytesSync());
    final sheet = xl.tables.values.firstWhere((s) => s.maxRows > 0, orElse: () => xl.tables.values.first);
    return sheet.rows.skip(1).toList(); // ilk satır başlık
  }

  String _g(List<Data?> r, int i) => i < r.length ? _cell(r[i]) : '';

  /// Şablon: (TC sütunu okunmaz, boş bırakılabilir) | AD | SOYAD | SINIF | ŞUBE | NUMARA | CİNSİYET | D.TARİH | TELEFON | KAYIT TARİHİ
  Future<ImportResult> importMembers(String path, {void Function(double)? progress}) async {
    final rows = _rows(path);
    final res = ImportResult();
    final allowed = await repo.sections();
    await repo.db.transaction((t) async {
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        final name = _g(r, 1);
        if (name.isEmpty) {
          res.skipped++;
          continue;
        }
        final gc = _g(r, 3).toLowerCase();
        final teacher = gc.contains('öğret') || gc.contains('ogret');
        final m = Member(
          firstName: name,
          lastName: _g(r, 2),
          // SINIF sütununa "Öğretmen" yazılmışsa öğretmen olarak kaydedilir.
          kind: teacher ? School.kindTeacher : School.kindStudent,
          grade: teacher ? '' : School.normGrade(_g(r, 3)),
          section: teacher ? '' : School.normSection(_g(r, 4), allowed: allowed, keepUnknown: true),
          studentNo: _g(r, 5),
          gender: _g(r, 6),
          birthDate: r.length > 7 ? _date(r[7]) : null,
          phone: _g(r, 8),
          registeredAt: (r.length > 9 ? _date(r[9]) : null) ?? ymd(DateTime.now()),
          gradeYear: Promotion.academicYear(DateTime.now()), // Excel'deki sınıf = şimdiki sınıf
        );
        if ((await repo.sameName(m, t)).any((x) => Repo.samePerson(m, x))) {
          res.existing++;
          continue;
        }
        await t.insert('members', m.toMap());
        res.added++;
        if (i % 50 == 0) progress?.call((i + 1) / rows.length);
      }
    });
    return res;
  }

  /// Şablon: BARKOD | KİTAP ADI | YAZAR | YAYINEVİ | BASIM YILI | SAYFA | TÜR | DEMİRBAŞ | RAF | DOLAP | ADET | AÇIKLAMA
  Future<ImportResult> importBooks(String path, {void Function(double)? progress}) async {
    final rows = _rows(path);
    final res = ImportResult();
    await repo.db.transaction((t) async {
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        final title = _g(r, 1);
        if (title.isEmpty) {
          res.skipped++;
          continue;
        }
        // Barkod rakam olmalı; düzeltilemeyen (yazı vb.) boş bırakılır ve sayılır.
        final rawCode = _g(r, 0);
        final fx = rawCode.isEmpty ? null : Barcodes.fix(rawCode);
        final bcode = fx?.$1 ?? '';
        if (rawCode.isNotEmpty && fx == null) res.badBarcodes++;
        final b = Book(
          barcode: bcode,
          title: title,
          author: _g(r, 2),
          publisher: _g(r, 3),
          year: _g(r, 4),
          pages: _g(r, 5),
          category: Categories.normalize(_g(r, 6)),
          inventoryNo: _g(r, 7),
          shelfNo: _g(r, 8),
          cabinetNo: _g(r, 9),
          quantity: int.tryParse(_g(r, 10)) ?? 1,
          description: _g(r, 11),
        );
        final copy = await repo.findCopy(b, t);
        if (copy == null) {
          await t.insert('books', b.toMap());
          res.added++;
        } else {
          await t.update('books', {'quantity': copy.quantity + b.quantity}, where: 'id=?', whereArgs: [copy.id]);
          res.merged++;
        }
        if (i % 50 == 0) progress?.call((i + 1) / rows.length);
      }
    });
    return res;
  }

  /// Rapor tablosunu .xlsx baytlarına çevirir.
  Uint8List reportBytes(ReportData d) {
    final xl = Excel.createExcel();
    final sheet = xl[xl.getDefaultSheet() ?? 'Sheet1'];
    sheet.appendRow([for (final c in d.columns) TextCellValue(c)]);
    for (final r in d.rows) {
      sheet.appendRow([for (final c in r) TextCellValue(c)]);
    }
    return Uint8List.fromList(xl.encode()!);
  }

  static String stamp() => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
}
