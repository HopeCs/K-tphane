import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/pages/members_page.dart';

void main() {
  testWidgets('aranan üye yoksa kaydetmeyi sorar', (t) async {
    final loader = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await t.runAsync(loader.load);
    final dir = Directory.systemTemp.createTempSync('msr');
    final adb = (await t.runAsync(() => AppDb.open(file: '${dir.path}/k.db')))!;
    final repo = Repo(adb.db);
    await t.binding.setSurfaceSize(const Size(1400, 1000));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: const Scaffold(body: MembersPage())));
    await settle();
    final ask = find.textContaining('Kaydetmek ister misiniz?');
    expect(ask, findsNothing); // arama boşken sorulmaz

    await t.enterText(find.byType(TextField).first, 'Ali Can Kaya');
    await settle();
    expect(ask, findsOneWidget);
    await t.tap(find.text('Üyeyi kaydet'));
    await settle();
    String field(String label) => t.widget<TextField>(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TextField, label))).controller!.text;
    expect((field('Ad'), field('Soyad')), ('Ali Can', 'Kaya'));
    await t.tap(find.text('Kaydet'));
    await settle();
    expect((await t.runAsync(() => repo.members()))!.single.fullName, 'Ali Can Kaya');
    expect(ask, findsNothing);
    expect(find.text('Düzenle'), findsOneWidget); // yeni üye seçili

    // numara aranınca numara alanı dolu gelir
    await t.enterText(find.byType(TextField).first, '1234');
    await settle();
    await t.tap(find.text('Üyeyi kaydet'));
    await settle();
    expect((field('Ad'), field('Okul numarası')), ('', '1234'));

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
    dir.deleteSync(recursive: true);
  });
}
