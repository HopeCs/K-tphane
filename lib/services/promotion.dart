import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Açılışta otomatik yapılan sınıf atlatmanın sonucu (arayüz bir kez gösterip null'lar).
PromotionResult? startupPromotion;

class PromotionResult {
  PromotionResult(this.promoted, this.graduated, this.academicYear);
  final int promoted, graduated, academicYear;
  bool get any => promoted + graduated > 0;
  @override
  String toString() => '$promoted öğrenci üst sınıfa geçti, $graduated öğrenci mezun oldu ($academicYear-${academicYear + 1} eğitim yılı)';
}

/// Sınıf atlatma. Her öğrencide `grade` değerinin hangi eğitim yılına ait olduğu (`grade_year`) tutulur.
/// Güncel sınıf = sınıf + (bugünkü eğitim yılı - grade_year). 12'yi geçen mezun olur.
class Promotion {
  /// Eğitim yılı eylülde başlar: 23.11.2026 -> 2026, 15.03.2026 -> 2025.
  static int academicYear(DateTime d) => d.month >= 9 ? d.year : d.year - 1;

  static const lastGrade = 12;

  /// Sınıfı sayı olan (1-12), mezun olmayan ve eğitim yılı geride kalan öğrenciler.
  static Future<List<Map<String, Object?>>> pending(DatabaseExecutor db, {DateTime? now}) {
    final cur = academicYear(now ?? DateTime.now());
    return db.rawQuery('''SELECT id, grade, grade_year FROM members
        WHERE kind='ogrenci' AND graduated=0 AND grade_year IS NOT NULL AND grade_year < ?
          AND grade GLOB '[0-9]*' AND grade NOT GLOB '*[^0-9]*' AND CAST(grade AS INTEGER) BETWEEN 1 AND $lastGrade''', [cur]);
  }

  /// Bekleyen atlatmaları uygular (tekrar çalıştırmak zararsızdır).
  static Future<PromotionResult> run(Database db, {DateTime? now}) async {
    final cur = academicYear(now ?? DateTime.now());
    final rows = await pending(db, now: now);
    var promoted = 0, graduated = 0;
    await db.transaction((t) async {
      for (final r in rows) {
        final g = int.parse(r['grade'] as String) + (cur - (r['grade_year'] as int));
        if (g > lastGrade) {
          await t.update('members', {'graduated': 1, 'grade': '$lastGrade', 'grade_year': cur}, where: 'id=?', whereArgs: [r['id']]);
          graduated++;
        } else {
          await t.update('members', {'grade': '$g', 'grade_year': cur}, where: 'id=?', whereArgs: [r['id']]);
          promoted++;
        }
      }
    });
    return PromotionResult(promoted, graduated, cur);
  }
}
