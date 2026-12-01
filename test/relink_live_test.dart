import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/services/legacy_import.dart';

/// Tek seferlik: HEDEF_DB'deki bağlanmamış emanetleri yeniden bağlar.
void main() {
  final target = Platform.environment['HEDEF_DB'];
  test('emanetleri yeniden bağla', () async {
    final db = await AppDb.open(file: target!);
    final before = (await db.db.rawQuery('SELECT COUNT(*) c FROM loans WHERE member_id IS NULL')).first['c'];
    final left = await LegacyImport.relinkLoans(db.db);
    // ignore: avoid_print
    print('üyesiz emanet: $before -> $left');
    await db.close();
  }, skip: target == null ? 'HEDEF_DB yok' : false);
}
