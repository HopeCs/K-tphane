import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../services/book_merge.dart';
import '../services/categories.dart';
import '../services/promotion.dart';
import 'school.dart';

/// Tek SQLite bağlantısı. Veri yerel dosyada (kutuphane.db) durur.
class AppDb {
  AppDb._(this.db, this.path);
  final Database db;
  final String path;

  static AppDb? _i;
  static AppDb get i => _i!;

  static Future<String> defaultDir() async {
    final d = await getApplicationSupportDirectory();
    final dir = Directory(p.join(d.path, 'Kutuphane'));
    await dir.create(recursive: true);
    return dir.path;
  }

  static Future<AppDb> open({String? file}) async {
    sqfliteFfiInit();
    final factory = databaseFactoryFfi;
    final path = file ?? p.join(await defaultDir(), 'kutuphane.db');
    // v1 -> v2 (TC kimlik kaldırıldı): geçişten önce güvenlik yedeği al.
    var needsVacuum = false;
    if (File(path).existsSync()) {
      final probe = await factory.openDatabase(path, options: OpenDatabaseOptions(readOnly: true));
      final v = (await probe.rawQuery('PRAGMA user_version')).first.values.first as int? ?? 0;
      await probe.close();
      if (v >= 1 && v < 6) {
        // Veri değiştiren geçişlerden önce güvenlik yedeği (v1: TC silinir, v3: şube/sınıf düzeltilir).
        File(path).copySync(p.join(p.dirname(path), 'kutuphane_v${v}_oncesi.db'));
        needsVacuum = v == 1;
      }
    }
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 7,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, v) async {
          for (final s in schema) {
            await d.execute(s);
          }
        },
        onUpgrade: (d, from, to) async {
          if (from < 2) await _dropTc(d);
          if (from < 3) await _addGradeYear(d);
          if (from < 4) await _addKindAndNormalize(d);
          if (from < 5) await _cleanBooks(d);
          if (from < 6) await BookMerge.mergeAll(d); // v6: kopyalar tek satır + adet
          if (from < 7) await d.execute(stockCountTable);
        },
      ),
    );
    if (needsVacuum) await db.execute('VACUUM'); // silinen verinin dosyada kalmaması için
    return _i = AppDb._(db, path);
  }

  Future<void> close() => db.close();

  /// v5: tür yazımları birleştirilir; adı olmayan ve emanet geçmişi olmayan kitaplar silinir.
  static Future<void> _cleanBooks(DatabaseExecutor d) async {
    await d.execute("DELETE FROM books WHERE trim(title) IN ('', '(adsız)') "
        'AND id NOT IN (SELECT book_id FROM loans WHERE book_id IS NOT NULL)');
    for (final r in await d.rawQuery('SELECT DISTINCT category FROM books')) {
      final old = r['category'] as String;
      final fixed = Categories.normalize(old);
      if (fixed != old) await d.update('books', {'category': fixed}, where: 'category=?', whereArgs: [old]);
    }
  }

  /// v4: üye türü (öğrenci/öğretmen) + şube/sınıf büyük-küçük harf düzeltmesi.
  /// Listede olmayan şube (*, YOK, 9 ...) ve 9-12 dışındaki sınıf boşaltılır.
  static Future<void> _addKindAndNormalize(DatabaseExecutor d) async {
    await d.execute("ALTER TABLE members ADD COLUMN kind TEXT NOT NULL DEFAULT 'ogrenci'");
    await d.execute('UPDATE members SET section=upper(trim(section))');
    final list = School.defaultSections.map((e) => "'$e'").join(',');
    await d.execute("UPDATE members SET section='' WHERE section NOT IN ($list)");
    await d.execute("UPDATE members SET grade='' WHERE grade NOT IN ('9','10','11','12')");
    await d.execute('UPDATE loans SET member_class=upper(member_class)');
  }

  /// v3: mezuniyet + sınıfın ait olduğu eğitim yılı. Mevcut öğrencilerde sınıf, kayıt tarihindeki
  /// eğitim yılına ait sayılır (eski program sınıfı hiç güncellemiyordu).
  static Future<void> _addGradeYear(DatabaseExecutor d) async {
    await d.execute('ALTER TABLE members ADD COLUMN graduated INTEGER NOT NULL DEFAULT 0');
    await d.execute('ALTER TABLE members ADD COLUMN grade_year INTEGER');
    final nowYear = Promotion.academicYear(DateTime.now());
    for (final r in await d.query('members', columns: ['id', 'registered_at'])) {
      final dt = DateTime.tryParse((r['registered_at'] ?? '') as String);
      await d.update('members', {'grade_year': dt == null ? nowYear : Promotion.academicYear(dt)}, where: 'id=?', whereArgs: [r['id']]);
    }
  }

  /// TC kimlik sütunlarını siler. Eski SQLite sürümü DROP COLUMN bilmiyorsa değerleri boşaltır.
  static Future<void> _dropTc(DatabaseExecutor d) async {
    await d.execute('DROP INDEX IF EXISTS idx_members_tc');
    try {
      await d.execute('ALTER TABLE members DROP COLUMN tc');
      await d.execute('ALTER TABLE loans DROP COLUMN member_tc');
    } catch (_) {
      await d.execute("UPDATE members SET tc=''");
      await d.execute("UPDATE loans SET member_tc=''");
    }
  }

  /// v7: raf sayımında okutulan adetler.
  static const stockCountTable = 'CREATE TABLE IF NOT EXISTS stock_count(book_id INTEGER PRIMARY KEY, n INTEGER NOT NULL)';

  static const schema = <String>[
    stockCountTable,
    '''CREATE TABLE users(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      role TEXT NOT NULL CHECK(role IN ('yonetici','gorevli')),
      security_question TEXT,
      security_answer_hash TEXT)''',
    '''CREATE TABLE members(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      first_name TEXT NOT NULL,
      last_name TEXT NOT NULL DEFAULT '',
      grade TEXT NOT NULL DEFAULT '',
      section TEXT NOT NULL DEFAULT '',
      student_no TEXT NOT NULL DEFAULT '',
      gender TEXT NOT NULL DEFAULT '',
      birth_date TEXT,
      phone TEXT NOT NULL DEFAULT '',
      photo_path TEXT,
      registered_at TEXT,
      graduated INTEGER NOT NULL DEFAULT 0,
      grade_year INTEGER,
      kind TEXT NOT NULL DEFAULT 'ogrenci')''',
    'CREATE INDEX idx_members_no ON members(student_no)',
    '''CREATE TABLE books(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      barcode TEXT NOT NULL DEFAULT '',
      title TEXT NOT NULL,
      author TEXT NOT NULL DEFAULT '',
      publisher TEXT NOT NULL DEFAULT '',
      year TEXT NOT NULL DEFAULT '',
      pages TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL DEFAULT '',
      inventory_no TEXT NOT NULL DEFAULT '',
      shelf_no TEXT NOT NULL DEFAULT '',
      cabinet_no TEXT NOT NULL DEFAULT '',
      quantity INTEGER NOT NULL DEFAULT 1,
      description TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT '',
      active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_books_barcode ON books(barcode)',
    'CREATE INDEX idx_books_title ON books(title)',
    // Verme + Alma tek tabloda: returned_at NULL ise kitap hâlâ emanette.
    '''CREATE TABLE loans(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      member_id INTEGER REFERENCES members(id) ON DELETE SET NULL,
      book_id INTEGER REFERENCES books(id) ON DELETE SET NULL,
      member_name TEXT NOT NULL DEFAULT '',
      member_class TEXT NOT NULL DEFAULT '',
      member_no TEXT NOT NULL DEFAULT '',
      book_barcode TEXT NOT NULL DEFAULT '',
      book_title TEXT NOT NULL DEFAULT '',
      book_author TEXT NOT NULL DEFAULT '',
      loaned_at TEXT NOT NULL,
      due_at TEXT NOT NULL,
      returned_at TEXT,
      loaned_by TEXT NOT NULL DEFAULT '',
      returned_by TEXT NOT NULL DEFAULT '')''',
    'CREATE INDEX idx_loans_member ON loans(member_id)',
    'CREATE INDEX idx_loans_book ON loans(book_id)',
    'CREATE INDEX idx_loans_open ON loans(returned_at)',
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  ];
}
