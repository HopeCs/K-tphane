import 'dart:io';
import 'dart:typed_data';
import 'package:barcode/barcode.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'reports.dart';

/// Kurum bilgisi (rapor başlığı).
class Institution {
  Institution(this.parent, this.name, this.logo);
  final String parent, name;
  final Uint8List? logo;

  static Future<Institution> load(Repo r) async {
    final path = await r.setting('logo_path');
    Uint8List? logo;
    if (path.isNotEmpty && File(path).existsSync()) {
      logo = await File(path).readAsBytes();
    } else {
      logo = (await rootBundle.load('assets/img/logo.png')).buffer.asUint8List();
    }
    return Institution(await r.setting('parent_inst', 'MİLLÎ EĞİTİM BAKANLIĞI'),
        await r.setting('inst_name', 'OKUL KÜTÜPHANESİ'), logo);
  }
}

/// Türkçe karakterli PDF üretimi (Roboto gömülü; internet gerekmez).
class PdfService {
  PdfService._(this.theme);
  final pw.ThemeData theme;

  static Future<PdfService> create() async {
    final reg = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    return PdfService._(pw.ThemeData.withFont(base: reg, bold: bold));
  }

  pw.Widget _header(Institution i, String title) => pw.Column(children: [
        pw.Row(children: [
          if (i.logo != null) pw.Image(pw.MemoryImage(i.logo!), width: 46, height: 46),
          pw.SizedBox(width: 10),
          pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Text(i.parent, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
            pw.Text(i.name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
            pw.SizedBox(height: 4),
            pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
          ])),
          pw.Text(DateFormat('dd.MM.yyyy').format(DateTime.now()), style: const pw.TextStyle(fontSize: 9)),
        ]),
        pw.Divider(),
      ]);

  Future<Uint8List> reportPdf(ReportData d, Institution inst) async {
    final doc = pw.Document(theme: theme);
    final wide = d.columns.length > 6;
    doc.addPage(pw.MultiPage(
      pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => _header(inst, d.title),
      footer: (c) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('${c.pageNumber}/${c.pagesCount}', style: const pw.TextStyle(fontSize: 8))),
      build: (_) => [
        if (d.rows.isEmpty) pw.Text('Kayıt yok.'),
        if (d.rows.isNotEmpty)
          pw.TableHelper.fromTextArray(
            headers: d.columns,
            data: d.rows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            border: pw.TableBorder.all(color: PdfColors.grey500, width: .4),
          ),
        pw.SizedBox(height: 8),
        pw.Text('Toplam: ${d.rows.length} kayıt', style: const pw.TextStyle(fontSize: 8)),
      ],
    ));
    return doc.save();
  }

  /// Kitap barkod etiketleri: A4, 3 sütun x 8 satır.
  Future<Uint8List> bookLabels(List<Book> books) async {
    final doc = pw.Document(theme: theme);
    final items = books.where((b) => b.barcode.trim().isNotEmpty).toList();
    const perPage = 24;
    for (var s = 0; s < items.length; s += perPage) {
      final chunk = items.skip(s).take(perPage).toList();
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(18),
        build: (_) => pw.Wrap(spacing: 0, runSpacing: 0, children: [
          for (final b in chunk)
            pw.Container(
              width: (PdfPageFormat.a4.width - 36) / 3,
              height: (PdfPageFormat.a4.height - 36) / 8,
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: .3)),
              child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
                pw.Text(b.title, maxLines: 1, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                pw.BarcodeWidget(
                    barcode: Barcode.code128(),
                    data: b.barcode,
                    height: 34,
                    drawText: true,
                    textStyle: const pw.TextStyle(fontSize: 8)),
              ]),
            ),
        ]),
      ));
    }
    if (items.isEmpty) doc.addPage(pw.Page(build: (_) => pw.Text('Barkodu olan kitap yok.')));
    return doc.save();
  }

  Future<void> printPdf(Uint8List bytes, String name) =>
      Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
}
