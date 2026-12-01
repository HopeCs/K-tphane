import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/promotion.dart';

void main() {
  test('eğitim yılı eylülde başlar', () {
    expect(Promotion.academicYear(DateTime(2026, 11, 23)), 2026);
    expect(Promotion.academicYear(DateTime(2026, 9, 1)), 2026);
    expect(Promotion.academicYear(DateTime(2026, 8, 31)), 2025);
    expect(Promotion.academicYear(DateTime(2025, 3, 15)), 2024);
  });

  test('sınıf atlatma ve mezuniyet (kayıt tarihine göre)', () async {
    final f = File('${Directory.systemTemp.path}/promo_test.db');
    if (f.existsSync()) f.deleteSync();
    final db = await AppDb.open(file: f.path);
    final repo = Repo(db.db);

    Future<int> add(String name, String grade, String reg, {int? year}) => repo.saveMember(Member(firstName: name, grade: grade, registeredAt: reg))
        .then((id) async {
      // kayıt anındaki eğitim yılına ait sınıf (eski program verisi gibi)
      await db.db.update('members', {'grade_year': year ?? Promotion.academicYear(DateTime.parse(reg))}, where: 'id=?', whereArgs: [id]);
      return id;
    });

    final a = await add('a2024_12', '12', '2024-12-05'); // 2 yıl geçti -> mezun
    final b = await add('b2024_11', '11', '2024-12-05'); // 13 -> mezun
    final c = await add('c2024_10', '10', '2024-12-05'); // 12
    final d = await add('d2024_9', '9', '2024-12-05'); // 11
    final e = await add('e2025_11', '11', '2025-11-26'); // 12  (kullanıcının örneği)
    final g = await add('g2025_12', '12', '2025-11-26'); // mezun
    final h = await add('h2025_9', '9', '2025-11-26'); // 10
    final i = await add('i2026_9', '9', '2026-11-11'); // aynı yıl: değişmez
    final j = await add('j_yok', 'YOK', '2024-12-05'); // sayı değil: dokunulmaz
    final k = await add('k_yaz', '10', '2026-03-10'); // eğitim yılı 2025 -> 11

    final now = DateTime(2026, 11, 23);
    expect((await Promotion.pending(db.db, now: now)).length, 8);
    final r = await Promotion.run(db.db, now: now);
    expect(r.graduated, 3);
    expect(r.promoted, 5);

    Future<Member> m(int id) async => (await repo.memberById(id))!;
    expect((await m(a)).graduated, isTrue);
    expect((await m(a)).classLabel, 'Mezun');
    expect((await m(b)).graduated, isTrue);
    expect((await m(g)).graduated, isTrue);
    expect((await m(c)).grade, '12');
    expect((await m(d)).grade, '11');
    expect((await m(e)).grade, '12');
    expect((await m(e)).graduated, isFalse);
    expect((await m(h)).grade, '10');
    expect((await m(i)).grade, '9');
    expect((await m(j)).grade, 'YOK');
    expect((await m(k)).grade, '11');

    // tekrar çalıştırmak zararsız
    final r2 = await Promotion.run(db.db, now: now);
    expect(r2.any, isFalse);
    expect((await m(h)).grade, '10');

    // bir yıl sonra: 12. sınıf olan e ve c mezun olur
    final r3 = await Promotion.run(db.db, now: DateTime(2027, 10, 1));
    expect((await m(e)).graduated, isTrue);
    expect((await m(c)).graduated, isTrue);
    expect(r3.graduated, greaterThanOrEqualTo(2));

    // filtreler
    expect((await repo.members(status: 'mezun')).length, greaterThanOrEqualTo(5));
    expect((await repo.members(status: 'aktif')).every((x) => !x.graduated), isTrue);
    await db.close();
    f.deleteSync();
  });
}
