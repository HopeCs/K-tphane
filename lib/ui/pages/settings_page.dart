import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/school.dart';
import '../../services/backup_service.dart';
import '../../services/barcode_repair.dart';
import '../../services/legacy_import.dart';
import '../../services/promotion.dart';
import '../../services/pdf_service.dart';
import '../../services/reports.dart';
import '../common.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 5,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageTitle('Ayarlar'),
          const TabBar(isScrollable: true, tabs: [Tab(text: 'Kurum Bilgisi / Rapor Başlığı'), Tab(text: 'Şifre'), Tab(text: 'Kitap Barkodu Yazdır'), Tab(text: 'Barkod Onarımı'), Tab(text: 'Yedekleme ve Veri')]),
          Expanded(child: TabBarView(children: [const _Institution(), const _Password(), const _Barcodes(), _BarcodeFix(onChanged: onChanged), _Backup(onChanged: onChanged)])),
        ]),
      );
}

class _Institution extends StatefulWidget {
  const _Institution();
  @override
  State<_Institution> createState() => _InstitutionState();
}

class _InstitutionState extends State<_Institution> {
  final repo = Repo.i;
  final parent = TextEditingController(), name = TextEditingController(), prefix = TextEditingController(), days = TextEditingController(), sections = TextEditingController();
  String logo = '', lastScan = '';
  bool autoPromote = true;
  int pendingPromo = 0;

  @override
  void initState() {
    super.initState();
    () async {
      parent.text = await repo.setting('parent_inst', 'MİLLÎ EĞİTİM BAKANLIĞI');
      name.text = await repo.setting('inst_name', 'OKUL KÜTÜPHANESİ');
      prefix.text = await repo.setting('barcode_prefix', '');
      days.text = await repo.setting('default_days', '7');
      sections.text = (await repo.sections()).join(', ');
      logo = await repo.setting('logo_path');
      autoPromote = await repo.setting('auto_promote', '1') == '1';
      pendingPromo = (await Promotion.pending(repo.db)).length;
      if (mounted) setState(() {});
    }();
  }

  Future<void> _save() async {
    await repo.setSetting('parent_inst', parent.text.trim());
    await repo.setSetting('inst_name', name.text.trim());
    await repo.setSetting('barcode_prefix', prefix.text.trim());
    await repo.setSetting('default_days', '${(int.tryParse(days.text) ?? 7).clamp(1, 9999)}');
    await repo.setSetting('logo_path', logo);
    await repo.setSetting('sections', School.parseSections(sections.text).join(','));
    if (mounted) toast(context, 'Kaydedildi.');
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          Labeled('Üst kurum adı', parent, width: 420),
          Labeled('Kurum adı', name, width: 420),
          Labeled('Barkod ön eki (kurum kodu)', prefix, width: 260),
          Labeled('Varsayılan emanet süresi (gün)', days, width: 260, number: true),
          Labeled('Şubeler (virgülle: A, B, K ...)', sections, width: 420),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          if (logo.isNotEmpty && File(logo).existsSync()) Image.file(File(logo), height: 64) else Image.asset('assets/img/logo.png', height: 64),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final f = await pickPath();
              if (f != null) setState(() => logo = f);
            },
            icon: const Icon(Icons.image),
            label: const Text('Logo seç'),
          ),
          if (logo.isNotEmpty) TextButton(onPressed: () => setState(() => logo = ''), child: const Text('Varsayılan logo')),
        ]),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Sınıf atlatma ve mezuniyet', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('Eğitim yılı eylülde başlar (şu an ${Promotion.academicYear(DateTime.now())}-${Promotion.academicYear(DateTime.now()) + 1}). Güncel sınıf = kayıttaki sınıf + geçen eğitim yılı; 12. sınıftan sonra öğrenci mezun olur. Mezunlar kitap verme listesinde çıkmaz.', style: const TextStyle(fontSize: 12)),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: autoPromote,
                onChanged: (v) async {
                  setState(() => autoPromote = v ?? true);
                  await repo.setSetting('auto_promote', autoPromote ? '1' : '0');
                },
                title: const Text('Yeni eğitim yılında program açılırken otomatik uygula (önce yedek alır)'),
              ),
              Row(children: [
                Text(pendingPromo == 0 ? 'Bekleyen sınıf atlatma yok.' : '$pendingPromo öğrencinin sınıfı güncellenmeyi bekliyor.'),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: pendingPromo == 0
                      ? null
                      : () => guard(context, () async {
                            if (!await confirm(context, 'Sınıf atlat', '$pendingPromo öğrencinin sınıfı güncellenecek (12. sınıftan sonrası mezun olacak). Önce yedek alınır. Devam?')) return;
                            await BackupService.backup();
                            final r = await Promotion.run(repo.db);
                            pendingPromo = (await Promotion.pending(repo.db)).length;
                            if (mounted) { setState(() {}); toast(context, '$r'); }
                          }),
                  child: const Text('Şimdi uygula'),
                ),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Barkod okuyucu testi', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Okuyucu klavye gibi çalışır: kodu yazar ve Enter gönderir. Aşağıdaki kutuya bir barkod okutun.', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              Row(children: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    onSubmitted: (v) => setState(() => lastScan = v),
                    decoration: const InputDecoration(labelText: 'Buraya okutun', prefixIcon: Icon(Icons.qr_code_scanner), isDense: true, border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 12),
                Text(lastScan.isEmpty ? 'Henüz okutulmadı' : 'Okunan: $lastScan  (${lastScan.length} hane) ✓', style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
              const Text('Enter gelmiyorsa okuyucunun ayar kitabından "sonuna Enter ekle" seçeneğini açın. Türkçe klavye düzeninde rakamlar sorunsuz okunur.', style: TextStyle(fontSize: 11, color: Colors.black54)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Kaydet')),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: () => guard(context, () async {
              await _save();
              final pdf = await PdfService.create();
              final inst = await Institution.load(repo);
              await pdf.printPdf(await pdf.reportPdf(ReportPreview.sample, inst), 'Önizleme', format: PdfService.reportFormat(ReportPreview.sample));
            }),
            icon: const Icon(Icons.preview),
            label: const Text('Rapor önizleme'),
          ),
        ]),
      ]);
}

