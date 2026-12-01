import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/services/categories.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const cases = {
    'ROMAN': 'Roman', 'roman': 'Roman', 'romam': 'Roman', 'rooman': 'Roman', 'oman': 'Roman', 'RomanN': 'Roman',
    'İNGİLİZCE': 'İngilizce', 'ingilizce roman': 'İngilizce', 'İngilizce6': 'İngilizce', 'İngilizce Kitap': 'İngilizce',
    'Dini': 'Din', 'dini': 'Din', 'Dini Kitaplar': 'Din', 'Din Kitabı': 'Din',
    '': 'Belirtilmedi', '-': 'Belirtilmedi', '...': 'Belirtilmedi', '128': 'Belirtilmedi', 'yok': 'Belirtilmedi',
    'Polisiye-Roman': 'Polisiye Roman', 'POLİSİYE': 'Polisiye', 'çoçuk romanı': 'Çocuk Romanı',
    'hikâye': 'Hikaye', 'HİKAYE': 'Hikaye', 'hiklaye': 'Hikaye', 'ÖYKÜ': 'Öykü', 'siir': 'Şiir',
    'DÜNYA KLASİKLERİ': 'Dünya Klasikleri', 'Dünya klasiği': 'Dünya Klasikleri',
    'İŞ VE YÖNETİM': 'İş ve Yönetim', 'Araştırma-İnceleme': 'Araştırma-İnceleme', '  bursa   tarihi ': 'Bursa Tarihi',
  };

  test('tür yazımları birleşir ve sonuç sabittir', () {
    cases.forEach((raw, want) {
      expect(Categories.normalize(raw), want, reason: raw);
      expect(Categories.normalize(want), want, reason: 'ikinci kez: $want');
    });
  });

  test('v5: türler birleşir, geçmişsiz adsız kitaplar silinir, yedek alınır', () async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('mig5');
    final path = '${dir.path}/kutuphane.db';
    final old = await databaseFactoryFfi.openDatabase(path, options: OpenDatabaseOptions(version: 4, onCreate: (d, v) async {
      for (final s in AppDb.schema) {
        await d.execute(s);
      }
      await d.insert('books', {'title': 'A', 'category': 'ROMAN'});
      await d.insert('books', {'title': '(adsız)', 'barcode': '111'});
      await d.insert('books', {'title': '  '});
      final kept = await d.insert('books', {'title': '(adsız)'});
      await d.insert('loans', {'book_id': kept, 'loaned_at': '2026-01-01T10:00:00', 'due_at': '2026-01-08'});
    }));
    await old.close();

    final db = await AppDb.open(file: path);
    final rows = await db.db.query('books', orderBy: 'id');
    expect(rows.map((r) => r['title']), ['A', '(adsız)']);
    expect(rows.first['category'], 'Roman');
    expect(File('${dir.path}/kutuphane_v4_oncesi.db').existsSync(), isTrue);

    final repo = Repo(db.db);
    await repo.saveBook(Book(title: 'B', category: 'romam'));
    expect(await repo.categories(), ['Belirtilmedi', 'Roman']);
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
