import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  test('her kopya bir demirbaş no alır', () async {
    final f = File('${Directory.systemTemp.path}/inventory_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = await AppDb.open(file: f.path);
    final repo = Repo(adb.db);

    final a = Book(title: 'A', barcode: '9780000000019', inventoryNo: '7', quantity: 6);
    await repo.saveBook(a);
    expect(a.inventoryNo, '7-12');
    expect(await repo.nextInventoryNo(), '13');

    final b = Book(title: 'B', barcode: '9780000000026', inventoryNo: '13');
    await repo.saveBook(b);
    expect(b.inventoryNo, '13');

    a.quantity = 8; // sonradan eklenen kopyalar boş numaradan
    await repo.saveBook(a);
    expect(a.inventoryNo, '7-12, 14-15');

    a.quantity = 5;
    await repo.saveBook(a);
    expect(a.inventoryNo, '7-11');

    final c = Book(title: 'C', barcode: '9780000000033', inventoryNo: 'eski-A', quantity: 3);
    await repo.saveBook(c);
    expect(c.inventoryNo, 'eski-A'); // sayı olmayan yazıma dokunulmaz
    await adb.close();
  });
}