class _Password extends StatefulWidget {
  const _Password();
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final old = TextEditingController(), p1 = TextEditingController(), p2 = TextEditingController();

  Future<void> _save() async {
    if (p1.text.length < 4) return toast(context, 'Yeni şifre en az 4 karakter olsun.', error: true);
    if (p1.text != p2.text) return toast(context, 'Yeni şifreler aynı değil.', error: true);
    await guard(context, () async {
      final ok = await Repo.i.changePassword(old.text, p1.text);
      if (!mounted) return;
      if (!ok) return toast(context, 'Şimdiki şifre yanlış.', error: true);
      old.clear();
      p1.clear();
      p2.clear();
      toast(context, 'Şifre değiştirildi.');
    });
  }

  @override
  void dispose() {
    old.dispose();
    p1.dispose();
    p2.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c) =>
      TextField(controller: c, obscureText: true, onSubmitted: (_) => _save(), decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()));

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 360,
            child: Column(spacing: 10, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Yönetici şifresini değiştir', style: Theme.of(context).textTheme.titleMedium),
              _field('Şimdiki şifre', old),
              _field('Yeni şifre', p1),
              _field('Yeni şifre (tekrar)', p2),
              const Text('Şifreyi unutmayın: kurtarma ekranı yoktur.', style: TextStyle(fontSize: 12, color: Colors.grey)),
              FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Değiştir')),
            ]),
          ),
        ),
      ]);
}

class _Barcodes extends StatefulWidget {
  const _Barcodes();
  @override
  State<_Barcodes> createState() => _BarcodesState();
}

class _BarcodesState extends State<_Barcodes> {
  final repo = Repo.i;
  List<Member> members = [];
  List<Book> books = [];
  final selM = <int>{}, selB = <int>{};
  final mq = TextEditingController(), bq = TextEditingController();
  bool onlyOurs = false;

  @override
  void initState() {
    super.initState();
    _lm();
    _lb();
  }

  Future<void> _lm() async {
    final r = await repo.members(q: mq.text);
    if (mounted) setState(() => members = r);
  }

  Future<void> _lb() async {
    final r = onlyOurs ? await repo.ownBarcodeBooks(q: bq.text) : await repo.books(q: bq.text);
    if (mounted) setState(() => books = r);
  }

