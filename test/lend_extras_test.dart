import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/common.dart';
import 'package:kutuphane/ui/pages/lend_page.dart';

void main() {
  testWidgets('kayıtsız kitabı kaydet ve gün sayısını elle gir', (t) async {
    final f = File('${Directory.systemTemp.path}/lend_extras_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = (await t.runAsync(() => AppDb.open(file: f.path)))!;
    final repo = Repo(adb.db);
    session.login('admin');
    await t.runAsync(() => repo.saveMember(Member(firstName: 'Ali', lastName: 'Kaya', grade: '9', section: 'A', studentNo: '1')));
    await t.binding.setSurfaceSize(const Size(1300, 900));

    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder x) async {
      await t.tap(x);
      await settle();
    }

    final register = find.text('Kitabı kaydet');
    Future<void> scan(String code) async {
      await t.enterText(find.byType(TextField).first, code);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle();
    }

    await t.pumpWidget(const MaterialApp(home: Scaffold(body: LendPage())));
    await settle();
    await tap(find.text('Ali Kaya'));
    expect(register, findsNothing);

    // kaydetmeden dönülürse aynı adımda kalır
    await scan('9780000000011');
    await tap(register);
    expect(find.widgetWithText(TextField, '9780000000011'), findsOneWidget);
    await tap(find.byType(BackButton));
    expect(register, findsOneWidget);
    expect(find.text('Emanet özeti'), findsNothing);

    // kaydet -> doğrudan onay adımı
    await tap(register);
    await t.enterText(find.widgetWithText(TextField, 'Kitap adı'), 'Yeni Kitap');
    await t.scrollUntilVisible(find.text('Kaydet'), 200, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await t.ensureVisible(find.text('Kaydet'));
    await settle();
    await tap(find.text('Kaydet'));
    await settle(); // kayıt sayfasının kapanma animasyonu bitsin
    expect(find.text('Emanet özeti'), findsOneWidget);
    expect(find.text('Yeni Kitap'), findsOneWidget);

    final days = find.byKey(const Key('days'));
    final give = find.widgetWithText(FilledButton, 'KİTABI VER');
    for (final bad in ['', '0']) {
      await t.enterText(days, bad);
      await t.pump();
      expect(t.widget<FilledButton>(give).onPressed, isNull, reason: '"$bad"');
    }
    // alana tıklayınca eski sayı seçilir: yazılan rakam sona eklenmez, yerine geçer
    await t.enterText(days, '7');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    await t.tap(days);
    await t.pump();
    final sel = t.widget<TextField>(days).controller!.selection;
    expect((sel.start, sel.end), (0, 1));
    // 365 üstü de kabul edilir, uyarı yok
    await t.enterText(days, '400');
    await t.pump();
    expect(t.widget<TextField>(days).controller!.text, '400');
    expect(find.textContaining('10 günden uzun'), findsNothing);
    await t.enterText(days, '45');
    await t.pump();
    await t.ensureVisible(give);
    await tap(give);
    final loan = (await t.runAsync(() => repo.openLoans()))!.single;
    final now = DateTime.now();
    expect(ymd(loan.dueAt), ymd(now.add(const Duration(days: 45))));

    // sonraki emanette varsayılana döner
    await tap(find.text('Ali Kaya'));
    await t.runAsync(() => repo.saveBook(Book(title: 'İkinci', barcode: '9780000000028')));
    await scan('9780000000028');
    expect(t.widget<TextField>(days).controller!.text, '7');

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
