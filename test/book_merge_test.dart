import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/excel_service.dart';
import 'package:kutuphane/ui/pages/books_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const code = '9780582402461';

void main() {
  test('v6: kopyalar tek satır olur, adet toplanır, emanet korunur', () async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('mig6');
    final path = '${dir.path}/kutuphane.db';
    final old = await databaseFactoryFfi.openDatabase(path, options: OpenDatabaseOptions(version: 5, onCreate: (d, v) async {
      for (final s in AppDb.schema) {
        await d.execute(s);
      }
      Future<int> add(String title, {String barcode = code, int quantity = 1, String publisher = '', String inv = ''}) =>
          d.insert('books', {'title': title, 'barcode': barcode, 'quantity': quantity, 'publisher': publisher, 'inventory_no': inv});
      await add('The Lost World:Jurassic Park', publisher: 'Longman', inv: '12');
      await add('The Lost World: Jurassic Park');
      await add('The Lost World: Jurassic Park');
      final loaned = await add('The Lost World: Jurassic World', inv: '15');
      await add('The Lost World: Jurassic Park');
      await add('The Lost World');
      await add('The Lost World', quantity: 2);
      await add('Nutuk 1', barcode: '111111');
      await add('Nutuk 2', barcode: '111111');
      await add('Tarih II', barcode: '222222');
      await add('Tarih III', barcode: '222222');
      await add('Aynı', barcode: '');
      await add('Aynı', barcode: '');
      await d.insert('loans', {'book_id': loaned, 'loaned_at': '2026-01-01T10:00:00', 'due_at': '2026-01-08'});
    }));
    await old.close();

    final db = await AppDb.open(file: path);
    final repo = Repo(db.db);
    final copies = await repo.books(q: code, by: 'barkod');
    expect({for (final b in copies) b.title: b.quantity}, {'The Lost World': 3, 'The Lost World: Jurassic Park': 5});
    final park = copies.firstWhere((b) => b.quantity == 5);
    expect(park.publisher, 'Longman');
    expect(park.inventoryNo, '12');
    expect(park.description, contains('15'));
    expect(park.available, 4);
    expect((await repo.openLoans()).single.m['book_id'], park.id);
    expect((await repo.books()).length, 8);
    expect(File('${dir.path}/kutuphane_v5_oncesi.db').existsSync(), isTrue);

    // Excel: mevcut kitap yeni satır açmaz, adet artar
    final xl = Excel.createExcel();
    final sheet = xl[xl.getDefaultSheet()!];
    for (final r in [['BARKOD', 'KİTAP ADI'], [code, 'The Lost World: Jurassic Park']]) {
      sheet.appendRow([for (final c in r) TextCellValue(c)]);
    }
    final file = File('${dir.path}/k.xlsx')..writeAsBytesSync(xl.encode()!);
    final res = await ExcelService(repo).importBooks(file.path);
    expect((res.added, res.merged), (0, 1));
    expect((await repo.bookById(park.id!))!.quantity, 6);
    await db.close();
    dir.deleteSync(recursive: true);
  });

  testWidgets('aynı kitabı yeniden kaydedince adet artar', (t) async {
    final f = File('${Directory.systemTemp.path}/book_copy_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = (await t.runAsync(() => AppDb.open(file: f.path)))!;
    final repo = Repo(adb.db);
    await t.runAsync(() => repo.saveBook(Book(title: 'Sefiller', barcode: code, quantity: 2)));
    await t.binding.setSurfaceSize(const Size(1300, 1400));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Book? saved;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: BooksPage(newBarcode: code, newTitle: 'sefiller', onSaved: (b) => saved = b))));
    await settle();
    await t.tap(find.text('Kaydet'));
    await settle();
    await t.tap(find.text('Adedi artır'));
    await settle();
    final all = (await t.runAsync(() => repo.books()))!;
    expect(all.single.quantity, 3);
    expect(saved?.id, all.single.id);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
