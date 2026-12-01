import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/services/barcode_repair.dart';

/// Tek seferlik: HEDEF_DB'de barkod onarımını hesaplar (APPLY=1 ise uygular).
void main() {
  final target = Platform.environment['HEDEF_DB'];
  test('canlı veritabanında barkod onarımı', () async {
    final db = await AppDb.open(file: target!);
    final repair = BarcodeRepair(db.db);
    final plan = await repair.analyze();
    // ignore: avoid_print
    print('PLAN düzeltilecek=${plan.fixes.length} atanacak=${plan.assign.length}');
    final kinds = <String, int>{};
    for (final f in plan.fixes.values) {
      kinds[f.$3] = (kinds[f.$3] ?? 0) + 1;
    }
    // ignore: avoid_print
    print('DÜZELTME TÜRLERİ $kinds');
    final why = <String, int>{};
    for (final w in plan.assign.values) {
      final k = w.startsWith('yer tutucu') ? 'yer tutucu' : w.startsWith('barkodu yok') ? 'barkodu yok' : w.startsWith('okunamayan') ? 'okunamayan' : 'çakışan farklı kitap';
      why[k] = (why[k] ?? 0) + 1;
    }
    // ignore: avoid_print
    print('ATAMA NEDENLERİ $why');
    if (Platform.environment['APPLY'] == '1') {
      final r = await repair.apply(plan);
      // ignore: avoid_print
      print('UYGULANDI düzeltilen=${r.fixed} atanan=${r.assigned}');
      // ignore: avoid_print
      print('ATANAN_IDLER ${r.assignedIds.join(',')}');
      final again = await repair.analyze();
      // ignore: avoid_print
      print('KALAN düzeltilecek=${again.fixes.length} atanacak=${again.assign.length}');
    }
    await db.close();
  }, skip: target == null ? 'HEDEF_DB yok' : false);
}
