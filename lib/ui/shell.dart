import 'package:flutter/material.dart';

import '../data/repo.dart';
import '../services/promotion.dart';
import 'brand.dart';
import 'common.dart';
import 'theme.dart';
import 'pages/add_member_page.dart';
import 'pages/books_page.dart';
import 'pages/calendar_page.dart';
import 'pages/count_page.dart';
import 'pages/home_page.dart';
import 'pages/lend_page.dart';
import 'pages/members_page.dart';
import 'pages/reports_page.dart';
import 'pages/return_page.dart';
import 'pages/settings_page.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int idx = 0;
  String inst = '', parent = '';
  final refresh = ValueNotifier<int>(0);

  static const items = [
    (Icons.calendar_month, 'Takvim'),
    (Icons.home, 'Ana Sayfa'),
    (Icons.groups, 'Üyeler'),
    (Icons.person_add, 'Üye Kaydet'),
    (Icons.menu_book, 'Kitap Kaydet'),
    (Icons.outbox, 'Kitap Ver'),
    (Icons.move_to_inbox, 'Kitap Al'),
    (Icons.assessment, 'Raporlar'),
    (Icons.fact_check, 'Kitap Kontrol'),
    (Icons.settings, 'Ayarlar'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final r = startupPromotion;
      if (r == null || !mounted) return;
      startupPromotion = null;
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Yeni eğitim yılı: sınıflar güncellendi'),
          content: Text('${r.academicYear}-${r.academicYear + 1} eğitim yılı başladığı için:\n\n'
              '•  ${r.promoted} öğrenci bir üst sınıfa geçti\n'
              '•  ${r.graduated} öğrenci mezun oldu (Üye Kaydet > "Mezun" filtresinden görebilirsiniz)\n\n'
              'İşlem öncesi otomatik yedek alındı. Yanlış bir kayıt varsa Üye Kaydet sayfasından düzeltebilirsiniz.'),
          actions: [FilledButton(autofocus: true, onPressed: () => Navigator.pop(d), child: const Text('Tamam'))],
        ),
      );
    });
    () async {
      final i = await Repo.i.setting('inst_name', 'OKUL KÜTÜPHANESİ');
      final p = await Repo.i.setting('parent_inst', 'MİLLÎ EĞİTİM BAKANLIĞI');
      if (mounted) {
        setState(() {
          inst = i;
          parent = p;
        });
      }
    }();
  }

  void _go(int i) {
    setState(() => idx = i);
    refresh.value++;
  }

  Widget _page() => switch (idx) {
    0 => CalendarPage(onChanged: () => refresh.value++),
    1 => HomePage(refresh: refresh),
    2 => const MembersPage(),
    3 => AddMemberPage(onChanged: () => refresh.value++),
    4 => const BooksPage(),
    5 => LendPage(onChanged: () => refresh.value++),
    6 => ReturnPage(onChanged: () => refresh.value++),
    7 => const ReportsPage(),
    8 => CountPage(onChanged: () => refresh.value++),
    _ => SettingsPage(onChanged: () => refresh.value++),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          BrandBar(institution: inst, parent: parent),
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 176,
                  child: Material(
                    color: Colors.white,
                    shape: const Border(
                      right: BorderSide(color: Color(0xFFD5E8DB)),
                    ),
                    child: LayoutBuilder(
                      builder: (_, c) => Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.only(top: 12),
                              children: [
                                for (final (i, it) in items.indexed)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    child: Material(
                                      color: idx == i ? Brand.green : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      child: ListTile(
                                        dense: true,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        leading: Icon(it.$1, color: idx == i ? Colors.white : Brand.greenDark),
                                        title: Text(
                                          it.$2,
                                          style: TextStyle(
                                            color: idx == i ? Colors.white : Colors.black87,
                                            fontWeight: idx == i ? FontWeight.w600 : FontWeight.w400,
                                          ),
                                        ),
                                        onTap: () => _go(i),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          // portre yalnız menüye yer kalıyorsa
                          if (c.maxHeight > 640) ...[
                            const AtaturkPortrait(size: 78),
                            const SizedBox(height: 6),
                            const AtaturkSignature(height: 34),
                            const SizedBox(height: 10),
                          ],
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.logout, color: Brand.flagRed),
                              title: const Text('Çıkış'),
                              onTap: () => session.logout(),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(child: _page()),
              ],
            ),
          ),
          Container(
            color: Brand.greenDeep,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Row(
              children: [
                const Text('Kütüphane Programı 4.0', style: TextStyle(fontSize: 12, color: Colors.white70)),
                const Spacer(),
                Text('Yönetici: ${session.user}', style: const TextStyle(fontSize: 12, color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
