import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/common.dart';
import 'package:kutuphane/ui/pages/lend_page.dart';
import 'package:kutuphane/ui/pages/return_page.dart';

/// Barkod okuyucu klavye gibi davranır: kodu yazar + Enter. Aynısını taklit eder.
void main() {
  testWidgets('barkodla ver ve barkodla al', (t) async {
    final f = File('${Directory.systemTemp.path}/scan_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = (await t.runAsync(() => AppDb.open(file: f.path)))!;
    final repo = Repo(adb.db);
    session.login('admin');
    await t.runAsync(() async {
      await repo.saveMember(Member(firstName: 'Ayşe', lastName: 'Yılmaz', grade: '9', section: 'A', studentNo: '101'));
      await repo.saveBook(Book(title: 'Sefiller', author: 'Victor Hugo', barcode: '9780000000011'));
    });
    await t.binding.setSurfaceSize(const Size(1300, 800));

    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 80));
      }
    }

    Future<void> scan(Finder field, String code) async {
      await t.enterText(field, code);
      await t.testTextInput.receiveAction(TextInputAction.done); // okuyucunun Enter'ı
      await settle();
    }

    await t.pumpWidget(const MaterialApp(home: Scaffold(body: LendPage())));
    await settle();

    // Adım 1: öğrenciyi isimle bul
    await t.enterText(find.byType(TextField).first, 'ayşe');
    await settle();
    expect(find.text('Ayşe Yılmaz'), findsOneWidget);
    await t.tap(find.text('Ayşe Yılmaz'));
    await settle();

    // Adım 2: yanlış barkod -> hata, aynı adımda kalır
    final scanField = find.byType(TextField).first;
    await scan(scanField, '000');
    expect(find.textContaining('bulunamadı'), findsWidgets);
    expect(find.text('Emanet özeti'), findsNothing);

    // doğru barkod -> adım 3
    await scan(scanField, '9780000000011');
    expect(find.text('Emanet özeti'), findsOneWidget);

    // Adım 3: onayla
    await t.tap(find.text('KİTABI VER'));
    await settle();
    var open = await t.runAsync(() => repo.openLoans());
    expect(open!.length, 1);
    expect(open.first.bookTitle, 'Sefiller');
    expect(find.text('1  Öğrenciyi seç'), findsOneWidget); // başa döndü

    // iade: barkod okut -> gecikme yoksa sormadan teslim alınır
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ReturnPage())));
    await settle();
    await scan(find.byType(TextField).first, '9780000000011');
    open = await t.runAsync(() => repo.openLoans());
    expect(open, isEmpty);
    expect((await t.runAsync(() => repo.bookByBarcode('9780000000011')))!.available, 1);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
