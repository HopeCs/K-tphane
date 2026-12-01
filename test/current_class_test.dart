import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  test('emanet listelerinde üyenin GÜNCEL sınıfı görünür', () async {
    final f = File('${Directory.systemTemp.path}/curclass_test.db');
    if (f.existsSync()) f.deleteSync();
    final db = await AppDb.open(file: f.path);
    final repo = Repo(db.db);
    final m = Member(firstName: 'Ahmet', lastName: 'Yokuş', grade: '11', section: 'R', studentNo: '1653');
    await repo.saveMember(m);
    final b = Book(title: 'Beyaz Geceler', barcode: '1');
    await repo.saveBook(b);
    await repo.lend(m, b, 7, 'x');

    expect((await repo.openLoans()).single.memberClass, '11/R'); // verildiği gün
    // aradan bir yıl geçti: üye 12. sınıfa atlatıldı
    m.grade = '12';
    await repo.saveMember(m);
    expect((await repo.openLoans()).single.memberClass, '12/R'); // artık güncel
    expect((await repo.overdueLoans()).length, 0);
    expect((await repo.loansOfMember(m.id!)).single.memberClass, '12/R');

    // mezun olunca "Mezun"
    m.graduated = true;
    await repo.saveMember(m);
    expect((await repo.openLoans()).single.memberClass, 'Mezun');

    // emanet kaydındaki anlık görüntü değişmez (geçmiş korunur)
    final raw = await db.db.query('loans');
    expect(raw.single['member_class'], '11/R');
    await db.close();
    f.deleteSync();
  });
}
