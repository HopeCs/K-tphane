import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/pages/books_page.dart';

void main() {
  testWidgets('barkod okut: yeni kayıt, kayıtlı kitap, adedi +1', (t) async {
    final f = File('${Directory.systemTemp.path}/book_scan_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = (await t.runAsync(() => AppDb.open(file: f.path)))!;
    final repo = Repo(adb.db);
    await t.binding.setSurfaceSize(const Size(1900, 1200));

    Future<void> settle() async {
      for (var k = 0; k < 6; k++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    final box = find.byKey(const Key('scan'));
    TextField field(String label) => t.widget<TextField>(find.widgetWithText(TextField, label));
    Future<void> scan(String code) async {
      await t.enterText(box, code);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle();
    }

    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text));
      await settle();
      await t.tap(find.text(text));
      await settle();
    }

    Future<List<Book>> all() async => (await t.runAsync(() => repo.books()))!;

    await t.pumpWidget(const MaterialApp(home: Scaffold(body: BooksPage())));
    await settle();
    expect(t.widget<TextField>(box).focusNode!.hasFocus, isTrue);

    // kayıtsız: barkod forma yazılır, imleç kitap adında
    await scan('9780000000019');
    expect(field('Barkod numarası').controller!.text, '9780000000019');
    expect(field('Kitap adı').focusNode!.hasFocus, isTrue);

    // Tab: barkoddan kitap adına (değneğe takılmaz)
    await t.tap(find.widgetWithText(TextField, 'Barkod numarası'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(field('Kitap adı').focusNode!.hasFocus, isTrue);

    // kaydet: belirgin bildirim, form boşalır, imleç barkod kutusuna döner
    await t.enterText(find.widgetWithText(TextField, 'Kitap adı'), 'Sefiller');
    await t.enterText(find.widgetWithText(TextField, 'Raf no'), '3');
    await t.enterText(find.widgetWithText(TextField, 'Dolap no'), '5');
    await t.enterText(find.widgetWithText(TextField, 'Türü'), 'Roman');
    await tap('Kaydet');
    expect((field('Raf no').controller!.text, field('Dolap no').controller!.text), ('3', '5')); // sonraki kitaba kalır
    expect(field('Türü').controller!.text, 'Roman');
    expect(find.text('KİTAP KAYDEDİLDİ'), findsOneWidget);
    expect(find.text('Sefiller  •  adet 1'), findsOneWidget);
    expect(field('Kitap adı').controller!.text, '');
    expect(field('Barkod numarası').controller!.text, '');
    expect(t.widget<TextField>(box).focusNode!.hasFocus, isTrue);

    expect(field('Demirbaş no').controller!.text, '2'); // demirbaş kendiliğinden ilerler

    // sıradaki kitap öncekinin üstüne yazılmaz
    await scan('9780000000026');
    await t.enterText(find.widgetWithText(TextField, 'Kitap adı'), 'Simyacı');
    await tap('Kaydet');
    expect((await all()).map((b) => b.title), unorderedEquals(['Sefiller', 'Simyacı']));
    // demirbaş 1 altta, 2 üstte
    expect(t.getTopLeft(find.text('Simyacı')).dy, lessThan(t.getTopLeft(find.text('Sefiller')).dy));
    expect(find.text('Basım yılı'), findsNothing);

    // kayıtlı (tireli yazım da bulunur): bilgiler gelir
    await scan('978-0000000019');
    expect(field('Kitap adı').controller!.text, 'Sefiller');
    expect(find.text('Zaten kayıtlı (adet 1)'), findsOneWidget);

    // Adedi +1 formdaki kaydedilmemiş değişikliği yazmaz
    await t.enterText(find.widgetWithText(TextField, 'Kitap adı'), 'Bozuk ad');
    await tap('Adedi +1');
    final s = (await all()).firstWhere((b) => b.barcode == '9780000000019');
    expect((s.title, s.quantity), ('Sefiller', 2));
    expect(find.text('ADET ARTIRILDI'), findsOneWidget);
    expect(field('Kitap adı').controller!.text, '');

    // güncelleme
    await scan('9780000000019');
    await t.enterText(find.widgetWithText(TextField, 'Yazar'), 'Victor Hugo');
    await tap('Kaydet');
    expect(find.text('KİTAP GÜNCELLENDİ'), findsOneWidget);

    // barkod değiştir: okutulan yeni numara seçili kitaba yazılır, yeni kayıt açılmaz
    await scan('9780000000026');
    await tap('Barkod değiştir');
    await scan('9780000000033');
    expect((await all()).map((b) => (b.title, b.barcode)), contains(('Simyacı', '9780000000033')));
    expect((await all()).length, 2);

    // rafta kaçıncı: demirbaş sırasıyla, adedi 2 olan iki yer kaplar
    await scan('9780000000019');
    expect(find.text('Kitabı düzenle  •  rafta 1-2. sırada'), findsOneWidget);
    await scan('9780000000033');
    expect(find.text('Kitabı düzenle  •  rafta 3. sırada'), findsOneWidget);

    // rakam olmayan okutma: reddedilir, form değişmez
    await t.enterText(find.widgetWithText(TextField, 'Kitap adı'), 'Yarım');
    await scan('abc');
    expect(find.text('BARKOD OKUNAMADI'), findsOneWidget);
    expect(field('Kitap adı').controller!.text, 'Yarım');

    // aynı barkod iki kitapta
    await t.runAsync(() => repo.saveBook(Book(title: 'Başka', barcode: '9780000000019')));
    await scan('9780000000019');
    expect(find.textContaining('Bu barkod 2 kitapta kayıtlı'), findsOneWidget);

    // barkodsuz kayıt yazdırma açmaz; "Bizim barkodlar" yalnız onu gösterir, toplu basılır
    final printed = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('net.nfet.printing'), (c) async {
      printed.add('${c.method} dynamic=${(c.arguments as Map)['dynamic']}');
      return 0;
    });
    await scan('9780000000040');
    await t.enterText(find.widgetWithText(TextField, 'Barkod numarası'), '');
    await t.enterText(find.widgetWithText(TextField, 'Kitap adı'), 'Barkodsuz');
    await tap('Kaydet');
    expect(printed, isEmpty);
    await tap('Bizim barkodlar');
    await tap('Bizim barkodları yazdır (1)');
    expect(printed, ['printPdf dynamic=false']); // dynamic=true macOS'ta dondurur

    // emanetten açılan formda barkod kutusu yok
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: Scaffold(body: BooksPage(newBarcode: '123', onSaved: (_) {}))));
    await settle();
    expect(box, findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.runAsync(adb.close);
  });
}
