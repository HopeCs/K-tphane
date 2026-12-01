import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/common.dart';
import 'package:kutuphane/ui/pages/calendar_page.dart';

void main() {
  testWidgets('takvim: güne göre getirilecekler, teslim alma', (t) async {
    final f = File('${Directory.systemTemp.path}/calendar_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = (await t.runAsync(() => AppDb.open(file: f.path)))!;
    final repo = Repo(adb.db);
    session.login('admin');
    final today = DateTime(2026, 12, 16);
    await t.runAsync(() async {
      Future<void> loan(String name, String title, DateTime due) async {
        final m = Member(firstName: name, grade: '9', section: 'A', studentNo: name);
        await repo.saveMember(m);
        final b = Book(title: title);
        await repo.saveBook(b);
        final id = await repo.lend(m, b, 7, 'admin');
        await adb.db.update('loans', {'due_at': ymd(due)}, where: 'id=?', whereArgs: [id]);
      }

      await loan('Ali', 'Bugünkü', today);
      await loan('Veli', 'Yarınki', DateTime(2026, 12, 17));
      await loan('Ece', 'Geciken', DateTime(2026, 11, 20));
    });
    await t.binding.setSurfaceSize(const Size(1140, 700));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(MaterialApp(home: Scaffold(body: CalendarPage(today: today))));
    await settle();
    expect(find.text('Aralık 2026'), findsOneWidget);
    expect(find.text('Bugünkü'), findsOneWidget); // bugün seçili gelir
    expect(find.text('Yarınki'), findsNothing);

    await t.tap(find.byKey(const Key('day-2026-12-17')));
    await settle();
    expect(find.text('Yarınki'), findsOneWidget);
    expect(find.text('Bugünkü'), findsNothing);

    await t.tap(find.text('Gecikenler (1)'));
    await settle();
    expect(find.text('Geciken'), findsOneWidget);

    await t.tap(find.byTooltip('Önceki ay'));
    await settle();
    expect(find.text('Kasım 2026'), findsOneWidget);
    await t.tap(find.byKey(const Key('day-2026-11-20')));
    await settle();
    await t.tap(find.byTooltip('Teslim al'));
    await settle();
    await t.tap(find.widgetWithText(FilledButton, 'Teslim al'));
    await settle();
    expect((await t.runAsync(() => repo.openLoans()))!.length, 2);
    expect(find.text('Geciken'), findsNothing);
    expect(find.text('Gecikenler (0)'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
