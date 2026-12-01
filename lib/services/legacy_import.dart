import 'dart:io';
import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../data/db.dart';
import '../data/repo.dart';
import '../data/school.dart';
import 'book_merge.dart';
import 'categories.dart';
import 'promotion.dart';

class LegacyResult {
  int books = 0, members = 0, loans = 0, unlinkedLoans = 0;
  @override
  String toString() =>
      'kitap=$books üye=$members emanet/iade=$loans (bağlanamayan=$unlinkedLoans)';
}

/// Eski Kitabevi (Access) veritabanından `mdb-export` ile alınmış CSV'leri içe aktarır.
/// Beklenen dosyalar: Kitap.csv, Uyeler.csv, Verme.csv, Alma.csv
class LegacyImport {
  LegacyImport(this.dir);
  final String dir;

  List<Map<String, String>> _read(String name) {
    final f = File(p.join(dir, '$name.csv'));
    if (!f.existsSync()) return [];
    final rows = csv.decode(f.readAsStringSync());
    if (rows.isEmpty) return [];
    final head = rows.first.map((e) => '$e').toList();
    return [
      for (final r in rows.skip(1))
        {for (var i = 0; i < head.length && i < r.length; i++) head[i]: '${r[i]}'.trim()}
    ];
  }

  /// "MM/dd/yy HH:mm:ss" -> DateTime (Access dışa aktarımı). Geçersiz/boş -> null.
  static DateTime? parseDate(String? s) {
    if (s == null || s.isEmpty) return null;
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2,4})(?:\s+(\d{1,2}):(\d{2}):(\d{2}))?$').firstMatch(s);
    if (m == null) return DateTime.tryParse(s);
    var y = int.parse(m[3]!);
    if (y < 100) y += y >= 70 ? 1900 : 2000;
    if (y == 1999 || y == 1899) return null; // Access'in "sadece saat" değeri
    return DateTime(y, int.parse(m[1]!), int.parse(m[2]!),
        int.parse(m[4] ?? '0'), int.parse(m[5] ?? '0'), int.parse(m[6] ?? '0'));
  }

  static String? _day(String? s) {
    final d = parseDate(s);
    return d == null ? null : ymd(d);
  }

  /// Tarih + (varsa) "Saat" sütunundaki saat bilgisi.
  static DateTime? _withTime(DateTime? day, String? timeCol) {
    if (day == null) return null;
    final t = RegExp(r'(\d{1,2}):(\d{2}):(\d{2})$').firstMatch(timeCol ?? '');
    if (t == null) return day;
    return DateTime(day.year, day.month, day.day, int.parse(t[1]!), int.parse(t[2]!), int.parse(t[3]!));
  }

  Future<LegacyResult> run() async {
    final db = AppDb.i.db;
    final res = LegacyResult();
    await db.transaction((t) async {
      // Üyeler
      // TC yalnızca eski emanetleri üyeye bağlamak için bellekte kullanılır, veritabanına YAZILMAZ.
      final memberByKey = <String, int>{}; // tc|no -> id
      final memberByTc = <String, int>{};
      for (final r in _read('Uyeler')) {
        final id = await t.insert('members', {
          'first_name': r['Adi'] ?? '',
          'last_name': r['Soyadı'] ?? r['Soyadi'] ?? '',
          'grade': School.normGrade(r['Sınıfı'] ?? ''),
          'section': School.normSection(r['Sube'] ?? ''),
          'student_no': r['Numarasi'] ?? '',
          'gender': r['Cinsiyeti'] ?? '',
          'birth_date': _day(r['DogumTarihi']),
          'phone': r['CepTelefonu'] ?? '',
          'photo_path': (r['Foto'] ?? '').isEmpty ? null : r['Foto'],
          'registered_at': _day(r['KayitTarihi']),
          // Eski program sınıfı güncellemiyordu: sınıf, kayıt tarihindeki eğitim yılına ait sayılır.
          'grade_year': Promotion.academicYear(parseDate(r['KayitTarihi']) ?? DateTime.now()),
        });
        res.members++;
        memberByKey['${r['TCKimlik']}|${r['Numarasi']}'] = id;
        final tcv = (r['TCKimlik'] ?? '').trim();
        if (tcv.length > 3) memberByTc[tcv] = id;
      }
      // Kitaplar: Kitap.Guncel eski programda tutarsızdı, stok artık emanetten hesaplanır.
      final bookByBarcode = <String, int>{};
      for (final r in _read('Kitap')) {
        final qty = int.tryParse(r['Adedi'] ?? '') ?? 1;
        final id = await t.insert('books', {
          'barcode': r['BarkodNumarasi'] ?? '',
          'title': (r['KitapAdi'] ?? '').isEmpty ? '(adsız)' : r['KitapAdi'],
          'author': r['Yazari'] ?? '',
          'publisher': r['YayinEvi'] ?? '',
          'year': r['BasimYili'] ?? '',
          'pages': r['SayfaSayisi'] ?? '',
          'category': Categories.normalize(r['Turu'] ?? ''),
          'inventory_no': r['DemirbasNumarasi'] ?? '',
          'shelf_no': r['RafNumarasi'] ?? '',
          'cabinet_no': r['DolapNumarasi'] ?? '',
          'quantity': qty < 1 ? 1 : qty,
          'description': r['Aciklama'] ?? '',
          'status': r['Durumu'] ?? '',
        });
        res.books++;
        final bc = r['BarkodNumarasi'] ?? '';
        if (bc.isNotEmpty) bookByBarcode.putIfAbsent(bc, () => id);
      }
      // Emanet geçmişi (Verme) – SonDurum=1 ise iade edilmiş.
      for (final r in _read('Verme')) {
        final loaned = _withTime(parseDate(r['AldigiTarih']), r['Saat']);
        final due = parseDate(r['GetirecegiTarih']);
        if (loaned == null || due == null) continue;
        final returned = r['SonDurum'] == '1' || r['SonDurum'] == 'True'
            ? _withTime(parseDate(r['GetirdigiTarih']), r['Get_Saat']) ?? loaned
            : null;
        final mid = memberByKey['${r['TCKimlik']}|${r['Numarasi']}'] ?? memberByTc[(r['TCKimlik'] ?? '').trim()];
        final bid = bookByBarcode[r['BarkodNumarasi'] ?? ''];
        if (mid == null || bid == null) res.unlinkedLoans++;
        await t.insert('loans', {
          'member_id': mid,
          'book_id': bid,
          'member_name': '${r['Adi']} ${r['Soyadi']}'.trim(),
          'member_class': '${r['Sinifi']}/${(r['Sube'] ?? '').toUpperCase()}',
          'member_no': r['Numarasi'] ?? '',
          'book_barcode': r['BarkodNumarasi'] ?? '',
          'book_title': r['KitapAdi'] ?? '',
          'book_author': r['Yazari'] ?? '',
          'loaned_at': iso(loaned),
          'due_at': ymd(due),
          'returned_at': returned == null ? null : iso(returned),
          'loaned_by': r['KimVerdi'] ?? '',
          'returned_by': '',
        });
        res.loans++;
      }
    });
    res.unlinkedLoans = await relinkLoans(db);
    await db.transaction(BookMerge.mergeAll);
    return res;
  }

  /// Türkçe harfe duyarlı, boşlukları sadeleştiren karşılaştırma anahtarı.
  static String normName(String s) => s
      .replaceAll('İ', 'i')
      .replaceAll('I', 'ı')
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Üyesi/kitabı bağlanmamış emanetleri sonradan bağlar: benzersiz ad-soyad eşleşmesiyle.
  /// Bağlanamayanların sayısını döndürür (kayıtlar yine de isim anlık görüntüsüyle durur).
  static Future<int> relinkLoans(Database db) async {
    final members = await db.query('members');
    final byName = <String, List<int>>{};
    for (final m in members) {
      final id = m['id'] as int;
      final n = normName('${m['first_name']} ${m['last_name']}');
      byName.putIfAbsent(n, () => []).add(id);
    }
    final books = await db.query('books', columns: ['id', 'barcode'], where: "barcode<>'' AND active=1");
    final byCode = <String, int>{};
    for (final b in books) {
      byCode.putIfAbsent(b['barcode'] as String, () => b['id'] as int);
    }
    var unlinked = 0;
    final loans = await db.query('loans', where: 'member_id IS NULL OR book_id IS NULL');
    await db.transaction((t) async {
      for (final l in loans) {
        int? mid = l['member_id'] as int?;
        if (mid == null) {
          final n = byName[normName(l['member_name'] as String)];
          if (n != null && n.length == 1) mid = n.first;
        }
        final bid = (l['book_id'] as int?) ?? byCode[l['book_barcode'] as String];
        if (mid != l['member_id'] || bid != l['book_id']) {
          await t.update('loans', {'member_id': mid, 'book_id': bid}, where: 'id=?', whereArgs: [l['id']]);
        }
        if (mid == null) unlinked++;
      }
    });
    return unlinked;
  }
}
