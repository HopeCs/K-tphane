import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  test('kitaplar silinip yeniden girilince açık emanet bağlanır', () async {
    final f = File('${Directory.systemTemp.path}/relink_new_book_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = await AppDb.open(file: f.path);
    final repo = Repo(adb.db);
    final m = Member(firstName: 'Ali', lastName: 'Veli');
    await repo.saveMember(m);
    final old = Book(title: 'Simyacı', barcode: '9789755106823');
    await repo.saveBook(old);
    await repo.lend(m, old, 7, 'admin');
    await adb.db.delete('books');

    await repo.saveBook(Book(title: 'Bambaşka Bir Kitap', barcode: '9789755106823'));
    expect((await adb.db.query('loans')).single['book_id'], isNull);
    final b = Book(title: 'Simyacı', barcode: '9789755106823');
    await repo.saveBook(b);
    expect((await repo.bookById(b.id!))!.available, 0);

    await adb.close();
    f.deleteSync();
  });
}
