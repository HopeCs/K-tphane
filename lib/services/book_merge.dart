import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'barcode_repair.dart';
import 'categories.dart';

/// Aynı kitabın ayrı satırlar halinde duran kopyalarını tek satırda toplar (adet = toplam).
class BookMerge {
  /// Rakam ve Roma rakamı olarak yazılmış cilt/sayı bilgisi.
  static String _numbers(String title) => RegExp(r'\d+|(?<![\p{L}])[IVX]+(?![\p{L}])', unicode: true)
      .allMatches(title)
      .map((m) => m[0])
      .join(',');

  /// Aynı barkodlu iki kayıt için: ad aynı mı (yazım farkı olabilir, cilt/sayı farkı olamaz)?
  static bool sameTitle(String a, String b) => _numbers(a) == _numbers(b) && Barcodes.sameTitle(a, b);

  static const _fill = ['author', 'publisher', 'year', 'pages', 'category', 'inventory_no', 'shelf_no', 'cabinet_no', 'description', 'status'];

  static bool _empty(Object? v) => v == null || v == '' || v == Categories.unknown;

  /// Silinen (fazla) satır sayısını döndürür. Emanetler kalan satıra bağlanır.
  static Future<int> mergeAll(DatabaseExecutor d) async {
    final byCode = <String, List<Map<String, Object?>>>{};
    for (final b in await d.query('books', where: 'active=1', orderBy: 'id')) {
      final code = (b['barcode'] as String).trim();
      if (!Barcodes.isPlaceholder(code)) byCode.putIfAbsent(code, () => []).add(b);
    }
    var removed = 0;
    for (final rows in byCode.values.where((r) => r.length > 1)) {
      // En sık yazım önde: grubun adı o olur.
      final freq = <String, int>{};
      for (final r in rows) {
        freq.update(r['title'] as String, (n) => n + 1, ifAbsent: () => 1);
      }
      rows.sort((a, b) {
        final c = freq[b['title']]!.compareTo(freq[a['title']]!);
        return c != 0 ? c : (a['id'] as int).compareTo(b['id'] as int);
      });
      final groups = <List<Map<String, Object?>>>[];
      for (final r in rows) {
        final g = groups.where((g) => sameTitle(g.first['title'] as String, r['title'] as String)).firstOrNull;
        g == null ? groups.add([r]) : g.add(r);
      }
      for (final g in groups.where((g) => g.length > 1)) {
        final keep = g.first, rest = g.skip(1).toList();
        final values = <String, Object?>{
          'quantity': g.fold<int>(0, (n, r) => n + (r['quantity'] as int)),
          for (final f in _fill)
            f: g.map((r) => r[f]).firstWhere((v) => !_empty(v), orElse: () => keep[f]),
        };
        final otherInv = {for (final r in rest) r['inventory_no'] as String}..removeAll(['', values['inventory_no']]);
        if (otherInv.isNotEmpty) {
          final note = 'Diğer demirbaş no: ${otherInv.join(', ')}';
          values['description'] = '${values['description']}'.isEmpty ? note : '${values['description']}\n$note';
        }
        await d.update('books', values, where: 'id=?', whereArgs: [keep['id']]);
        for (final r in rest) {
          await d.update('loans', {'book_id': keep['id']}, where: 'book_id=?', whereArgs: [r['id']]);
          await d.delete('books', where: 'id=?', whereArgs: [r['id']]);
          removed++;
        }
      }
    }
    return removed;
  }
}
