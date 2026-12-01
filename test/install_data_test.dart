import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/legacy_import.dart';

/// Tek seferlik: ESKI_CSV ve HEDEF_DB verilirse eski veriyi (boş) hedef veritabanına aktarır.
void main() {
  final csvDir = Platform.environment['ESKI_CSV'];
  final target = Platform.environment['HEDEF_DB'];
  test('eski veriyi kur', () async {
    final db = await AppDb.open(file: target!);
    final repo = Repo(db.db);
    final before = (await repo.stats())['toplamKitap'] ?? 0;
    expect(before, 0, reason: 'Hedef DB boş olmalı, üzerine yazılmaz');
    final r = await LegacyImport(csvDir!).run();
    // ignore: avoid_print
    print('AKTARILDI: $r  ${await repo.stats()}');
    await db.close();
  }, skip: (csvDir == null || target == null) ? 'ESKI_CSV/HEDEF_DB yok' : false);
}
