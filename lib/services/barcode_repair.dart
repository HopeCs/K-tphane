import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Barkod temizleme, ISBN dönüştürme ve benzersiz iç barkod üretme.
class Barcodes {
  // ───── ISBN / EAN matematiği
  static int _ean13Check(String d12) {
    var s = 0;
    for (var i = 0; i < 12; i++) {
      s += int.parse(d12[i]) * (i.isEven ? 1 : 3);
    }
    return (10 - s % 10) % 10;
  }

  static bool valid13(String d) => d.length == 13 && RegExp(r'^\d{13}$').hasMatch(d) && _ean13Check(d.substring(0, 12)) == int.parse(d[12]);

  static int _isbn10Check(String d9) {
    var s = 0;
    for (var i = 0; i < 9; i++) {
      s += (10 - i) * int.parse(d9[i]);
    }
    return (11 - s % 11) % 11; // 10 => 'X'
  }

  static bool valid10(String d) {
    if (!RegExp(r'^\d{9}[\dX]$').hasMatch(d)) return false;
    final c = _isbn10Check(d.substring(0, 9));
    return (c == 10 ? 'X' : '$c') == d[9];
  }

  static String isbn10To13(String d10) {
    final base = '978${d10.substring(0, 9)}';
    return '$base${_ean13Check(base)}';
  }

  /// Dahili (okula özel) barkod: GS1'in "mağaza içi kullanım" aralığı 200-299; gerçek kitap
  /// barkodlarıyla (978/979, 868/869...) asla çakışmaz. EAN-13 olarak geçerli, tarayıcı okur.
  static String internal(int seq) {
    final base = '200${seq.toString().padLeft(9, '0')}';
    return '$base${_ean13Check(base)}';
  }

  static bool isInternal(String b) => b.length == 13 && b.startsWith('200') && valid13(b);

  /// Eski etiketler 000001–000606; yeni verilen 6 haneli numaralar buradan başlar.
  static const firstLabelNo = 1000;

  /// Programın verdiği numara mı? (yeni 6 haneli, iç barkod ya da kurum kodu + 4 hane)
  static bool isOurs(String b, String prefix) =>
      (b.length == 6 && (int.tryParse(b) ?? 0) >= firstLabelNo) ||
      (isInternal(b) && b.startsWith('2000')) || // 2001…: eski etiketler
      (prefix.isNotEmpty && b.length == prefix.length + 4 && b.startsWith(prefix));

  // ───── temizleme
  /// Yer tutucu mu? ('', 0, 00, 000, 1, yok, -)
  static bool isPlaceholder(String raw) {
    final s = raw.trim().toLowerCase();
    return s.isEmpty || RegExp(r'^0+$').hasMatch(s) || s == '1' || s == 'yok' || s == '-' || s == '?';
  }

  /// Elle yazılmış barkodu düzeltir. Sadece rakamsa olduğu gibi döner.
  /// Dönüş: (yeni değer, ne yapıldı) veya null = otomatik düzeltilemez.
  static (String, String)? fix(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (RegExp(r'^\d+$').hasMatch(s)) return (s, 'aynı');
    final up = s.toUpperCase();
    final d = up.replaceAll(RegExp(r'[^0-9X]'), '');
    if (valid13(d)) return (d, 'biçim temizlendi');
    if (valid10(d)) return (isbn10To13(d), 'ISBN-10 → 13 hane');
    // "975385059-*": son hane okunamamış, 9 hane + yıldız → ISBN-10 kontrol hanesi hesaplanır
    final nine = up.replaceAll(RegExp(r'[^0-9*]'), '');
    if (RegExp(r'^\d{9}\*$').hasMatch(nine)) {
      final c = _isbn10Check(nine.substring(0, 9));
      return (isbn10To13('${nine.substring(0, 9)}${c == 10 ? 'X' : c}'), 'son hane hesaplandı');
    }
    // Kontrol hanesi tutmuyor ama ISBN uzunluğunda (10/13 rakam): yazım hatası olabilir. Bilgi kaybolmasın,
    // sadece rakamlar bırakılır; kitap yine tek bir barkodla bulunur.
    final digits = up.replaceAll(RegExp(r'[^0-9]'), '');
    if (!up.contains('*') && (digits.length == 10 || digits.length == 13)) return (digits, 'biçim temizlendi (kontrol hanesi tutmuyor)');
    return null;
  }

