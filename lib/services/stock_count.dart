import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'barcode_repair.dart';

/// Sayım bitince yapılacaklar.
class StockPlan {
  /// Hiç okutulmayan ve emanette olmayan: kayıttan düşülecek.
  final removed = <Book>[];

  /// (kitap, yeni adet)
  final changed = <(Book, int)>[];
}

/// Raf sayımı. Okutma sayıları `stock_count` tablosunda durur.
class StockCount {
  StockCount(this.db);
  final Database db;

  Future<Map<int, int>> counts() async => {
        for (final r in await db.query('stock_count')) r['book_id'] as int: r['n'] as int,
      };

  Future<void> setCount(int bookId, int n) => n <= 0
      ? db.delete('stock_count', where: 'book_id=?', whereArgs: [bookId])
      : db.insert('stock_count', {'book_id': bookId, 'n': n}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<int> add(int bookId) async {
    final n = ((await counts())[bookId] ?? 0) + 1;
    await setCount(bookId, n);
    return n;
  }

  /// Okutulan koda uyan kayıtlar (tireli/ISBN-10 yazım da bulunur).
  Future<List<Book>> matches(String raw) async {
    final codes = {raw.trim(), ?Barcodes.fix(raw)?.$1};
    final r = await db.query('books',
        where: 'active=1 AND barcode IN (${List.filled(codes.length, '?').join(',')})', whereArgs: codes.toList(), orderBy: 'id');
    return r.map(Book.fromMap).toList();
  }

  Future<StockPlan> plan([DatabaseExecutor? tx]) async {
    final d = tx ?? db;
    final plan = StockPlan();
    final counted = {for (final r in await d.query('stock_count')) r['book_id'] as int: r['n'] as int};
    final lent = {
      for (final r in await d.rawQuery('SELECT book_id, COUNT(*) n FROM loans WHERE returned_at IS NULL AND book_id IS NOT NULL GROUP BY book_id'))
        r['book_id'] as int: r['n'] as int
    };
    for (final b in (await d.query('books', where: 'active=1', orderBy: 'title COLLATE NOCASE')).map(Book.fromMap)) {
      final n = (counted[b.id] ?? 0) + (lent[b.id] ?? 0);
      if (n == 0) {
        plan.removed.add(b);
      } else if (n != b.quantity) {
        plan.changed.add((b, n));
      }
    }
    return plan;
  }

  /// Yedek alır, planı uygular, sayımı sıfırlar.
  Future<StockPlan> finish() async {
    if ((await counts()).isEmpty) throw LendException('Hiç kitap okutulmadı.');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await db.execute('VACUUM INTO ?', [p.join(p.dirname(db.path), 'kutuphane_sayim_oncesi_$stamp.db')]);
    return db.transaction((t) async {
      final result = await plan(t);
      for (final b in result.removed) {
        await t.update('books', {'active': 0}, where: 'id=?', whereArgs: [b.id]);
      }
      for (final (b, n) in result.changed) {
        await t.update('books', {'quantity': n}, where: 'id=?', whereArgs: [b.id]);
      }
      await t.delete('stock_count');
      return result;
    });
  }

  Future<void> cancel() => db.delete('stock_count');
}
