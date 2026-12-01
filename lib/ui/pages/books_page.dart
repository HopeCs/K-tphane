import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../services/barcode_repair.dart';
import '../../services/excel_service.dart';
import '../../services/pdf_service.dart';
import '../common.dart';
import '../theme.dart';

class BooksPage extends StatefulWidget {
  const BooksPage({super.key, this.newBarcode, this.newTitle, this.onSaved});

  /// Emanet ekranından açılınca yeni kayıt formu bu değerlerle dolu gelir.
  final String? newBarcode, newTitle;
  final void Function(Book)? onSaved;
  @override
  State<BooksPage> createState() => _BooksPageState();
}

class _BooksPageState extends State<BooksPage> {
  final repo = Repo.i;
  final q = TextEditingController();
  final bc = TextEditingController(), title = TextEditingController(), author = TextEditingController(),
      pub = TextEditingController(), year = TextEditingController(), pages = TextEditingController(),
      cat = TextEditingController(), inv = TextEditingController(), shelf = TextEditingController(),
      cab = TextEditingController(), qty = TextEditingController(text: '1'), desc = TextEditingController();
  final scanCtl = TextEditingController();
  final scanFocus = FocusNode(), titleFocus = FocusNode();
  bool scanned = false; // formdaki kitap barkod okutularak mı geldi
  int sameCode = 0; // okutulan barkodu taşıyan kitap sayısı
  List<Book> items = [];
  List<String> cats = [];
  Book? sel;
  String by = 'hepsi';
  double? progress;

  @override
  void initState() {
    super.initState();
    bc.text = widget.newBarcode ?? '';
    title.text = widget.newTitle ?? '';
    _load();
  }

  Future<void> _load() async {
    final r = await repo.books(q: q.text, by: by);
    final c = await repo.categories();
    if (mounted) setState(() { items = r; cats = c; });
  }

  Future<void> _scan(String raw) async {
    final text = raw.trim();
    scanCtl.clear();
    if (text.isEmpty) return scanFocus.requestFocus();
    final code = Barcodes.fix(text)?.$1;
    if (code == null) {
      ScanFeedback.error();
      bigToast(context, 'BARKOD OKUNAMADI', '"$text" barkod değil. Tekrar okutun.', error: true);
      return scanFocus.requestFocus();
    }
    // "0", "1" gibi yer tutucular kitap tanımlamaz.
    final found = Barcodes.isPlaceholder(code) ? <Book>[] : (await repo.books(q: code, by: 'barkod')).where((b) => b.barcode == code).toList();
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScanFeedback.ok();
    if (found.isEmpty) {
      _fill(null);
      bc.text = code;
      return titleFocus.requestFocus();
    }
    _fill(items.where((b) => b.id == found.first.id).firstOrNull ?? found.first);
    setState(() { scanned = true; sameCode = found.length; });
    scanFocus.requestFocus();
  }

  /// Sıradaki kitap için boş form, imleç barkod kutusunda.
  void _next() {
    _fill(null);
    if (widget.onSaved == null) scanFocus.requestFocus();
  }

  /// Okutulan kayıtlı kitabın adedini bir artırır (formdaki değişiklikler yazılmaz).
  Future<void> _addOne() async {
    final id = sel?.id;
    if (id == null) return;
    await guard(context, () async {
      final b = await repo.bookById(id);
      if (b == null) return;
      b.quantity = (b.quantity + 1).clamp(1, 9999);
      await repo.saveBook(b);
      await _load();
      if (!mounted) return;
      bigToast(context, 'ADET ARTIRILDI', '${b.title}  •  adet ${b.quantity}');
      _next();
    });
  }

