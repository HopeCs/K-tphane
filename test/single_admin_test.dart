import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/repo.dart';

void main() {
  test('eski hesaplar bir kez silinip admin/12345 gelir; sonraki şifre korunur', () async {
    final f = File('${Directory.systemTemp.path}/single_admin_test.db');
    if (f.existsSync()) f.deleteSync();
    final adb = await AppDb.open(file: f.path);
    final repo = Repo(adb.db);
    for (final (name, role) in [('mudur', 'yonetici'), ('gorevli', 'gorevli')]) {
      await adb.db.insert('users', {'username': name, 'password_hash': Repo.hash('eski'), 'role': role});
    }

    await repo.ensureAdmin();
    expect((await adb.db.query('users')).single['username'], 'admin');
    expect(await repo.login('ADMIN ', '12345'), isTrue);
    expect(await repo.login('mudur', 'eski'), isFalse);

    expect(await repo.changePassword('yanlis', 'yeni99'), isFalse);
    expect(await repo.changePassword('12345', 'yeni99'), isTrue);
    await repo.ensureAdmin(); // ikinci açılış
    expect(await repo.login('admin', 'yeni99'), isTrue);
    expect(await repo.login('admin', '12345'), isFalse);

    await adb.close();
    f.deleteSync();
  });
}
