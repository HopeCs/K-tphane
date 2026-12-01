import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  openLoansNoArgs();
  late AppDb adb;
  late Repo repo;
  final f = File('${Directory.systemTemp.path}/repo_test.db');

  setUp(() async {
    if (f.existsSync()) f.deleteSync();
    adb = await AppDb.open(file: f.path);
    repo = Repo(adb.db);
  });
  tearDown(() async {
    await adb.close();
    if (f.existsSync()) f.deleteSync();
  });

  test('emanet ver / stok / iade / gecikme', () async {
    final m = Member(firstName: 'Ali', lastName: 'Veli', grade: '9', section: 'A', studentNo: '12');
    await repo.saveMember(m);
    final b = Book(title: 'Kitap', barcode: '999', quantity: 1);
    await repo.saveBook(b);
    expect((await repo.bookByBarcode('999'))!.available, 1);

    final id = await repo.lend(m, b, 7, 'admin');
    expect((await repo.bookByBarcode('999'))!.available, 0);
    // tek kopya: ikinci verme reddedilir
    expect(() => repo.lend(m, b, 7, 'admin'), throwsA(isA<LendException>()));
    expect((await repo.stats())['emanette'], 1);
    expect(() => repo.deleteBook(b.id!), throwsA(isA<LendException>()));
    expect(() => repo.deleteMember(m.id!), throwsA(isA<LendException>()));

    // gecikmeyi simüle et: teslim tarihi 5 gün önce
    final past = ymd(DateTime.now().subtract(const Duration(days: 5)));
    await adb.db.update('loans', {'due_at': past});
    final open = await repo.openLoans(barcode: '999');
    expect(open.single.delayDays(), 5);
    expect((await repo.overdueLoans()).length, 1);

    await repo.returnLoan(id, 'admin');
    expect((await repo.bookByBarcode('999'))!.available, 1);
    expect((await repo.openLoans()).isEmpty, isTrue);
    final sum = (await repo.memberReadingSummary()).single;
    expect(sum['read_count'], 1);
    expect((sum['penalty'] as num).round(), 5);
    await repo.deleteBook(b.id!); // artık düşülebilir
    expect(await repo.books(), isEmpty);
  });
}

void openLoansNoArgs() {
  test('parametresiz açık emanet listesi', () async {
    final f = File('${Directory.systemTemp.path}/repo_test2.db');
    if (f.existsSync()) f.deleteSync();
    final adb = await AppDb.open(file: f.path);
    final repo = Repo(adb.db);
    final m = Member(firstName: 'A', lastName: 'B', studentNo: '1');
    await repo.saveMember(m);
    final b = Book(title: 'K', barcode: '55');
    await repo.saveBook(b);
    await repo.lend(m, b, 7, 'x');
    expect((await repo.openLoans()).length, 1);
    expect((await repo.openLoans(barcode: '55')).length, 1);
    expect((await repo.openLoans(member: '1')).length, 1);
    expect((await repo.openLoans(barcode: '55', member: '1')).length, 1);
    await adb.close();
    f.deleteSync();
  });
}
