import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  test('kitap araması Türkçe harf ve büyük/küçük harf ayırmaz', () async {
    final dir = Directory.systemTemp.createTempSync('search');
    final db = await AppDb.open(file: '${dir.path}/k.db');
    final repo = Repo(db.db);
    await repo.saveBook(Book(title: 'yagmuru beklerken', author: 'tarık bugra'));
    await repo.saveBook(Book(title: 'YAĞMUR SONRASI', author: 'Sarah Jio'));
    await repo.saveBook(Book(title: 'İnce Memed', author: 'Yaşar Kemal', barcode: '123'));
    Future<int> n(String q, [String by = 'hepsi']) async => (await repo.books(q: q, by: by)).length;
    expect(await n('yağmur'), 2);
    expect(await n('YAGMUR', 'ad'), 2);
    expect(await n('buğra', 'yazar'), 1);
    expect(await n('ince'), 1);
    expect(await n('yasar kemal', 'yazar'), 1);
    expect(await n('12', 'barkod'), 1);
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
