import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  test('yazar önerisi: kayıtlı + eski liste, aynı adın yazım farkı tek', () async {
    final dir = Directory.systemTemp.createTempSync('suggest');
    final adb = await AppDb.open(file: '${dir.path}/k.db');
    final repo = Repo(adb.db);
    await repo.saveBook(Book(title: 'A', author: 'Yaşar Kemal'));
    await repo.setSetting('old_author', 'yasar kemal\nOrhan Kemal\n');
    expect(await repo.suggestions('author'), ['Yaşar Kemal', 'Orhan Kemal']);
    expect(await repo.suggestions('publisher'), isEmpty);
    await adb.close();
    dir.deleteSync(recursive: true);
  });
}
