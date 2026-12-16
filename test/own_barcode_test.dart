import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/barcode_repair.dart';

void main() {
  test('basılan etiket tekrar listelenmez', () async {
    final dir = Directory.systemTemp.createTempSync('printed');
    final adb = await AppDb.open(file: '${dir.path}/k.db');
    final repo = Repo(adb.db);
    await repo.saveBook(Book(title: 'A'));
    await repo.markPrinted(await repo.unprintedLabels());
    await repo.saveBook(Book(title: 'B'));
    expect((await repo.unprintedLabels()).single.title, 'B');
    expect(await repo.ownBarcodeBooks(), hasLength(2));
    await adb.close();
    dir.deleteSync(recursive: true);
  });

  test('barkodsuz kitaba numara verilir, eski etiket sırayı atlatmaz', () async {
    final dir = Directory.systemTemp.createTempSync('own');
    final adb = await AppDb.open(file: '${dir.path}/k.db');
    final repo = Repo(adb.db);
    final a = Book(title: 'A');
    await repo.saveBook(a);
    expect(a.barcode, '001000');
    await repo.saveBook(Book(title: 'Eski etiketli', barcode: '000343'));
    await adb.db.insert('books', Book(title: 'Excelden').toMap());
    await repo.assignMissingBarcodes();
    expect((await repo.books(q: 'Excelden')).single.barcode, '001001');
    await adb.close();
    dir.deleteSync(recursive: true);
  });

  test('programın verdiği barkod ayırt edilir', () {
    expect(Barcodes.isOurs(Barcodes.internal(1), ''), isTrue);
    expect(Barcodes.isOurs('9789755106823', ''), isFalse);
    expect(Barcodes.isOurs(Barcodes.internal(111118623), ''), isFalse); // eski etiket
    expect(Barcodes.isOurs('001000', ''), isTrue);
    expect(Barcodes.isOurs('000343', ''), isFalse);
    expect(Barcodes.isOurs('7480001', '748'), isTrue);
    expect(Barcodes.isOurs('7489755106823', '748'), isFalse);
  });
}