  // ───── başlık benzerliği (aynı kitabın yazım hataları)
  static String foldTitle(String t) => t
      .replaceAll('İ', 'i')
      .replaceAll('I', 'ı')
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ğ', 'g')
      .replaceAll('ş', 's')
      .replaceAll('ç', 'c')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('â', 'a')
      .replaceAll('î', 'i')
      .replaceAll('û', 'u')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  static int _lev(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = <int>[i];
      for (var j = 1; j <= b.length; j++) {
        cur.add([prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce((x, y) => x < y ? x : y));
      }
      prev = cur;
    }
    return prev[b.length];
  }

  static const _stop = {'the', 'and', 'for', 'bir', 'ile', 'ver', 'of', 'to', 'in', 'on', 'or'};

  static Set<String> _tokens(String t) {
    final lower = t.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
    return {
      for (final w in lower.split(RegExp(r'[^a-zçğıöşüâîû0-9]+')))
        if (foldTitle(w).length >= 3 && !_stop.contains(foldTitle(w))) foldTitle(w)
    };
  }

  /// Kelime eşleşmesi: aynı, biri diğerini içeriyor veya 1-2 harf yazım farkı.
  static bool _sameWord(String a, String b) {
    if (a == b) return true;
    final m = a.length < b.length ? a.length : b.length;
    if (m >= 5 && (a.contains(b) || b.contains(a))) return true;
    if (m >= 5 && _lev(a, b) <= 1) return true;
    return m >= 8 && _lev(a, b) <= 2;
  }

  static bool _sameAuthor(String a, String b) {
    final x = foldTitle(a), y = foldTitle(b);
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y || (x.length >= 4 && y.contains(x)) || (y.length >= 4 && x.contains(y))) return true;
    final tx = _tokens(a), ty = _tokens(b);
    return tx.intersection(ty).any((w) => w.length >= 4);
  }

  /// Aynı KİTAP mı? Yazım hataları, kısaltmalar ("Carol" / "A Christmas Carol") ve
  /// aynı yazarla ortak kelimeler aynı kitap sayılır. Gerçekten farklı kitaplar ayrı kalır.
  static bool sameBook(String titleA, String authorA, String titleB, String authorB) {
    if (sameTitle(titleA, titleB)) return true;
    final x = foldTitle(titleA), y = foldTitle(titleB);
    if (x.isEmpty || y.isEmpty) return false;
    final short = x.length <= y.length ? x : y, long = x.length <= y.length ? y : x;
    if (short.length >= 5 && long.contains(short)) return true;
    final tx = _tokens(titleA), ty = _tokens(titleB);
    if (tx.isNotEmpty && ty.isNotEmpty) {
      final inter = tx.where((a) => ty.any((b) => _sameWord(a, b))).length;
      final jac = inter / (tx.length + ty.length - inter);
      if (jac >= 0.5) return true;
      if (inter >= 1 && jac >= 0.2 && _sameAuthor(authorA, authorB)) return true;
    }
    // çok yakın yazım (uzun başlıkta daha toleranslı)
    final maxLen = x.length > y.length ? x.length : y.length;
    return _lev(x, y) <= (maxLen * 0.25).floor();
  }

  static bool sameTitle(String a, String b) {
    final x = foldTitle(a), y = foldTitle(b);
    if (x == y) return true;
    if (x.isEmpty || y.isEmpty) return false;
    final maxLen = x.length > y.length ? x.length : y.length;
    return _lev(x, y) <= (maxLen * 0.2).floor().clamp(1, 4);
  }
}

class RepairPlan {
  /// id -> (eski, yeni, açıklama): biçimi düzeltilecek veya dönüştürülecek
  final fixes = <int, (String, String, String)>{};

  /// id -> neden: yeni iç barkod atanacak
  final assign = <int, String>{};
  final titles = <int, String>{};
  int get total => fixes.length + assign.length;
}

class RepairResult {
  RepairResult(this.fixed, this.assigned, this.assignedIds);
  final int fixed, assigned;
  final List<int> assignedIds;
}

class BarcodeRepair {
  BarcodeRepair(this.db);
  final Database db;

  bool _junk(Map<String, Object?> b) => (b['title'] == '(adsız)') && (b['barcode'] as String).trim().isEmpty;

