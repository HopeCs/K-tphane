import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data/db.dart';
import 'data/repo.dart';
import 'services/backup_service.dart';
import 'services/promotion.dart';
import 'ui/common.dart';
import 'ui/login.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb.open();
  try {
    await BackupService.autoDaily();
  } catch (_) {/* yedek alınamazsa program yine açılsın */}
  await Repo.i.ensureAdmin(); // yedekten sonra: eski hesaplar yedekte kalsın
  try {
    // Yeni eğitim yılında sınıfları otomatik atlat (önce yedek alınır).
    if (await Repo.i.setting('auto_promote', '1') == '1' && (await Promotion.pending(AppDb.i.db)).isNotEmpty) {
      await BackupService.backup();
      final r = await Promotion.run(AppDb.i.db);
      if (r.any) startupPromotion = r;
    }
  } catch (_) {/* atlatma başarısızsa program yine açılsın */}
  runApp(const KutuphaneApp());
}

class KutuphaneApp extends StatelessWidget {
  const KutuphaneApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kütüphane Programı',
        debugShowCheckedModeBanner: false,
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        theme: Brand.theme(),
        home: ListenableBuilder(listenable: session, builder: (_, _) => session.loggedIn ? const Shell() : const LoginScreen()),
      );
}
