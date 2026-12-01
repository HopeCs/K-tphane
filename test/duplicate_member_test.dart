import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/excel_service.dart';
import 'package:kutuphane/ui/pages/member_form.dart';

void main() {
  testWidgets('kayıtlı üye ikinci kez kaydedilmez', (t) async {
    // gerçek yazı tipi: test yazı tipi geniş olduğu için açılır listeler taşar
    final loader = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await t.runAsync(loader.load);
    final dir = Directory.systemTemp.createTempSync('dupm');
    final adb = (await t.runAsync(() => AppDb.open(file: '${dir.path}/k.db')))!;
    final repo = Repo(adb.db);
    await t.runAsync(() => repo.saveMember(Member(firstName: 'Şule', lastName: 'IŞIK', studentNo: '5')));
    await t.binding.setSurfaceSize(const Size(1000, 1000));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<int> count() async => (await t.runAsync(() => repo.members()))!.length;
    var saved = 0;
    Future<void> submit(String no) async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: ThemeData(fontFamily: 'Roboto'), home: Scaffold(body: SingleChildScrollView(child: MemberForm(onSaved: (_) => saved++)))));
      await settle();
      await t.enterText(find.widgetWithText(TextField, 'Ad'), 'şule ');
      await t.enterText(find.widgetWithText(TextField, 'Soyad'), ' ışık');
      await t.enterText(find.widgetWithText(TextField, 'Okul numarası'), no);
      await t.tap(find.text('Kaydet'));
      await settle();
    }

    // aynı ad + aynı numara: uyarı var, "yine de" yok
    await submit('5');
    expect(find.text('Bu üye zaten kayıtlı'), findsOneWidget);
    expect(find.text('Yine de kaydet'), findsNothing);
    await t.tap(find.text('Tamam'));
    await settle();
    expect((saved, await count()), (0, 1));

    // aynı ad, farklı numara: başka biri olabilir, onayla kaydedilir
    await submit('6');
    expect(find.text('Bu üye zaten kayıtlı'), findsOneWidget);
    await t.tap(find.text('Yine de kaydet'));
    await settle();
    expect((saved, await count()), (1, 2));

    // Excel: kayıtlı üye atlanır
    final xl = Excel.createExcel();
    final sheet = xl[xl.getDefaultSheet()!];
    for (final r in [['TC', 'AD', 'SOYAD', 'SINIF', 'ŞUBE', 'NUMARA'], ['', 'ŞULE', 'Işık', '9', 'A', '5'], ['', 'Yeni', 'Kişi', '9', 'A', '7'], ['', 'Yeni', 'Kişi', '9', 'A', '7']]) {
      sheet.appendRow([for (final c in r) TextCellValue(c)]);
    }
    final file = File('${dir.path}/u.xlsx')..writeAsBytesSync(xl.encode()!);
    final res = (await t.runAsync(() => ExcelService(repo).importMembers(file.path)))!;
    expect((res.added, res.existing), (1, 2));

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
    dir.deleteSync(recursive: true);
  });
}
