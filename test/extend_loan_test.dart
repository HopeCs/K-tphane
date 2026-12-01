import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/common.dart';
import 'package:kutuphane/ui/pages/return_page.dart';

void main() {
  testWidgets('süre uzatma', (t) async {
    final f = File('${Directory.systemTemp.path}/extend_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = (await t.runAsync(() => AppDb.open(file: f.path)))!;
    final repo = Repo(adb.db);
    session.login('admin');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    late int id;
    await t.runAsync(() async {
      final m = Member(firstName: 'Ali', lastName: 'Kaya', grade: '9', section: 'A', studentNo: '1');
      await repo.saveMember(m);
      final b = Book(title: 'Kitap');
      await repo.saveBook(b);
      id = await repo.lend(m, b, 10, 'admin');
    });
    await t.binding.setSurfaceSize(const Size(1300, 800));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<DateTime> due() async => (await t.runAsync(() => repo.openLoans()))!.single.dueAt;

    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ReturnPage())));
    await settle();
    await t.tap(find.text('Ali Kaya'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Süre uzat'));
    await settle();
    await t.enterText(find.byKey(const Key('extendDays')), '5');
    await t.pump();
    await t.tap(find.text('Uzat'));
    await settle();
    expect(await due(), DateTime(today.year, today.month, today.day + 15));

    // gecikmiş emanet bugünden itibaren uzar
    await t.runAsync(() => adb.db.update('loans', {'due_at': ymd(today.subtract(const Duration(days: 20)))}, where: 'id=?', whereArgs: [id]));
    await t.runAsync(() => repo.extendLoan(id, 3));
    expect(await due(), DateTime(today.year, today.month, today.day + 3));

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
