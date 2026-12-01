import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/data/school.dart';
import 'package:kutuphane/services/promotion.dart';

void main() {
  test('şube normalizasyonu', () {
    expect(School.normSection('k'), 'K');
    expect(School.normSection(' r '), 'R');
    expect(School.normSection('*'), '');
    expect(School.normSection('YOK'), '');
    expect(School.normSection('z', keepUnknown: true), 'Z');
    expect(School.normGrade('10'), '10');
    expect(School.normGrade('0'), '');
    expect(School.parseSections('a, b;k  m'), ['A', 'B', 'K', 'M']);
    expect(School.parseSections(''), School.defaultSections);
  });

  test('öğretmen: sınıf/şube yok, atlatmaya girmez, aranabilir', () async {
    final f = File('${Directory.systemTemp.path}/school_test.db');
    if (f.existsSync()) f.deleteSync();
    final db = await AppDb.open(file: f.path);
    final repo = Repo(db.db);

    final t = Member(firstName: 'Zeynep', lastName: 'Hoca', kind: 'ogretmen', grade: '10', section: 'a', studentNo: '55', birthDate: '1980-01-01', photoPath: '/x.png', registeredAt: '2023-10-01');
    await repo.saveMember(t);
    expect(t.studentNo, ''); // öğretmende numara, doğum tarihi, fotoğraf tutulmaz
    expect(t.birthDate, isNull);
    expect(t.photoPath, isNull);
    expect(t.grade, '');
    expect(t.section, '');
    expect(t.classLabel, 'Öğretmen');
    await db.db.update('members', {'grade_year': 2023}, where: 'id=?', whereArgs: [t.id]);

    final s = Member(firstName: 'Ali', lastName: 'Veli', grade: '9', section: 'k');
    await repo.saveMember(s);
    expect(s.section, 'K');
    expect(s.classLabel, '9/K');

    final r = await Promotion.run(db.db, now: DateTime(2026, 11, 1));
    expect(r.any, isFalse); // öğretmen etkilenmedi, öğrenci aynı yıl
    expect((await repo.memberById(t.id!))!.graduated, isFalse);

    expect((await repo.members(kind: 'ogretmen')).single.firstName, 'Zeynep');
    expect((await repo.members(kind: 'ogrenci')).single.firstName, 'Ali');
    expect((await repo.members(q: '9k')).single.firstName, 'Ali'); // sınıf+şube ile arama
    expect((await repo.members()).first.isTeacher, isFalse); // öğretmenler listenin sonunda

    expect(await repo.sections(), School.defaultSections);
    await repo.setSetting('sections', 'A,B');
    expect(await repo.sections(), ['A', 'B']);
    await db.close();
    f.deleteSync();
  });
}
