import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// v1 veritabanı (TC'li) açılınca: yedek alınır, TC sütunları silinir, veri korunur.
void main() {
  test('v1 -> v2: TC kimlik kaldırılır', () async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('mig2');
    final path = '${dir.path}/kutuphane.db';
    final old = await databaseFactoryFfi.openDatabase(path, options: OpenDatabaseOptions(version: 1, onCreate: (d, v) async {
      await d.execute("CREATE TABLE users(id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT NOT NULL UNIQUE, password_hash TEXT NOT NULL, role TEXT NOT NULL, security_question TEXT, security_answer_hash TEXT)");
      await d.execute("CREATE TABLE members(id INTEGER PRIMARY KEY AUTOINCREMENT, tc TEXT NOT NULL DEFAULT '', first_name TEXT NOT NULL, last_name TEXT NOT NULL DEFAULT '', grade TEXT NOT NULL DEFAULT '', section TEXT NOT NULL DEFAULT '', student_no TEXT NOT NULL DEFAULT '', gender TEXT NOT NULL DEFAULT '', birth_date TEXT, phone TEXT NOT NULL DEFAULT '', photo_path TEXT, registered_at TEXT)");
      await d.execute('CREATE INDEX idx_members_tc ON members(tc)');
      await d.execute("CREATE TABLE books(id INTEGER PRIMARY KEY AUTOINCREMENT, barcode TEXT NOT NULL DEFAULT '', title TEXT NOT NULL, author TEXT NOT NULL DEFAULT '', publisher TEXT NOT NULL DEFAULT '', year TEXT NOT NULL DEFAULT '', pages TEXT NOT NULL DEFAULT '', category TEXT NOT NULL DEFAULT '', inventory_no TEXT NOT NULL DEFAULT '', shelf_no TEXT NOT NULL DEFAULT '', cabinet_no TEXT NOT NULL DEFAULT '', quantity INTEGER NOT NULL DEFAULT 1, description TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT '', active INTEGER NOT NULL DEFAULT 1)");
      await d.execute("CREATE TABLE loans(id INTEGER PRIMARY KEY AUTOINCREMENT, member_id INTEGER, book_id INTEGER, member_tc TEXT NOT NULL DEFAULT '', member_name TEXT NOT NULL DEFAULT '', member_class TEXT NOT NULL DEFAULT '', member_no TEXT NOT NULL DEFAULT '', book_barcode TEXT NOT NULL DEFAULT '', book_title TEXT NOT NULL DEFAULT '', book_author TEXT NOT NULL DEFAULT '', loaned_at TEXT NOT NULL, due_at TEXT NOT NULL, returned_at TEXT, loaned_by TEXT NOT NULL DEFAULT '', returned_by TEXT NOT NULL DEFAULT '')");
      await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      await d.insert('members', {'tc': '99999999999', 'first_name': 'Ali', 'last_name': 'Veli', 'student_no': '7'});
      await d.insert('members', {'tc': '1', 'first_name': 'Kucuk', 'grade': '10', 'section': 'k', 'student_no': '8'});
      await d.insert('members', {'tc': '2', 'first_name': 'Yildiz', 'grade': 'YOK', 'section': '*', 'student_no': '9'});
      await d.insert('members', {'tc': '3', 'first_name': 'Dokuz', 'grade': '9', 'section': 'YOK', 'student_no': '10'});
      await d.insert('loans', {'member_id': 1, 'member_tc': '99999999999', 'member_name': 'Ali Veli', 'loaned_at': '2026-01-01T10:00:00', 'due_at': '2026-01-08'});
    }));
    await old.close();

    final db = await AppDb.open(file: path);
    final cols = (await db.db.rawQuery('PRAGMA table_info(members)')).map((e) => e['name']).toList();
    final lcols = (await db.db.rawQuery('PRAGMA table_info(loans)')).map((e) => e['name']).toList();
    expect(cols, isNot(contains('tc')));
    expect(lcols, isNot(contains('member_tc')));
    final repo = Repo(db.db);
    expect((await repo.members()).length, 4); // veri korundu
    // v4: şube büyük harf, geçersiz şube/sınıf boşaltıldı
    final byName = {for (final m in await repo.members()) m.firstName: m};
    expect(byName['Kucuk']!.section, 'K');
    expect(byName['Yildiz']!.section, '');
    expect(byName['Yildiz']!.grade, '');
    expect(byName['Dokuz']!.section, '');
    expect(byName['Dokuz']!.grade, '9');
    expect(byName['Kucuk']!.kind, 'ogrenci');
    expect((await repo.openLoans()).length, 1);
    expect(File('${dir.path}/kutuphane_v1_oncesi.db').existsSync(), isTrue); // güvenlik yedeği
    // dosyada artık TC izi yok
    expect(File(path).readAsBytesSync().length, greaterThan(0));
    expect(String.fromCharCodes(File(path).readAsBytesSync()).contains('99999999999'), isFalse);
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
