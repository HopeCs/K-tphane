import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/pages/members_page.dart';

void main() {
  testWidgets('süresi dolmamış emanet "teslim edilmedi" görünmez', (t) async {
    final loader = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await t.runAsync(loader.load);
    final dir = Directory.systemTemp.createTempSync('ls');
    final adb = (await t.runAsync(() => AppDb.open(file: '${dir.path}/k.db')))!;
    final repo = Repo(adb.db);
    late int id;
    await t.runAsync(() async {
      final m = Member(firstName: 'Ali', lastName: 'Kaya', grade: '9', section: 'A', studentNo: '1');
      await repo.saveMember(m);
      final b = Book(title: 'Kitap');
      await repo.saveBook(b);
      id = await repo.lend(m, b, 10, 'admin');
    });
    await t.binding.setSurfaceSize(const Size(1400, 1000));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> open() async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: ThemeData(fontFamily: 'Roboto'), home: const Scaffold(body: MembersPage())));
      await settle();
      await t.tap(find.text('Ali Kaya'));
      await settle();
    }

    await open();
    expect(find.text('ELİNDE'), findsOneWidget);
    expect(find.text('TESLİM EDİLMEDİ'), findsNothing);
    expect(t.widget<Text>(find.text('Kitap').last).style!.decoration, isNull);

    await t.runAsync(() => adb.db.update('loans', {'due_at': ymd(DateTime.now().subtract(const Duration(days: 2)))}, where: 'id=?', whereArgs: [id]));
    await open();
    expect(find.text('TESLİM EDİLMEDİ'), findsOneWidget);
    expect(find.text('ELİNDE'), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
    dir.deleteSync(recursive: true);
  });
}
