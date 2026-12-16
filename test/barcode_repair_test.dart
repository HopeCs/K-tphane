import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/barcode_repair.dart';

void main() {
  test('ISBN matematiği', () {
    expect(Barcodes.valid13('9789750807299'), isTrue);
    expect(Barcodes.valid13('9789750807294'), isFalse);
    expect(Barcodes.valid10('0306406152'), isTrue);
    expect(Barcodes.isbn10To13('0306406152'), '9780306406157');
    expect(Barcodes.valid13(Barcodes.internal(1)), isTrue);
    expect(Barcodes.internal(1), startsWith('200000000001'));
    expect(Barcodes.isInternal(Barcodes.internal(42)), isTrue);
  });

  test('elle yazılmış barkod düzeltme', () {
    expect(Barcodes.fix('978-975-08-0729-9'), ('9789750807299', 'biçim temizlendi'));
    expect(Barcodes.fix('978 975 08 0729 9')?.$1, '9789750807299');
    expect(Barcodes.fix('9789750807299'), ('9789750807299', 'aynı')); // rakamsa dokunulmaz
    // kontrol hanesi tutmuyor (yazım hatası olabilir): bilgi kaybolmaz, sadece temizlenir
    expect(Barcodes.fix('978-975-08-0729-4')?.$1, '9789750807294');
    expect(Barcodes.fix('000251'), ('000251', 'aynı')); // okula özel kısa numara
    expect(Barcodes.fix('0-306-40615-2')?.$1, '9780306406157'); // ISBN-10 -> 13
    expect(Barcodes.fix('030640615*')?.$1, '9780306406157'); // son hane okunamamış -> hesaplanır
    expect(Barcodes.fix('Aktif Öğrenci Sayısı'), isNull);
    expect(Barcodes.fix('okul kütüphanesi sayısı'), isNull);
    expect(Barcodes.fix('13-978-05-287-1'), isNull); // düzeltilemez, elle bakılmalı
  });

  test('yer tutucular ve başlık benzerliği', () {
    for (final p in ['', '0', '00', '000', '1', 'Yok', 'yok', '-']) {
      expect(Barcodes.isPlaceholder(p), isTrue, reason: p);
    }
    expect(Barcodes.isPlaceholder('000251'), isFalse);
    expect(Barcodes.sameTitle('Robinson Crusoe', 'Robinson Curusoe'), isTrue);
    expect(Barcodes.sameTitle('16 Türk Devleti', '16 türk devleti'), isTrue);
    expect(Barcodes.sameTitle('1001 soruda işam', '1001 Soruda İslam'), isTrue);
    expect(Barcodes.sameTitle('Sanat ve İnsan', 'Cennetin Ateşi'), isFalse);
  });

  test('aynı kitap mı? (gerçek veriden örnekler)', () {
    bool same(String a, String aa, String b, String ba) => Barcodes.sameBook(a, aa, b, ba);
    // AYNI kitap sayılmalı (yazım hatası / kısaltma / eksik başlık)
    expect(same('Carol', 'Charles Dickens', 'A Christmas Carol', 'Charles Dickens'), isTrue);
    expect(same('Elephant Man', 'Tim Vicary', 'The Elephantman', 'Tim Vicary'), isTrue);
    expect(same('Frankfurt', 'Reg Wright', 'Ear Rings from Frankfurt', 'Reg Wright'), isTrue);
    expect(same('Love Story', 'Rowena Akinyemi', 'Love or Money?', 'Rowena Akinyemi'), isTrue);
    expect(same('The Death of Karen Silkwood', 'Joyce Hannam', 'The Death Of', 'Karen Silkwood'), isTrue);
    expect(same('The Fugitive', 'J.M.Dillard', 'The Chase Is On Harrison Ford Is The Fugitive', 'A NOVEL BY J. M. DILLARD'), isTrue);
    expect(same('Essential Companion', 'Mick Gammadige', 'Esentinial Compainon', 'Mick Gammidge'), isTrue);
    expect(same('Mustafa Kemal', 'Tausend Tage Mit', 'Tausend Tage Mit Mustafa Kemal', 'Nezihe Araz'), isTrue);
    expect(same('Terentius Afrikalısı', 'Coşkun Irmak', "Terentius'un Afrikası", 'Çoşkun Irmak'), isTrue);
    // FARKLI kitap kalmalı (gerçek çakışma)
    expect(same('Me', 'Mevlana', 'Öğretmen Olmak', 'Rıdvan Sadık'), isFalse);
    expect(same('İnsan Ne İle Yaşar', 'Lev Tolstoy', 'Tiryaki Sözleri', 'Cenap Şahabettin'), isFalse);
    expect(same('Edebiyat Penceresinden Bursa', '-', "Bursa'nın Gönül Sultanları", 'Mustafa Kara'), isFalse);
    expect(same('hafıza teknikleri ve hızlı öğrenme', 'zafer akıncı', 'dikkat geliştirme teknikleri', 'zafer akıncı'), isFalse);
    expect(same('Kanserle Yaşıyorum', 'nevval sevindi', 'kırık kalpli kadınlar ülkesi', 'nevval sevindi'), isFalse);
  });

  test('plan + uygulama', () async {
    final f = File('${Directory.systemTemp.path}/repair_test.db');
    if (f.existsSync()) f.deleteSync();
    final db = await AppDb.open(file: f.path);
    final repo = Repo(db.db);
    Future<Book> add(String title, String code, {int q = 1}) async {
      final b = Book(title: title, barcode: code, quantity: q);
      b.id = await db.db.insert('books', b.toMap()); // eski kirli veri: saveBook numara verirdi
      return b;
    }

    final a = await add('Kanın Sesi', '978-975-08-0729-9'); // biçim temizlenir
    final b = await add('Çile', '975-437-135-0'); // ISBN-10 -> 13
    final c1 = await add('Sanat ve İnsan', '1');
    final c2 = await add('Cennetin Ateşi', '1'); // aynı '1', farklı kitap
    final d = await add('Aktif Öğrenci Sayısı', 'Aktif Öğrenci Sayısı'); // metin -> iç barkod
    final e1 = await add('Robinson Crusoe', '9781902062167'); // aynı kitap, kopya: dokunulmaz
    final e2 = await add('Robinson Curusoe', '9781902062167');
    final g1 = await add('Yeşil Kitap', '000009');
    final g2 = await add('Kırmızı Kitap', '000009'); // aynı kodda gerçekten farklı kitap
    final junk = await add('(adsız)', '');

    // açık emanet: barkodu yeni değere uymalı
    final m = Member(firstName: 'A');
    await repo.saveMember(m);
    await repo.lend(m, c1, 7, 'x');

    final plan = await RepairPlan_for(db);
    expect(plan.assign.containsKey(junk.id), isFalse); // boş çöp kayıt dokunulmaz
    expect(plan.assign.containsKey(c1.id) || plan.assign.containsKey(c2.id), isTrue);
    expect(plan.assign.containsKey(d.id), isTrue);
    expect(plan.assign.containsKey(e1.id) || plan.assign.containsKey(e2.id), isFalse); // kopyalar sorun değil
    expect(plan.assign.length, 4); // c1, c2 (yer tutucu '1'), d (metin), g2 (çakışan)
    expect(plan.fixes.length, 2); // a (biçim), b (ISBN-10 -> 13)

    final r = await BarcodeRepair(db.db).apply();
    expect(r.assigned + r.fixed, greaterThan(3));
    final all = {for (final x in await repo.books()) x.id!: x};
    expect(all[a.id]!.barcode, '9789750807299');
    expect(Barcodes.valid13(all[d.id]!.barcode), isTrue);
    expect(all[d.id]!.barcode.startsWith('200'), isTrue);
    expect(all[b.id]!.barcode, '9789754371352'); // ISBN-10 -> 13 dönüştü
    expect(all[b.id]!.description, contains('Eski barkod: 975-437-135-0'));
    expect(all[c1.id]!.barcode == all[c2.id]!.barcode, isFalse);
    expect(all[g1.id]!.barcode == all[g2.id]!.barcode, isFalse);
    expect(all[e1.id]!.barcode, all[e2.id]!.barcode); // kopyalar aynı barkodda kaldı
    // tüm yeni barkodlar benzersiz
    final internals = all.values.map((x) => x.barcode).where((x) => x.startsWith('200')).toList();
    expect(internals.toSet().length, internals.length);
    // açık emanetin barkodu da güncellendi
    final open = await repo.openLoans();
    expect(open.single.bookBarcode, all[c1.id]!.barcode);
    expect((await repo.openLoans(barcode: all[c1.id]!.barcode)).length, 1);
    // ikinci çalıştırma: yapacak iş kalmaz
    final again = await BarcodeRepair(db.db).analyze();
    expect(again.total, 0);
    await db.close();
    f.deleteSync();
  });
}

Future<RepairPlan> RepairPlan_for(AppDb db) => BarcodeRepair(db.db).analyze();
