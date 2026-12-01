import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/stock_count.dart';
import 'package:kutuphane/ui/common.dart';
import 'package:kutuphane/ui/pages/count_page.dart';

void main() {
  testWidgets('raf sayımı: okut, bitir, okutulmayan düşer', (t) async {
    final loader = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await t.runAsync(loader.load);
    final dir = Directory.systemTemp.createTempSync('count');
    final adb = (await t.runAsync(() => AppDb.open(file: '${dir.path}/k.db')))!;
    final repo = Repo(adb.db);
    session.login('admin');
    final a = Book(title: 'Sayılan', barcode: '111111', quantity: 5);
    final b = Book(title: 'Kayıp', barcode: '222222', quantity: 2);
    final c = Book(title: 'Emanette', barcode: '333333', quantity: 3);
    await t.runAsync(() async {
      final m = Member(firstName: 'Ali', grade: '9', section: 'A', studentNo: '1');
      await repo.saveMember(m);
      for (final x in [a, b, c]) {
        await repo.saveBook(x);
      }
      await repo.lend(m, c, 7, 'admin');
    });
    await t.binding.setSurfaceSize(const Size(1300, 900));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> page() async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: ThemeData(fontFamily: 'Roboto'), home: const Scaffold(body: CountPage())));
      await settle();
    }

    Future<void> scan(String code) async {
      await t.enterText(find.byKey(const Key('countScan')), code);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle();
    }

    Future<void> tap(Finder x) async {
      await t.tap(x);
      await settle();
    }

    final finish = find.text('Sayımı bitir');
    final countField = find.byKey(const Key('countN'));
    String shown() => t.widget<TextField>(countField).controller!.text;

    await page();
    expect(t.widget<FilledButton>(find.ancestor(of: finish, matching: find.bySubtype<FilledButton>())).onPressed, isNull); // okutma yokken bitirilemez

    await scan('111111');
    await scan('111111');
    expect(shown(), '2');

    // sayfa/uygulama kapanıp açılınca sayım durur
    await page();
    await scan('111111');
    expect(shown(), '3');
    await t.enterText(countField, '4');
    await settle();

    await scan('999999');
    expect(find.text('Kitabı kaydet'), findsOneWidget);

    final plan = (await t.runAsync(() => StockCount(adb.db).plan()))!;
    expect(plan.removed.map((x) => x.title), ['Kayıp']);
    expect({for (final x in plan.changed) x.$1.title: x.$2}, {'Sayılan': 4, 'Emanette': 1});

    // onay yazılmadan uygulanmaz
    await tap(finish);
    final apply = find.widgetWithText(FilledButton, 'Bitir ve uygula');
    expect(t.widget<FilledButton>(apply).onPressed, isNull);
    await t.enterText(find.byKey(const Key('confirmDelete')), 'sil');
    await t.pump();
    await tap(apply);

    final left = {for (final x in (await t.runAsync(() => repo.books()))!) x.title: x.quantity};
    expect(left, {'Sayılan': 4, 'Emanette': 1});
    expect((await t.runAsync(() => adb.db.query('books')))!.length, 3); // düşen kitap veritabanında durur
    expect((await t.runAsync(() => StockCount(adb.db).counts()))!, isEmpty);
    expect(dir.listSync().any((f) => f.path.contains('kutuphane_sayim_oncesi_')), isTrue);

    // iptal kitaplara dokunmaz
    await page();
    await scan('111111');
    await tap(find.text('Sayımı iptal et'));
    await tap(find.text('İptal et'));
    expect((await t.runAsync(() => StockCount(adb.db).counts()))!, isEmpty);
    expect((await t.runAsync(() => repo.books()))!.length, 2);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
    dir.deleteSync(recursive: true);
  });
}
