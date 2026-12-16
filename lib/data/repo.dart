import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'db.dart';
import '../services/barcode_repair.dart';
import '../services/book_merge.dart';
import '../services/categories.dart';
import '../services/promotion.dart';
import 'models.dart';
import 'names.dart';
import 'school.dart';

int? firstInt(List<Map<String, Object?>> r) =>
    r.isEmpty || r.first.values.isEmpty ? null : r.first.values.first as int?;

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String iso(DateTime d) => d.toIso8601String().substring(0, 19);

class LendException implements Exception {
  LendException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Tüm veri erişimi burada. UI doğrudan SQL yazmaz.
class Repo {
  Repo(this.db);
  final Database db;
  static Repo get i => Repo(AppDb.i.db);

  // ───────── Ayarlar ─────────
  Future<String> setting(String key, [String def = '']) async {
    final r = await db.query('settings', where: 'key=?', whereArgs: [key]);
    return r.isEmpty ? def : r.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) => db.insert(
      'settings', {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace);

  // ───────── Kullanıcılar ─────────
  static String hash(String pw, [String? salt]) {
    salt ??= base64Url.encode(List.generate(12, (_) => Random.secure().nextInt(256)));
    final h = sha256.convert(utf8.encode('$salt:$pw')).toString();
    return '$salt:$h';
  }

  static bool verify(String pw, String stored) {
    final i = stored.indexOf(':');
    if (i < 0) return false;
    return hash(pw, stored.substring(0, i)) == stored;
  }

  /// Tek yönetici hesabı. İlk çalıştırmada eski hesaplar silinir, admin/12345 gelir;
  /// sonraki açılışlarda değiştirilen şifreye dokunulmaz.
  Future<void> ensureAdmin() async {
    if (await setting('single_admin') == '1' && (await db.query('users', limit: 1)).isNotEmpty) return;
    await db.transaction((t) async {
      await t.delete('users');
      await t.insert('users', {'username': 'admin', 'password_hash': hash('12345'), 'role': 'yonetici'});
      await t.insert('settings', {'key': 'single_admin', 'value': '1'}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<bool> login(String user, String pw) async {
    final r = await db.query('users', where: 'lower(username)=lower(?)', whereArgs: [user.trim()]);
    return r.isNotEmpty && verify(pw, r.first['password_hash'] as String);
  }

  /// Eski şifre doğruysa yenisini yazar.
  Future<bool> changePassword(String oldPw, String newPw) async {
    final r = await db.query('users', limit: 1);
    if (r.isEmpty || !verify(oldPw, r.first['password_hash'] as String)) return false;
    await db.update('users', {'password_hash': hash(newPw)}, where: 'id=?', whereArgs: [r.first['id']]);
    return true;
  }

  // ───────── Üyeler ─────────
  /// [by]: 'ad' | 'no' | 'hepsi'
  Future<List<Member>> members({String q = '', String by = 'hepsi', String? grade, String? status, String? kind}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (q.trim().isNotEmpty) {
      final like = '%${q.trim()}%';
      final folded = '%${fold(q.trim())}%';
      final name = "${_foldSql("(first_name || ' ' || last_name)")} LIKE ?";
      switch (by) {
        case 'no':
          where.add('student_no LIKE ?');
          args.add(like);
        case 'ad':
          where.add(name);
          args.add(folded);
        default:
          // ad-soyad, okul numarası veya sınıf/şube (9A, 11 K)
          where.add("($name OR student_no LIKE ? OR ${_foldSql('(grade || section)')} LIKE ? OR ${_foldSql("(grade || ' ' || section)")} LIKE ?)");
          args.addAll([folded, like, folded, folded]);
      }
    }
    if (grade != null && grade.isNotEmpty) {
      where.add('grade=?');
      args.add(grade);
    }
    // status: 'aktif' (mezun olmayanlar) | 'mezun' | null (hepsi)
    if (status == 'aktif') where.add('graduated=0');
    if (status == 'mezun') where.add('graduated=1');
    if (kind != null && kind.isNotEmpty) {
      where.add('kind=?');
      args.add(kind);
    }
    final r = await db.query('members',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args,
        orderBy: "(kind='ogretmen'), CAST(grade AS INTEGER), section, first_name, last_name");
    return r.map(Member.fromMap).toList();
  }

  /// Son eklenen üyeler (Üye Kaydet sayfasında onay için).
  Future<List<Member>> recentMembers({int limit = 8}) async =>
      (await db.query('members', orderBy: 'id DESC', limit: limit)).map(Member.fromMap).toList();

  Future<Member?> memberById(int id) async {
    final r = await db.query('members', where: 'id=?', whereArgs: [id]);
    return r.isEmpty ? null : Member.fromMap(r.first);
  }

  /// Ad-soyad karşılaştırma anahtarı: büyük/küçük, Türkçe harf ve fazla boşluk ayırmaz.
  static String nameKey(String fullName) => fold(fullName).replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Aynı ad-soyadla kayıtlı başka üyeler.
  Future<List<Member>> sameName(Member m, [DatabaseExecutor? tx]) async {
    final key = nameKey(m.fullName);
    final r = await (tx ?? db).query('members');
    return r.map(Member.fromMap).where((x) => x.id != m.id && nameKey(x.fullName) == key).toList();
  }

  /// Kesin aynı kişi: ad aynı ve (ikisi de öğretmen ya da okul numarası aynı).
  static bool samePerson(Member a, Member b) =>
      a.isTeacher ? b.isTeacher : !b.isTeacher && a.studentNo.isNotEmpty && a.studentNo == b.studentNo;

  /// Yeni üye veya sınıfı değişen üyede girilen sınıf "bu eğitim yılına" aittir.
  Future<int> saveMember(Member m) async {
    final cur = Promotion.academicYear(DateTime.now());
    m.firstName = capitalizeName(m.firstName.trim());
    m.lastName = capitalizeName(m.lastName.trim());
    m.section = m.section.trim().toUpperCase();
    if (m.isTeacher) {
      m.grade = '';
      m.section = '';
      m.graduated = false;
      m.studentNo = '';
      m.birthDate = null;
    }
    m.photoPath = null; // fotoğraf kullanılmıyor
    if (m.id == null) {
      m.registeredAt ??= ymd(DateTime.now());
      m.gradeYear = cur;
      return m.id = await db.insert('members', m.toMap());
    }
    final old = await db.query('members', columns: ['grade'], where: 'id=?', whereArgs: [m.id]);
    if (old.isEmpty || old.first['grade'] != m.grade) m.gradeYear = cur;
    await db.update('members', m.toMap(), where: 'id=?', whereArgs: [m.id]);
    return m.id!;
  }

  Future<void> deleteMember(int id) async {
    final open = firstInt(await db.rawQuery(
            'SELECT COUNT(*) FROM loans WHERE member_id=? AND returned_at IS NULL', [id])) ??
        0;
    if (open > 0) throw LendException('Üyenin iade etmediği kitap var, silinemez.');
    await db.delete('members', where: 'id=?', whereArgs: [id]);
  }

  /// Şube listesi (Ayarlar'dan düzenlenir).
  Future<List<String>> sections() async =>
      School.parseSections(await setting('sections', School.defaultSections.join(',')));

  Future<List<String>> grades() async => (await db.rawQuery(
          "SELECT DISTINCT grade FROM members WHERE grade<>'' ORDER BY CAST(grade AS INTEGER), grade"))
      .map((e) => e['grade'] as String)
      .toList();

  // ───────── Kitaplar ─────────
  /// Aramada aynı sayılan harfler: ğ=g, ş=s, ı=İ=i ... (SQLite LIKE bunları ayırır).
  static const _folds = {
    'İ': 'i', 'ı': 'i', 'Ğ': 'g', 'ğ': 'g', 'Ş': 's', 'ş': 's', 'Ç': 'c', 'ç': 'c',
    'Ö': 'o', 'ö': 'o', 'Ü': 'u', 'ü': 'u', 'Â': 'a', 'â': 'a', 'Î': 'i', 'î': 'i', 'Û': 'u', 'û': 'u',
  };
  static String fold(String s) => _folds.entries.fold(s, (v, e) => v.replaceAll(e.key, e.value)).toLowerCase();
  static String _foldSql(String col) =>
      'lower(${_folds.entries.fold(col, (v, e) => "replace($v,'${e.key}','${e.value}')")})';

  static const _bookSel = '''SELECT b.*, b.quantity - (SELECT COUNT(*) FROM loans l
      WHERE l.book_id=b.id AND l.returned_at IS NULL) AS available FROM books b''';

  /// [by]: 'ad' | 'barkod' | 'yazar' | 'hepsi'
  Future<List<Book>> books(
      {String q = '', String by = 'hepsi', String? category, String? author, int? limit}) async {
    final where = <String>['b.active=1'];
    final args = <Object?>[];
    if (q.trim().isNotEmpty) {
      final like = '%${q.trim()}%';
      final folded = '%${fold(q.trim())}%';
      final title = '${_foldSql('b.title')} LIKE ?', author = '${_foldSql('b.author')} LIKE ?';
      switch (by) {
        case 'barkod':
          where.add('b.barcode LIKE ?');
          args.add(like);
        case 'demirbas':
          where.add('b.inventory_no LIKE ?');
          args.add(like);
        case 'yazar':
          where.add(author);
          args.add(folded);
        case 'ad':
          where.add(title);
          args.add(folded);
        default:
          where.add('($title OR $author OR b.barcode LIKE ?)');
          args.addAll([folded, folded, like]);
      }
    }
    if (category != null && category.isNotEmpty) {
      where.add('b.category=?');
      args.add(category);
    }
    if (author != null && author.isNotEmpty) {
      where.add('b.author=?');
      args.add(author);
    }
    final r = await db.rawQuery(
        '$_bookSel WHERE ${where.join(' AND ')} ORDER BY b.title COLLATE NOCASE ${limit == null ? '' : 'LIMIT $limit'}',
        args);
    return r.map(Book.fromMap).toList();
  }

  Future<Book?> bookByBarcode(String code) async {
    final r = await db.rawQuery(
        '$_bookSel WHERE b.active=1 AND b.barcode=? ORDER BY (available>0) DESC, b.id LIMIT 1',
        [code.trim()]);
    return r.isEmpty ? null : Book.fromMap(r.first);
  }

  Future<Book?> bookById(int id) async {
    final r = await db.rawQuery('$_bookSel WHERE b.id=?', [id]);
    return r.isEmpty ? null : Book.fromMap(r.first);
  }

  /// Bu kitabın kayıtlı satırı (aynı barkod + aynı ad). Yoksa null.
  Future<Book?> findCopy(Book b, [DatabaseExecutor? tx]) async {
    if (Barcodes.isPlaceholder(b.barcode)) return null;
    final r = await (tx ?? db).query('books', where: 'active=1 AND barcode=?', whereArgs: [b.barcode], orderBy: 'id');
    return r.map(Book.fromMap).where((x) => x.id != b.id && BookMerge.sameTitle(x.title, b.title)).firstOrNull;
  }

  Future<int> saveBook(Book b) async {
    b.category = Categories.normalize(b.category);
    if (Barcodes.isPlaceholder(b.barcode)) b.barcode = await nextBarcode();
    await _numberCopies(b);
    if (b.id == null) {
      b.id = await db.insert('books', b.toMap());
      await _relinkOpenLoans(b);
      return b.id!;
    }
    await db.update('books', b.toMap(), where: 'id=?', whereArgs: [b.id]);
    return b.id!;
  }

  /// Barkodu olmayan kitaba verilecek sıradaki numara: kurum kodu + sıra, kod yoksa 6 haneli sıra.
  Future<String> nextBarcode() async {
    final prefix = await setting('barcode_prefix', '');
    if (prefix.isNotEmpty) {
      final m = firstInt(await db.rawQuery('SELECT MAX(CAST(substr(barcode, ?) AS INTEGER)) FROM books WHERE barcode LIKE ? AND length(barcode)=?',
          [prefix.length + 1, '$prefix%', prefix.length + 4]));
      return '$prefix${((m ?? 0) + 1).toString().padLeft(4, '0')}';
    }
    final m = firstInt(await db.rawQuery("SELECT MAX(CAST(barcode AS INTEGER)) FROM books WHERE length(barcode)=6 AND barcode NOT GLOB '*[^0-9]*' AND CAST(barcode AS INTEGER)>=?",
        [Barcodes.firstLabelNo]));
    return '${m == null ? Barcodes.firstLabelNo : m + 1}'.padLeft(6, '0');
  }

  /// Barkodunu programın verdiği kitaplar.
  Future<List<Book>> ownBarcodeBooks({String q = '', String by = 'hepsi'}) async {
    final prefix = await setting('barcode_prefix', '');
    return (await books(q: q, by: by)).where((b) => Barcodes.isOurs(b.barcode, prefix)).toList();
  }

  /// Bizim barkodlulardan etiketi henüz basılmayanlar.
  Future<List<Book>> unprintedLabels() async {
    final done = (await setting('printed_labels')).split('\n').toSet();
    return (await ownBarcodeBooks()).where((b) => !done.contains(b.barcode)).toList();
  }

  Future<void> markPrinted(List<Book> list) async => setSetting('printed_labels',
      {...(await setting('printed_labels')).split('\n'), for (final b in list) b.barcode}.where((s) => s.isNotEmpty).join('\n'));

  /// En büyük demirbaş no + 1. Düşülen kitapların numarası tekrar verilmez.
  Future<String> nextInventoryNo() async {
    var top = 0;
    for (final r in await db.query('books', columns: ['inventory_no'])) {
      final s = r['inventory_no'] as String;
      top = [top, ...inventoryNumbers(s) ?? [int.tryParse(s) ?? 0]].reduce(max);
    }
    return '${top + 1}';
  }

  /// "7-12, 400" → [7..12, 400]. Bu biçimde değilse null.
  static List<int>? inventoryNumbers(String s) {
    final out = <int>[];
    for (final part in s.split(',')) {
      final m = RegExp(r'^\s*(\d{1,7})(?:-(\d{1,7}))?\s*$').firstMatch(part);
      if (m == null) return null;
      final from = int.parse(m[1]!), to = int.parse(m[2] ?? m[1]!);
      if (to < from || to - from > 9999) return null;
      for (var n = from; n <= to; n++) {
        out.add(n);
      }
    }
    return out;
  }

  /// Her kopyaya bir demirbaş no: eksikler sıradaki boş numaralardan, fazlalar sondan düşer.
  Future<void> _numberCopies(Book b) async {
    final nos = inventoryNumbers(b.inventoryNo);
    if (nos == null || nos.length == b.quantity) return;
    if (nos.length > b.quantity) {
      nos.length = max(b.quantity, 1);
    } else {
      var next = max(int.parse(await nextInventoryNo()), nos.reduce(max) + 1);
      while (nos.length < b.quantity) {
        nos.add(next++);
      }
    }
    final parts = <String>[];
    for (var i = 0, j = 0; i < nos.length; i = j) {
      for (j = i + 1; j < nos.length && nos[j] == nos[j - 1] + 1; j++) {}
      parts.add(j == i + 1 ? '${nos[i]}' : '${nos[i]}-${nos[j - 1]}');
    }
    b.inventoryNo = parts.join(', ');
  }

  /// Yazar / yayınevi önerileri: kayıtlılar + eski listeden saklananlar (ayar: old_author, old_publisher).
  /// Yalnız harf büyüklüğü/Türkçe harf farkı olanlar tek öneri olur; kayıtlı yazım önceliklidir.
  Future<List<String>> suggestions(String column) async {
    assert(column == 'author' || column == 'publisher');
    final now = await db.rawQuery("SELECT $column v FROM books WHERE active=1 AND $column<>'' GROUP BY $column ORDER BY COUNT(*) DESC");
    final seen = <String, String>{};
    for (final v in [...now.map((r) => r['v'] as String), ...(await setting('old_$column', '')).split('\n')]) {
      if (v.trim().isNotEmpty) seen.putIfAbsent(fold(v.trim()), () => v.trim());
    }
    return seen.values.toList();
  }

  /// Barkodsuz kalmış kayıtlara (eski girişler, Excel) numara verir.
  Future<void> assignMissingBarcodes() async {
    for (final b in (await books()).where((b) => Barcodes.isPlaceholder(b.barcode))) {
      await saveBook(b);
      await db.update('loans', {'book_barcode': b.barcode}, where: 'book_id=? AND returned_at IS NULL', whereArgs: [b.id]);
    }
  }

  /// Kitaplar sıfırdan girilirken: eski kaydı silinmiş açık emanet, aynı barkod + ad girilince bağlanır.
  Future<void> _relinkOpenLoans(Book b) async {
    if (Barcodes.isPlaceholder(b.barcode)) return;
    final r = await db.query('loans', where: 'book_id IS NULL AND returned_at IS NULL AND book_barcode=?', whereArgs: [b.barcode]);
    for (final l in r.where((l) => BookMerge.sameTitle(l['book_title'] as String, b.title))) {
      await db.update('loans', {'book_id': b.id}, where: 'id=?', whereArgs: [l['id']]);
    }
  }

  /// "Kitap kaydı düşme". Emanette ise engeller; geçmiş kayıtlar korunur.
  Future<void> deleteBook(int id) async {
    final open = firstInt(await db.rawQuery(
            'SELECT COUNT(*) FROM loans WHERE book_id=? AND returned_at IS NULL', [id])) ??
        0;
    if (open > 0) throw LendException('Kitap şu an emanette, kaydı düşülemez.');
    await db.update('books', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  Future<List<String>> categories() async => (await db.rawQuery(
          "SELECT DISTINCT category FROM books WHERE active=1 AND category<>'' ORDER BY category COLLATE NOCASE"))
      .map((e) => e['category'] as String)
      .toList();

  Future<List<String>> authors() async => (await db.rawQuery(
          "SELECT DISTINCT author FROM books WHERE active=1 AND author<>'' ORDER BY author COLLATE NOCASE"))
      .map((e) => e['author'] as String)
      .toList();

  // ───────── Emanet ─────────
  /// Emanetleri üyenin GÜNCEL sınıfıyla getirir (emanet kaydındaki sınıf, verildiği günün anlık görüntüsüdür).
  /// [where] ve [order] içinde `l.` (loans) ve `m.` (members) önekleri kullanılır.
  Future<List<Loan>> loansWhere(String where, List<Object?> args, {String order = 'l.loaned_at'}) async =>
      (await db.rawQuery('''SELECT l.*,
          CASE WHEN m.id IS NULL THEN NULL
               WHEN m.kind='ogretmen' THEN 'Öğretmen'
               WHEN m.graduated=1 THEN 'Mezun'
               WHEN m.section='' THEN m.grade
               ELSE m.grade || '/' || m.section END AS cur_class
        FROM loans l LEFT JOIN members m ON m.id=l.member_id
        WHERE $where ORDER BY $order''', args))
          .map(Loan.new)
          .toList();

  Future<List<Loan>> openLoansOfMember(int memberId) =>
      loansWhere('l.member_id=? AND l.returned_at IS NULL', [memberId]);

  /// Kitap ver. Stok yoksa hata. Üyede açık emanet varsa çağıran onay almış olmalı.
  Future<int> lend(Member m, Book b, int days, String by) async {
    return db.transaction((t) async {
      final open = firstInt(await t.rawQuery(
              'SELECT COUNT(*) FROM loans WHERE book_id=? AND returned_at IS NULL', [b.id])) ??
          0;
      if (open >= b.quantity) throw LendException('Bu kitabın rafta kopyası kalmadı.');
      final now = DateTime.now();
      return t.insert('loans', {
        'member_id': m.id,
        'book_id': b.id,
        'member_name': m.fullName,
        'member_class': m.classLabel,
        'member_no': m.studentNo,
        'book_barcode': b.barcode,
        'book_title': b.title,
        'book_author': b.author,
        'loaned_at': iso(now),
        'due_at': ymd(now.add(Duration(days: days))),
        'loaned_by': by,
      });
    });
  }

  /// Açık emanetin teslim tarihini uzatır.
  Future<void> extendLoan(int loanId, int days) async {
    final l = (await loansWhere('l.id=? AND l.returned_at IS NULL', [loanId])).firstOrNull;
    if (l == null) throw LendException('Bu kitap zaten teslim alınmış.');
    await db.update('loans', {'due_at': ymd(l.extendedDue(days))}, where: 'id=?', whereArgs: [loanId]);
  }

  Future<void> returnLoan(int loanId, String by) => db.update(
      'loans', {'returned_at': iso(DateTime.now()), 'returned_by': by},
      where: 'id=? AND returned_at IS NULL', whereArgs: [loanId]);

  /// Geri alma sayfası: barkod ve/veya öğrenci numarası ile açık emanetler.
  Future<List<Loan>> openLoans({String barcode = '', String member = ''}) async {
    final where = <String>['l.returned_at IS NULL'];
    final args = <Object?>[];
    if (barcode.trim().isNotEmpty) {
      where.add('(l.book_barcode=? OR l.book_id IN (SELECT id FROM books WHERE barcode=?))');
      args.addAll([barcode.trim(), barcode.trim()]);
    }
    if (member.trim().isNotEmpty) {
      where.add('l.member_no=?');
      args.add(member.trim());
    }
    return loansWhere(where.join(' AND '), args, order: 'l.due_at');
  }

  /// Üye id -> (açık emanet sayısı, gecikmiş sayısı). Öğrenci listesinde rozet için.
  Future<Map<int, (int, int)>> openLoanCounts() async {
    final rows = await db.rawQuery('''SELECT member_id, COUNT(*) n,
        SUM(CASE WHEN due_at < ? THEN 1 ELSE 0 END) late
        FROM loans WHERE returned_at IS NULL AND member_id IS NOT NULL GROUP BY member_id''', [ymd(DateTime.now())]);
    return {for (final r in rows) r['member_id'] as int: (r['n'] as int, (r['late'] as int?) ?? 0)};
  }

  Future<List<Loan>> loansOnDate(DateTime d, {required bool returned}) {
    final col = returned ? 'l.returned_at' : 'l.loaned_at';
    return loansWhere('substr($col,1,10)=?', [ymd(d)], order: col);
  }

  Future<List<Loan>> loansBetween(DateTime a, DateTime b) =>
      loansWhere('substr(l.loaned_at,1,10) BETWEEN ? AND ?', [ymd(a), ymd(b)]);

  Future<List<Loan>> loansOfMember(int memberId) =>
      loansWhere('l.member_id=?', [memberId], order: 'l.loaned_at DESC');

  Future<List<Loan>> overdueLoans() =>
      loansWhere('l.returned_at IS NULL AND l.due_at < ?', [ymd(DateTime.now())], order: 'l.due_at');

  // ───────── Ana sayfa sayıları ─────────
  Future<Map<String, int>> stats() async {
    Future<int> q(String sql, [List<Object?>? a]) async =>
        firstInt(await db.rawQuery(sql, a)) ?? 0;
    final today = ymd(DateTime.now());
    return {
      'toplamKitap': await q('SELECT COALESCE(SUM(quantity),0) FROM books WHERE active=1'),
      'guncelKitap': await q('SELECT COALESCE(SUM(quantity),0) FROM books WHERE active=1') -
          await q('SELECT COUNT(*) FROM loans l JOIN books b ON b.id=l.book_id WHERE l.returned_at IS NULL AND b.active=1'),
      'uye': await q('SELECT COUNT(*) FROM members WHERE graduated=0'),
      'mezun': await q('SELECT COUNT(*) FROM members WHERE graduated=1'),
      'emanette': await q('SELECT COUNT(*) FROM loans WHERE returned_at IS NULL'),
      'gecikmis': await q('SELECT COUNT(*) FROM loans WHERE returned_at IS NULL AND due_at < ?', [today]),
      'bugunVerilen': await q('SELECT COUNT(*) FROM loans WHERE substr(loaned_at,1,10)=?', [today]),
      'bugunGetirilen': await q('SELECT COUNT(*) FROM loans WHERE substr(returned_at,1,10)=?', [today]),
    };
  }

  // ───────── Raporlar ─────────
  Future<List<Map<String, Object?>>> rawRows(String sql, [List<Object?>? a]) => db.rawQuery(sql, a);

  /// Üye başına okuma sayısı, gecikme ve ceza puanı. Ceza = gecikilen gün sayısı toplamı.
  Future<List<Map<String, Object?>>> memberReadingSummary({bool activeOnly = false}) => db.rawQuery('''
    SELECT m.id, m.kind, m.first_name, m.last_name, m.grade, m.section, m.student_no,
           COUNT(l.id) AS read_count,
           COALESCE(SUM(CASE WHEN julianday(COALESCE(substr(l.returned_at,1,10), date('now'))) - julianday(l.due_at) > 0
                THEN julianday(COALESCE(substr(l.returned_at,1,10), date('now'))) - julianday(l.due_at) ELSE 0 END),0) AS penalty
    FROM members m LEFT JOIN loans l ON l.member_id=m.id
    ${activeOnly ? 'WHERE m.graduated=0' : ''}
    GROUP BY m.id ORDER BY read_count DESC, m.first_name''');

  Future<void> clearAllData() async {
    await db.transaction((t) async {
      for (final tb in ['loans', 'books', 'members']) {
        await t.delete(tb);
      }
    });
  }
}