  /// Neyin değişeceğini hesaplar (veriyi değiştirmez).
  Future<RepairPlan> analyze() async {
    final plan = RepairPlan();
    final books = await db.query('books', where: 'active=1', orderBy: 'id');
    final keep = <Map<String, Object?>>[]; // temizlenmiş, gerçek barkodlu kayıtlar
    for (final b in books) {
      final id = b['id'] as int;
      final raw = (b['barcode'] as String);
      plan.titles[id] = b['title'] as String;
      if (_junk(b)) continue;
      if (Barcodes.isPlaceholder(raw)) {
        plan.assign[id] = raw.trim().isEmpty ? 'barkodu yok' : 'yer tutucu ("$raw")';
        continue;
      }
      final f = Barcodes.fix(raw);
      if (f == null) {
        plan.assign[id] = 'okunamayan barkod ("${raw.length > 30 ? '${raw.substring(0, 30)}…' : raw}")';
        continue;
      }
      if (f.$1 != raw) plan.fixes[id] = (raw, f.$1, f.$2);
      keep.add({...b, 'barcode': f.$1});
    }
    // Aynı barkod, GERÇEKTEN farklı kitaplarda mı? (yazım hatası farkları aynı kitap sayılır)
    final byCode = <String, List<Map<String, Object?>>>{};
    for (final b in keep) {
      byCode.putIfAbsent(b['barcode'] as String, () => []).add(b);
    }
    for (final e in byCode.entries) {
      if (e.value.length < 2) continue;
      final clusters = <List<Map<String, Object?>>>[];
      for (final b in e.value) {
        final c = clusters.where((c) => c.any((o) => Barcodes.sameBook(o['title'] as String, (o['author'] ?? '') as String, b['title'] as String, (b['author'] ?? '') as String))).firstOrNull;
        if (c == null) {
          clusters.add([b]);
        } else {
          c.add(b);
        }
      }
      if (clusters.length < 2) continue;
      clusters.sort((a, b) => b.length != a.length ? b.length.compareTo(a.length) : (a.first['id'] as int).compareTo(b.first['id'] as int));
      for (final c in clusters.skip(1)) {
        for (final b in c) {
          plan.assign[b['id'] as int] = 'aynı barkod farklı kitapta (${e.key})';
          plan.fixes.remove(b['id']);
        }
      }
    }
    return plan;
  }

  Future<int> _nextSeq(DatabaseExecutor d) async {
    final rows = await d.rawQuery("SELECT MAX(barcode) m FROM books WHERE length(barcode)=13 AND barcode LIKE '200%'");
    final m = rows.first['m'] as String?;
    if (m == null || !Barcodes.isInternal(m)) return 1;
    return int.parse(m.substring(3, 12)) + 1;
  }

  /// Planı uygular. Değişen eski barkodlar "Açıklama"ya not edilir; açık emanetlerin barkodu güncellenir.
  Future<RepairResult> apply([RepairPlan? plan]) async {
    final p = plan ?? await analyze();
    final assigned = <int>[];
    await db.transaction((t) async {
      for (final e in p.fixes.entries) {
        final (old, neu, why) = e.value;
        final note = why.startsWith('biçim temizlendi') ? '' : 'Eski barkod: $old';
        await _set(t, e.key, neu, note);
      }
      var seq = await _nextSeq(t);
      for (final id in p.assign.keys) {
        final b = (await t.query('books', where: 'id=?', whereArgs: [id])).first;
        final old = (b['barcode'] as String).trim();
        await _set(t, id, Barcodes.internal(seq++), old.isEmpty || Barcodes.isPlaceholder(old) ? '' : 'Eski barkod: $old');
        assigned.add(id);
      }
      // açık emanetlerdeki kitap barkodu da yeni değere uysun (iade barkodla yapılabilsin)
      await t.execute('UPDATE loans SET book_barcode=(SELECT barcode FROM books WHERE id=loans.book_id) WHERE returned_at IS NULL AND book_id IS NOT NULL');
    });
    return RepairResult(p.fixes.length, p.assign.length, assigned);
  }

  Future<void> _set(DatabaseExecutor t, int id, String code, String note) async {
    final b = (await t.query('books', columns: ['description'], where: 'id=?', whereArgs: [id])).first;
    final d = (b['description'] as String?) ?? '';
    await t.update('books', {'barcode': code, if (note.isNotEmpty) 'description': d.isEmpty ? note : '$d\n$note'}, where: 'id=?', whereArgs: [id]);
  }
}