  void _fill(Book? b) {
    sel = b;
    scanned = false;
    bc.text = b?.barcode ?? '';
    title.text = b?.title ?? '';
    author.text = b?.author ?? '';
    pub.text = b?.publisher ?? '';
    year.text = b?.year ?? '';
    pages.text = b?.pages ?? '';
    cat.text = b?.category ?? '';
    inv.text = b?.inventoryNo ?? '';
    shelf.text = b?.shelfNo ?? '';
    cab.text = b?.cabinetNo ?? '';
    qty.text = '${b?.quantity ?? 1}';
    desc.text = b?.description ?? '';
    setState(() {});
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty) return bigToast(context, 'KAYDEDİLMEDİ', 'Kitap adı boş olamaz.', error: true);
    // Barkod sadece rakam olmalı: tire/boşluk otomatik silinir, ISBN-10 13 haneye çevrilir. Yazı kabul edilmez.
    var code = bc.text.trim();
    if (code.isNotEmpty) {
      final fixed = Barcodes.fix(code);
      if (fixed == null) return bigToast(context, 'KAYDEDİLMEDİ', 'Barkod sadece rakamlardan oluşmalı. "$code" kabul edilmedi. Barkodu okutun veya sağdaki sihirli değnekle yeni barkod üretin.', error: true);
      code = fixed.$1;
      bc.text = code;
    }
    final b = sel ?? Book(title: '');
    // Aynı barkod başka bir KİTAPTA kullanılıyorsa uyar (aynı kitabın kopyası olabilir).
    if (code.isNotEmpty && !Barcodes.isPlaceholder(code)) {
      final others = (await repo.books(q: code, by: 'barkod')).where((x) => x.id != b.id && x.barcode == code && !Barcodes.sameTitle(x.title, title.text)).toList();
      if (others.isNotEmpty) {
        if (!mounted) return;
        if (!await confirm(context, 'Bu barkod başka kitapta kayıtlı', '"$code" barkodu "${others.first.title}" kitabında kullanılıyor. Farklı kitaplar aynı barkodu taşırsa okutunca hangisi olduğu anlaşılamaz.\n\nYine de kaydedilsin mi?', yes: 'Yine de kaydet')) return;
      }
    }
    b
      ..barcode = code
      ..title = title.text.trim()
      ..author = author.text.trim()
      ..publisher = pub.text.trim()
      ..year = year.text.trim()
      ..pages = pages.text.trim()
      ..category = cat.text.trim()
      ..inventoryNo = inv.text.trim()
      ..shelfNo = shelf.text.trim()
      ..cabinetNo = cab.text.trim()
      ..quantity = (int.tryParse(qty.text) ?? 1).clamp(1, 9999)
      ..description = desc.text.trim();
    // Yeni kayıt zaten varsa ikinci satır açma: adedini artır.
    final copy = sel == null ? await repo.findCopy(b) : null;
    if (!mounted) return;
    if (copy != null) {
      if (!await confirm(context, 'Bu kitap zaten kayıtlı', '"${copy.title}" kayıtlı (adet ${copy.quantity}). Adedi ${b.quantity} artırılsın mı?', yes: 'Adedi artır')) return;
      if (!mounted) return;
      copy.quantity = (copy.quantity + b.quantity).clamp(1, 9999);
    }
    final target = copy ?? b;
    final done = copy != null ? 'ADET ARTIRILDI' : (target.id == null ? 'KİTAP KAYDEDİLDİ' : 'KİTAP GÜNCELLENDİ');
    await guard(context, () async {
      await repo.saveBook(target);
      await _load();
      if (!mounted) return;
      bigToast(context, done, '${target.title}  •  adet ${target.quantity}');
      _next();
      widget.onSaved?.call(target);
    });
  }

  Future<void> _delete() async {
    if (sel == null) return;
    if (!await confirm(context, 'Kaydı düş', '"${sel!.title}" kayıttan düşülsün mü? Emanet geçmişi korunur.')) return;
    await guard(context, () async {
      await repo.deleteBook(sel!.id!);
      _fill(null);
      await _load();
    });
  }

  /// Barkodu olmayan kitaba "kurumKodu + sıra" üretir (kılavuzdaki yöntem).
  Future<void> _genBarcode() async {
    final prefix = await repo.setting('barcode_prefix', '');
    if (prefix.isEmpty) {
      // Ön ek yoksa benzersiz iç barkod (200… EAN-13): gerçek kitap barkodlarıyla çakışmaz.
      final m = (await repo.rawRows("SELECT MAX(barcode) m FROM books WHERE length(barcode)=13 AND barcode LIKE '200%'")).first['m'] as String?;
      final seq = (m != null && Barcodes.isInternal(m)) ? int.parse(m.substring(3, 12)) + 1 : 1;
      bc.text = Barcodes.internal(seq);
      return setState(() {});
    }
    final rows = await repo.rawRows("SELECT MAX(CAST(substr(barcode, ?) AS INTEGER)) AS m FROM books WHERE barcode LIKE ? AND length(barcode)=?",
        [prefix.length + 1, '$prefix%', prefix.length + 4]);
    final next = ((rows.first['m'] as int?) ?? 0) + 1;
    bc.text = '$prefix${next.toString().padLeft(4, '0')}';
    setState(() {});
  }

  Future<void> _excel() async {
    final path = await pickPath(ext: ['xlsx']);
    if (path == null || !mounted) return;
    await guard(context, () async {
      setState(() => progress = 0);
      final r = await ExcelService(repo).importBooks(path, progress: (p) => setState(() => progress = p));
      await _load();
      if (mounted) toast(context, 'Excel: $r');
    });
    if (mounted) setState(() => progress = null);
  }

  Future<void> _labels(List<Book> books) async {
    await guard(context, () async {
      final pdf = await PdfService.create();
      await pdf.printPdf(await pdf.bookLabels(books), 'Kitap barkodları');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageTitle('Kitap Kayıt ve Silme İşlemleri', actions: widget.onSaved != null ? const [] : [
        OutlinedButton.icon(onPressed: _excel, icon: const Icon(Icons.table_view), label: const Text('Excel\'den toplu kayıt (.xlsx)')),
        const SizedBox(width: 8),
        OutlinedButton.icon(onPressed: () => _labels(items), icon: const Icon(Icons.qr_code_2), label: Text('Listedekilerin barkodunu yazdır (${items.length})')),
      ]),
      if (progress != null) LinearProgressIndicator(value: progress),
      if (widget.onSaved == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            key: const Key('scan'),
            controller: scanCtl,
            focusNode: scanFocus,
            autofocus: true,
            onSubmitted: _scan,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.qr_code_scanner, size: 30), hintText: 'BARKOD OKUT: kayıtlıysa bilgileri gelir, değilse yeni kayıt açılır', filled: true, fillColor: Brand.greenTint, border: OutlineInputBorder()),
          ),
        ),
      Expanded(
        child: Row(children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: q,
                      onChanged: (_) => _load(),
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara: kitap adı, yazar veya barkod', isDense: true, border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: by,
                    items: const [
                      DropdownMenuItem(value: 'hepsi', child: Text('Hepsi')),
                      DropdownMenuItem(value: 'ad', child: Text('Kitap adı')),
                      DropdownMenuItem(value: 'yazar', child: Text('Yazar')),
                      DropdownMenuItem(value: 'barkod', child: Text('Barkod')),
                    ],
                    onChanged: (v) { by = v!; _load(); },
                  ),
                ]),
                const SizedBox(height: 8),
                Expanded(
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: DataGridLite<Book>(
                      items: items,
                      selected: sel,
                      onTap: _fill,
                      columns: [
                        GridCol('Barkod', (b) => b.barcode, flex: 3),
                        GridCol('Kitap', (b) => b.title, flex: 5),
                        GridCol('Yazar', (b) => b.author, flex: 3),
                        GridCol('Tür', (b) => b.category, flex: 2),
                        GridCol('Adet', (b) => '${b.available ?? b.quantity}/${b.quantity}', width: 56),
                      ],
                    ),
                  ),
                ),
                Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('${items.length} kayıt  (Adet: rafta/toplam)'))),
              ]),
            ),
          ),
          SizedBox(
            width: 420,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 12),
              child: Card(
                child: ListView(padding: const EdgeInsets.all(14), children: [
                  Text(sel == null ? 'Yeni kitap' : 'Kitabı düzenle', style: Theme.of(context).textTheme.titleMedium),
                  if (scanned) ...[
                    const SizedBox(height: 8),
                    Container(
                      color: const Color(0xFFFFF3E0),
                      padding: const EdgeInsets.all(10),
                      child: Row(children: [
                        Expanded(
                          child: Text('Zaten kayıtlı (adet ${sel!.quantity})${sameCode > 1 ? '\nBu barkod $sameCode kitapta kayıtlı, listeden kontrol edin.' : ''}',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.deepOrange)),
                        ),
                        FilledButton.icon(onPressed: _addOne, icon: const Icon(Icons.plus_one), label: const Text('Adedi +1')),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    Labeled('Barkod numarası', bc, width: 368, suffix: IconButton(tooltip: 'Barkod üret', icon: const Icon(Icons.auto_fix_high), onPressed: _genBarcode)),
                    Labeled('Kitap adı', title, width: 368, focus: titleFocus),
                    Labeled('Yazar', author, width: 368),
                    Labeled('Yayınevi', pub, width: 178),
                    Labeled('Basım yılı', year, width: 178),
                    Labeled('Sayfa sayısı', pages, width: 178),
                    SizedBox(
                      width: 178,
                      child: Autocomplete<String>(
                        optionsBuilder: (v) => cats.where((c) => Repo.fold(c).contains(Repo.fold(v.text))),
                        onSelected: (v) => cat.text = v,
                        fieldViewBuilder: (c, ctl, fn, _) {
                          if (ctl.text != cat.text) ctl.text = cat.text;
                          ctl.addListener(() => cat.text = ctl.text);
                          return TextField(controller: ctl, focusNode: fn, decoration: const InputDecoration(labelText: 'Türü', isDense: true, border: OutlineInputBorder()));
                        },
                      ),
                    ),
                    Labeled('Demirbaş no', inv, width: 178),
                    Labeled('Adedi', qty, width: 178, number: true),
                    Labeled('Raf no', shelf, width: 178),
                    Labeled('Dolap no', cab, width: 178),
                    Labeled('Açıklama', desc, width: 368, maxLines: 2),
                  ]),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Kaydet')),
                    OutlinedButton.icon(onPressed: _next, icon: const Icon(Icons.add), label: const Text('Yeni kayıt')),
                    if (sel != null) OutlinedButton.icon(onPressed: () => _labels([sel!]), icon: const Icon(Icons.qr_code), label: const Text('Barkod yazdır')),
                    if (sel != null) OutlinedButton.icon(onPressed: _delete, icon: const Icon(Icons.delete_outline), label: const Text('Kaydı düş')),
                  ]),
                ]),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}
