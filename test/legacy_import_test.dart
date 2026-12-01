import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/legacy_import.dart';

void main() {
  test('tarih ayrıştırma', () {
    expect(LegacyImport.parseDate('12/30/99 03:09:39'), isNull);
    expect(LegacyImport.parseDate('03/12/19 00:00:00'), DateTime(2019, 3, 12));
    expect(LegacyImport.parseDate(''), isNull);
  });

  // Gerçek veri yalnızca bu bilgisayarda varsa çalışır (repo dışında).
  final csvDir = Platform.environment['ESKI_CSV'];
  test('eski veri aktarımı', () async {
    final f = File('${Directory.systemTemp.path}/mig_test.db');
    if (f.existsSync()) f.deleteSync();
    final db = await AppDb.open(file: f.path);
    final r = await LegacyImport(csvDir!).run();
    // ignore: avoid_print
    print(r);
    final repo = Repo(db.db);
    final s = await repo.stats();
    // ignore: avoid_print
    print(s);
    expect(r.books, greaterThan(0));
    expect(s['emanette'], 16);
    await db.close();
    f.deleteSync();
  }, skip: csvDir == null ? 'ESKI_CSV tanımlı değil' : false);
}