  Widget _col<T>(String title, TextEditingController q, void Function() load, List<T> items, Set<int> sel, int Function(T) id, List<GridCol<T>> cols, VoidCallback print) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            TextField(controller: q, onChanged: (_) => load(), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), isDense: true, border: OutlineInputBorder())),
            const SizedBox(height: 6),
            Expanded(
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: DataGridLite<T>(items: items, columns: cols, rowColor: (x) => sel.contains(id(x)) ? Theme.of(context).colorScheme.primaryContainer : null, onTap: (x) => setState(() => sel.contains(id(x)) ? sel.remove(id(x)) : sel.add(id(x)))),
              ),
            ),
            Row(children: [
              TextButton(onPressed: () => setState(() => sel.addAll(items.map(id))), child: const Text('Listedekilerin hepsini seç')),
              TextButton(onPressed: () => setState(sel.clear), child: const Text('Seçimi temizle')),
              const Spacer(),
              FilledButton.icon(onPressed: print, icon: const Icon(Icons.print), label: Text('Yazdır (${sel.length} seçili)')),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        const SizedBox(height: 8),
        FilterChip(
          label: const Text('Barkodu olmayanlar (programın numara verdikleri)'),
          selected: onlyOurs,
          onSelected: (v) async {
            onlyOurs = v;
            selB.clear();
            if (v) await repo.assignMissingBarcodes();
            await _lb();
            if (v && mounted) setState(() => selB.addAll(books.map((b) => b.id!)));
          },
        ),
        _col<Book>('Kitap barkod etiketleri', bq, _lb, books, selB, (b) => b.id!, [GridCol('Barkod', (b) => b.barcode, flex: 2), GridCol('Kitap', (b) => b.title, flex: 4)], () => guard(context, () async {
              final list = books.where((b) => selB.contains(b.id)).toList();
              if (list.isEmpty) return toast(context, 'Kitap seçin.', error: true);
              final pdf = await PdfService.create();
              // Barkodsuz kitabın her kopyasına etiket gerekir.
              final labels = onlyOurs ? [for (final b in list) ...List.filled(b.quantity, b)] : list;
              await pdf.printPdf(await pdf.bookLabels(labels), 'Kitap barkodları');
            })),
      ]);
}

class _Backup extends StatefulWidget {
  const _Backup({this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<_Backup> createState() => _BackupState();
}

class _BackupState extends State<_Backup> {
  List<File> files = [];
  String dir = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final f = await BackupService.list();
    final d = await BackupService.backupDir();
    if (mounted) setState(() { files = f; dir = d; });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Yedekler', style: Theme.of(context).textTheme.titleMedium),
              Text(dir, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 8),
              Expanded(
                child: Card(
                  child: ListView(children: [
                    for (final f in files)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.storage),
                        title: Text(f.uri.pathSegments.last),
                        subtitle: Text('${(f.lengthSync() / 1024).round()} KB'),
                        trailing: TextButton(
                          onPressed: () async {
                            if (!await confirm(context, 'Yedeği geri yükle', 'Mevcut veriler bu yedekle DEĞİŞTİRİLECEK (önce otomatik yedeği alınır). Program kapanacak, tekrar açın. Devam?')) return;
                            await BackupService.restore(f.path);
                            exit(0);
                          },
                          child: const Text('Geri yükle'),
                        ),
                      ),
                    if (files.isEmpty) const ListTile(title: Text('Henüz yedek yok')),
                  ]),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 330,
            child: Column(spacing: 10, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FilledButton.icon(onPressed: () => guard(context, () async { final p = await BackupService.backup(); await _load(); if (mounted) toast(context, 'Yedek alındı: $p'); }), icon: const Icon(Icons.backup), label: const Text('Şimdi yedek al')),
              OutlinedButton.icon(
                onPressed: () => guard(context, () async {
                  final bytes = await File(await BackupService.backup()).readAsBytes();
                  final ok = await saveBytes('kutuphane_yedek.db', bytes);
                  if (ok && mounted) toast(context, 'Yedek dışa aktarıldı (USB vb.).');
                }),
                icon: const Icon(Icons.usb),
                label: const Text('Yedeği başka yere kaydet'),
              ),
              const Divider(),
              OutlinedButton.icon(
                onPressed: () => guard(context, () async {
                  final u = await FilePicker.pickDirectory(dialogTitle: 'Eski programdan alınan CSV klasörü');
                  final d = u?.toFilePath();
                  if (d == null || !mounted) return;
                  if (!await confirm(context, 'Eski veriyi içe aktar', 'Klasördeki Kitap/Uyeler/Verme CSV dosyaları mevcut verilere EKLENİR. Önce yedek alınır. Devam?')) return;
                  await BackupService.backup();
                  final r = await LegacyImport(d).run();
                  widget.onChanged?.call();
                  if (mounted) toast(context, 'Aktarıldı: $r');
                }),
                icon: const Icon(Icons.history),
                label: const Text('Eski program verisini içe aktar (CSV)'),
              ),
              const Divider(),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(foregroundColor: Colors.red.shade800),
                onPressed: () async {
                  if (!await confirm(context, 'TÜM veriyi sil', 'Tüm kitaplar, üyeler ve emanet kayıtları silinecek. Önce otomatik yedek alınır. Emin misiniz?', yes: 'Sil')) return;
                  if (!mounted) return;
                  await guard(context, () async {
                    await BackupService.backup();
                    await Repo.i.clearAllData();
                    widget.onChanged?.call();
                    await _load();
                    if (mounted) toast(context, 'Tüm veri silindi (yedek alındı).');
                  });
                },
                icon: const Icon(Icons.delete_forever),
                label: const Text('Tüm kitap/üye/emanet verisini sil'),
              ),
            ]),
          ),
        ]),
      );
}


