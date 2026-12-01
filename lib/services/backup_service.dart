import 'dart:io';
import 'package:path/path.dart' as p;
import '../data/db.dart';
import 'excel_service.dart';

/// Veritabanı yedekleme / geri yükleme. Yedek = tek dosya kopyası.
class BackupService {
  static Future<String> backupDir() async {
    final d = Directory(p.join(await AppDb.defaultDir(), 'Yedek'));
    await d.create(recursive: true);
    return d.path;
  }

  /// SQLite'ın VACUUM INTO komutu tutarlı bir kopya üretir (WAL/açık bağlantıda bile).
  static Future<String> backup({String? toPath}) async {
    final target = toPath ?? p.join(await backupDir(), 'kutuphane_${ExcelService.stamp()}.db');
    if (File(target).existsSync()) File(target).deleteSync();
    await AppDb.i.db.execute("VACUUM INTO '${target.replaceAll("'", "''")}'");
    return target;
  }

  static Future<List<File>> list() async {
    final d = Directory(await backupDir());
    final f = d.listSync().whereType<File>().where((f) => f.path.endsWith('.db')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return f;
  }

  /// Seçilen yedeği geri yükler (önce mevcut veriyi yedekler). Uygulamanın yeniden açılması gerekir.
  static Future<void> restore(String backupFile) async {
    await backup(toPath: p.join(await backupDir(), 'geri_yukleme_oncesi_${ExcelService.stamp()}.db'));
    final live = AppDb.i.path;
    await AppDb.i.close();
    File(backupFile).copySync(live);
    for (final ext in ['-wal', '-shm']) {
      final f = File('$live$ext');
      if (f.existsSync()) f.deleteSync();
    }
  }

  /// Her gün ilk açılışta otomatik yedek; son 30 yedek tutulur.
  static Future<void> autoDaily() async {
    final files = await list();
    final today = ExcelService.stamp().substring(0, 8);
    if (files.any((f) => p.basename(f.path).contains(today))) return;
    await backup();
    final all = await list();
    for (final f in all.skip(30)) {
      f.deleteSync();
    }
  }
}
