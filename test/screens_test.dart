import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/common.dart';
import 'package:kutuphane/ui/login.dart';
import 'package:kutuphane/ui/shell.dart';
import 'package:kutuphane/ui/theme.dart';

/// Ekranları uygulama içinde çizip PNG'ye yazar (SHOT_DIR verilirse). Sahte veri kullanır.
void main() {
  final out = Platform.environment['SHOT_DIR'];
  testWidgets('ekran görüntüleri', (t) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    await t.runAsync(loader.load);
    final f = File('${Directory.systemTemp.path}/shot_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = await t.runAsync(() => AppDb.open(file: f.path));
    final repo = Repo(adb!.db);
    await t.runAsync(() async {
      await repo.ensureAdmin();
      final m1 = Member(firstName: 'Ayşe', lastName: 'Yılmaz', grade: '9', section: 'A', studentNo: '101');
      final m2 = Member(firstName: 'Mehmet', lastName: 'Demir', grade: '10', section: 'B', studentNo: '202');
      await repo.saveMember(m1);
      await repo.saveMember(m2);
      final b1 = Book(title: 'Sefiller', author: 'Victor Hugo', barcode: '9780000000011', category: 'Roman', quantity: 2);
      final b2 = Book(title: 'Simyacı', author: 'Paulo Coelho', barcode: '9780000000028', category: 'Roman');
      await repo.saveBook(b1);
      await repo.saveBook(b2);
      final id = await repo.lend(m1, b2, 7, 'admin');
      await adb.db.update('loans', {'due_at': ymd(DateTime.now().subtract(const Duration(days: 3)))}, where: 'id=?', whereArgs: [id]);
      await repo.lend(m2, b1, 7, 'admin');
    });
    await t.binding.setSurfaceSize(const Size(1320, 820));
    final key = GlobalKey();
    Widget app(Widget home) => MaterialApp(theme: Brand.theme().copyWith(textTheme: Brand.theme().textTheme.apply(fontFamily: 'Roboto')), debugShowCheckedModeBanner: false, home: RepaintBoundary(key: key, child: home));
    Future<void> shot(String name) async {
      if (out == null) return;
      await t.runAsync(() async {
        final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 1.0);
        final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
        File('$out/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
      });
    }

    await t.pumpWidget(app(const LoginScreen()));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 800)));
    await t.pump(const Duration(milliseconds: 500));
    await shot('1_login');

    session.login('admin');
    await t.pumpWidget(app(const Shell()));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 600)));
    await t.pump(const Duration(milliseconds: 300));
    await shot('2_ana');
    await t.tap(find.text('Takvim'));
    for (var k = 0; k < 6; k++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 150)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await shot('2b_takvim');
    await t.tap(find.text('Kitap Ver'));
    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 150)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    await settle();
    await shot('3a_ver_ogrenci');
    await t.enterText(find.byType(TextField).first, 'meh');
    await settle();
    await shot('3b_ver_arama');
    await t.tap(find.text('Mehmet Demir'));
    await settle();
    await shot('3c_ver_kitap');
    await t.enterText(find.byType(TextField).first, '9780000000011');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle();
    await shot('3d_ver_onay');
    await t.tap(find.text('Üyeler'));
    await settle();
    await t.tap(find.text('Ayşe Yılmaz'));
    await settle();
    await shot('6a_uyeler_detay');
    await t.tap(find.text('Üye Kaydet'));
    await settle();
    await shot('6b_uye_kaydet_ogrenci');
    await t.tap(find.text('Öğretmen').last);
    await settle();
    await shot('6c_uye_kaydet_ogretmen');
    for (final (i, name) in [(4, '4_al'), (5, '5_rapor')]) {
      await t.tap(find.text(['Ana Sayfa', 'Üye Kaydet', 'Kitap Kaydet', 'Kitap Ver', 'Kitap Al', 'Raporlar'][i]));
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 150)));
        await t.pump(const Duration(milliseconds: 100));
      }
      await shot(name);
    }
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