/// Barkod Onarımı: elle yazılmış ISBN'leri temizler, yer tutucu ve çakışan barkodlara benzersiz yeni barkod atar.
class _BarcodeFix extends StatefulWidget {
  const _BarcodeFix({this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<_BarcodeFix> createState() => _BarcodeFixState();
}

class _BarcodeFixState extends State<_BarcodeFix> {
  final repo = Repo.i;
  RepairPlan? plan;
  List<int> lastAssigned = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _analyze();
    repo.setting('last_assigned_ids').then((v) => mounted ? setState(() => lastAssigned = v.isEmpty ? [] : v.split(',').map(int.parse).toList()) : null);
  }

  Future<void> _analyze() async {
    final p = await BarcodeRepair(repo.db).analyze();
    if (mounted) setState(() => plan = p);
  }

  Future<void> _apply() async {
    final p = plan;
    if (p == null || p.total == 0) return;
    if (!await confirm(context, 'Barkodları onar', '${p.fixes.length} kitabın barkodu düzeltilecek, ${p.assign.length} kitaba yeni barkod atanacak.\n\nÖnce otomatik yedek alınır. Değişen eski barkodlar kitabın "Açıklama" alanına not edilir.\n\nYeni barkod atanan kitapların etiketlerini yazdırıp kitaplara yapıştırmanız gerekir.', yes: 'Onar')) return;
    if (!mounted) return;
    setState(() => busy = true);
    await guard(context, () async {
      await BackupService.backup();
      final r = await BarcodeRepair(repo.db).apply(p);
      lastAssigned = r.assignedIds;
      await repo.setSetting('last_assigned_ids', lastAssigned.join(','));
      widget.onChanged?.call();
      await _analyze();
      if (mounted) toast(context, '${r.fixed} barkod düzeltildi, ${r.assigned} kitaba yeni barkod atandı.');
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> _printAssigned() async {
    await guard(context, () async {
      final all = await repo.books();
      final list = all.where((b) => lastAssigned.contains(b.id)).toList();
      if (list.isEmpty) return toast(context, 'Yazdırılacak kitap yok.', error: true);
      final pdf = await PdfService.create();
      await pdf.printPdf(await pdf.bookLabels(list), 'Yeni barkodlar');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final rows = <(String, String, String, String)>[]; // kitap, eski, yeni/durum, tür
    if (p != null) {
      for (final e in p.fixes.entries) {
        rows.add((p.titles[e.key] ?? '', e.value.$1, e.value.$2, 'düzelt'));
      }
      for (final e in p.assign.entries) {
        rows.add((p.titles[e.key] ?? '', e.value, 'yeni barkod atanacak', 'ata'));
      }
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Elle yazılmış barkodları (tire, boşluk, yazı) temizler; ISBN-10\'ları 13 haneye çevirir; barkodu olmayan, "0/1" gibi yer tutucu olan veya FARKLI kitaplarda aynı olan kitaplara benzersiz yeni barkod atar.', style: TextStyle(fontSize: 13)),
        const SizedBox(height: 10),
        Row(children: [
          Chip(label: Text(p == null ? 'Hesaplanıyor…' : '${p.fixes.length} barkod düzeltilecek')),
          const SizedBox(width: 8),
          Chip(label: Text(p == null ? '' : '${p.assign.length} kitaba yeni barkod atanacak')),
          const Spacer(),
          OutlinedButton.icon(onPressed: _analyze, icon: const Icon(Icons.refresh), label: const Text('Yeniden tara')),
          const SizedBox(width: 8),
          FilledButton.icon(onPressed: busy || p == null || p.total == 0 ? null : _apply, icon: const Icon(Icons.build), label: const Text('Onar (yedek alınır)')),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: DataGridLite<(String, String, String, String)>(
              items: rows,
              rowColor: (r) => r.$4 == 'ata' ? Colors.orange.withValues(alpha: .14) : null,
              columns: [
                GridCol('Kitap', (r) => r.$1, flex: 4),
                GridCol('Şimdiki barkod / sorun', (r) => r.$2, flex: 4),
                GridCol('Yapılacak', (r) => r.$3, flex: 3),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Text(lastAssigned.isEmpty ? 'Henüz yeni barkod atanmadı.' : 'Son onarımda ${lastAssigned.length} kitaba yeni barkod atandı.'),
          const SizedBox(width: 12),
          OutlinedButton.icon(onPressed: lastAssigned.isEmpty ? null : _printAssigned, icon: const Icon(Icons.print), label: const Text('Yeni barkodların etiketlerini yazdır')),
        ]),
      ]),
    );
  }
}
