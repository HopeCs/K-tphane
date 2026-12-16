import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../services/barcode_repair.dart';
import '../../services/excel_service.dart';
import '../../services/isbn_lookup.dart';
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
      pub = TextEditingController(), pages = TextEditingController(),
      cat = TextEditingController(), inv = TextEditingController(), shelf = TextEditingController(),
      cab = TextEditingController(), qty = TextEditingController(text: '1'), desc = TextEditingController();
  final scanCtl = TextEditingController();
  final scanFocus = FocusNode(), titleFocus = FocusNode();
  final wandFocus = FocusNode(skipTraversal: true); // Tab: barkod -> kitap adı
  bool onlyOurs = false; // yalnız barkodunu bizim verdiklerimiz
  Set<int> ours = {}; // etiketi basılacaklar: listede boyanır
  Map<int, String> places = {}; // kitap id -> rafta kaçıncı ("7", adet fazlaysa "7-9")
  bool scanned = false; // formdaki kitap barkod okutularak mı geldi
  int sameCode = 0; // okutulan barkodu taşıyan kitap sayısı
  bool rebind = false; // sıradaki okutma seçili kitabın barkodunu değiştirir
  List<Book> items = [];
  List<String> cats = [], authors = [], publishers = [];
  Book? sel;
  String by = 'hepsi';
  String? cabFilter, shelfFilter; // null = hepsi
  List<String> cabs = [], shelves = [];
  double? progress;
  bool camera = false;
  String? camSeen; // kamera aynı kitabı saniyede defalarca okur

  @override
  void initState() {
    super.initState();
    bc.text = widget.newBarcode ?? '';
    title.text = widget.newTitle ?? '';
    _load();
    _suggestInv();
  }

  Future<void> _load() async {
    var r = onlyOurs ? await repo.ownBarcodeBooks(q: q.text, by: by) : await repo.books(q: q.text, by: by);
    final all = await repo.books();
    List<String> distinct(Iterable<String> v) => v.where((x) => x.isNotEmpty).toSet().toList()
      ..sort((a, b) => (int.tryParse(a) ?? 0) != (int.tryParse(b) ?? 0) ? (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0) : a.compareTo(b));
    cabs = distinct(all.map((b) => b.cabinetNo));
    if (!cabs.contains(cabFilter)) cabFilter = null;
    // Dolap seçiliyse raf listesi yalnız o dolabın rafları.
    shelves = distinct(all.where((b) => cabFilter == null || b.cabinetNo == cabFilter).map((b) => b.shelfNo));
    if (!shelves.contains(shelfFilter)) shelfFilter = null;
    r = r.where((b) => (cabFilter == null || b.cabinetNo == cabFilter) && (shelfFilter == null || b.shelfNo == shelfFilter)).toList();
    final c = await repo.categories();
    // Demirbaş sırası alttan yukarı: 1 en altta, son kayıt en üstte.
    int no(Book b) => Repo.inventoryNumbers(b.inventoryNo)?.first ?? 0;
    r.sort((a, b) => no(b).compareTo(no(a)));
    // shortcut: sıra demirbaş no'ya (kayıt sırasına) göre; raftaki yer değişirse tutmaz, o zaman elle "sıra" alanı gerekir.
    final byShelf = [for (final b in all) if (b.cabinetNo.isNotEmpty && b.shelfNo.isNotEmpty) b]
      ..sort((a, b) => no(a) != no(b) ? no(a).compareTo(no(b)) : a.id!.compareTo(b.id!));
    final last = <(String, String), int>{}, order = <int, String>{};
    for (final b in byShelf) {
      final key = (b.cabinetNo, b.shelfNo), from = (last[key] ?? 0) + 1, to = from + b.quantity - 1;
      last[key] = to;
      order[b.id!] = from == to ? '$from' : '$from-$to';
    }
    final o = (await repo.unprintedLabels()).map((b) => b.id!).toSet();
    final a = await repo.suggestions('author'), p = await repo.suggestions('publisher');
    if (mounted) setState(() { items = r; places = order; cats = c; ours = o; authors = a; publishers = p; });
  }

  /// Yazdıkça öneren kutu. Ok tuşu + Enter ya da tıklama seçer; yeni ad aynen kalır.
  Widget _suggest(String label, TextEditingController target, List<String> options, {double width = 368, int minChars = 2}) => SizedBox(
        width: width,
        child: Autocomplete<String>(
          optionsBuilder: (v) => v.text.length < minChars ? const <String>[] : options.where((o) => Repo.fold(o).contains(Repo.fold(v.text))).take(20),
          onSelected: (v) => target.text = v,
          fieldViewBuilder: (c, ctl, fn, submit) {
            if (ctl.text != target.text) ctl.text = target.text;
            ctl.addListener(() => target.text = ctl.text);
            return TextField(controller: ctl, focusNode: fn, onSubmitted: (_) => submit(), decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()));
          },
        ),
      );

  /// Yeni kayıt formunda sıradaki demirbaş no ile son tür/raf/dolap hazır gelir; elle değiştirilebilir.
  Future<void> _suggestInv() async {
    final no = await repo.nextInventoryNo();
    final lastShelf = await repo.setting('last_shelf'), lastCab = await repo.setting('last_cabinet');
    final lastCat = await repo.setting('last_category');
    if (!mounted || sel != null) return;
    for (final (box, value) in [(inv, no), (shelf, lastShelf), (cab, lastCab), (cat, lastCat)]) {
      if (box.text.isEmpty) box.text = value;
    }
    setState(() {}); // tür kutusu yeniden çizilince değeri alır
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
    if (rebind && sel != null && !Barcodes.isPlaceholder(code)) {
      ScanFeedback.ok();
      bc.text = code;
      return _save();
    }
    // "0", "1" gibi yer tutucular kitap tanımlamaz.
    final found = Barcodes.isPlaceholder(code) ? <Book>[] : (await repo.books(q: code, by: 'barkod')).where((b) => b.barcode == code).toList();
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScanFeedback.ok();
    if (found.isEmpty) {
      _fill(null);
      bc.text = code;
      titleFocus.requestFocus();
      return _autofill(code);
    }
    _fill(items.where((b) => b.id == found.first.id).firstOrNull ?? found.first);
    setState(() { scanned = true; sameCode = found.length; });
    scanFocus.requestFocus();
  }

  /// İnternetten gelen bilgi yalnız boş kutulara yazılır; kaydetmek kullanıcıda.
  Future<void> _autofill(String code) async {
    final info = await IsbnLookup.find(code);
    if (info == null || !mounted || sel != null || bc.text != code) return;
    for (final (box, value) in [(title, info.title), (author, info.author), (pub, info.publisher), (pages, info.pages)]) {
      if (box.text.isEmpty) box.text = value;
    }
    setState(() {});
  }

  void _onCamera(BarcodeCapture capture) {
    final code = capture.barcodes.firstOrNull?.rawValue;
    // Kaydedilmemiş yeni kitap formda dururken başka okuma onu silmesin.
    if (code == null || code == camSeen || (sel == null && title.text.isNotEmpty)) return;
    camSeen = code;
    _scan(code);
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
    rebind = false;
    bc.text = b?.barcode ?? '';
    title.text = b?.title ?? '';
    author.text = b?.author ?? '';
    pub.text = b?.publisher ?? '';
    pages.text = b?.pages ?? '';
    cat.text = b?.category ?? '';
    inv.text = b?.inventoryNo ?? '';
    shelf.text = b?.shelfNo ?? '';
    cab.text = b?.cabinetNo ?? '';
    qty.text = '${b?.quantity ?? 1}';
    desc.text = b?.description ?? '';
    setState(() {});
    if (b == null) _suggestInv();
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
    final auto = Barcodes.isPlaceholder(target.barcode);
    await guard(context, () async {
      await repo.saveBook(target);
      if (sel == null) {
        await repo.setSetting('last_shelf', shelf.text.trim());
        await repo.setSetting('last_cabinet', cab.text.trim());
        await repo.setSetting('last_category', b.category);
      }
      await _load();
      if (!mounted) return;
      bigToast(context, done, '${target.title}  •  adet ${target.quantity}${auto ? '\nBarkod verildi: ${target.barcode}' : ''}');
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

  Future<void> _genBarcode() async {
    bc.text = await repo.nextBarcode();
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

  /// Yalnız barkodunu bizim verdiğimiz kitaplar, her kopyaya bir etiket.
  Future<void> _printOurs() async {
    await repo.assignMissingBarcodes();
    final list = await repo.unprintedLabels();
    await _load();
    if (!mounted) return;
    if (list.isEmpty) return toast(context, 'Basılacak yeni etiket yok.', error: true);
    if (await _labels([for (final b in list) ...List.filled(b.quantity, b)])) { // vazgeçilirse işaretlenmez
      await repo.markPrinted(list);
      await _load();
    }
  }

  Future<bool> _labels(List<Book> books) async {
    var printed = false;
    await guard(context, () async {
      final pdf = await PdfService.create();
      printed = await pdf.printPdf(await pdf.bookLabels(books), 'Kitap barkodları');
    });
    return printed;
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageTitle('Kitap Kayıt ve Silme İşlemleri', actions: widget.onSaved != null ? const [] : [
        OutlinedButton.icon(onPressed: _excel, icon: const Icon(Icons.table_view), label: const Text('Excel\'den toplu kayıt (.xlsx)')),
        const SizedBox(width: 8),
        OutlinedButton.icon(onPressed: _printOurs, icon: const Icon(Icons.qr_code_2), label: Text('Bizim barkodları yazdır (${ours.length})')),
      ]),
      if (progress != null) LinearProgressIndicator(value: progress),
      if (widget.onSaved == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(children: [Expanded(child: TextField(
            key: const Key('scan'),
            controller: scanCtl,
            focusNode: scanFocus,
            autofocus: true,
            onSubmitted: _scan,
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.qr_code_scanner, size: 30), hintText: rebind ? 'YENİ BARKODU OKUTUN: seçili kitaba yazılır' : 'BARKOD OKUT: kayıtlıysa bilgileri gelir, değilse yeni kayıt açılır', filled: true, fillColor: rebind ? const Color(0xFFFFF3E0) : Brand.greenTint, border: const OutlineInputBorder()),
          )),
            if (Platform.isMacOS) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => setState(() { camera = !camera; camSeen = null; }),
                icon: Icon(camera ? Icons.videocam_off : Icons.videocam),
                label: Text(camera ? 'Kamerayı kapat' : 'Kamerayla okut'),
              ),
            ],
          ]),
        ),
      if (camera) SizedBox(height: 220, width: double.infinity, child: MobileScanner(onDetect: _onCamera)),
      Expanded(
        child: Row(children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
              child: Column(children: [
                TextField(
                  controller: q,
                  onChanged: (_) => _load(),
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara: ad, yazar, barkod', isDense: true, border: OutlineInputBorder()),
                ),
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  FilterChip(
                    label: const Text('Bizim barkodlar'),
                    selected: onlyOurs,
                    onSelected: (v) => guard(context, () async {
                      onlyOurs = v;
                      if (v) await repo.assignMissingBarcodes();
                      await _load();
                    }),
                  ),
                  DropdownButton<String>(
                    value: by,
                    items: const [
                      DropdownMenuItem(value: 'hepsi', child: Text('Hepsi')),
                      DropdownMenuItem(value: 'ad', child: Text('Kitap adı')),
                      DropdownMenuItem(value: 'yazar', child: Text('Yazar')),
                      DropdownMenuItem(value: 'barkod', child: Text('Barkod')),
                      DropdownMenuItem(value: 'demirbas', child: Text('Demirbaş no')),
                    ],
                    onChanged: (v) { by = v!; _load(); },
                  ),
                  DropdownButton<String?>(
                    value: cabFilter,
                    items: [const DropdownMenuItem(value: null, child: Text('Dolap: hepsi')), for (final c in cabs) DropdownMenuItem(value: c, child: Text('Dolap $c'))],
                    onChanged: (v) { cabFilter = v; _load(); },
                  ),
                  DropdownButton<String?>(
                    value: shelfFilter,
                    items: [const DropdownMenuItem(value: null, child: Text('Raf: hepsi')), for (final s in shelves) DropdownMenuItem(value: s, child: Text('Raf $s'))],
                    onChanged: (v) { shelfFilter = v; _load(); },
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
                      rowColor: (b) => ours.contains(b.id) ? Colors.orange.withValues(alpha: .18) : null,
                      columns: [
                        GridCol('Demirbaş', (b) => b.inventoryNo, width: 110),
                        GridCol('Barkod', (b) => b.barcode, flex: 3),
                        GridCol('Kitap', (b) => b.title, flex: 5),
                        GridCol('Yazar', (b) => b.author, flex: 3),
                        GridCol('Tür', (b) => b.category, flex: 2),
                        GridCol('Sıra', (b) => places[b.id] ?? '', width: 60),
                        GridCol('Adet', (b) => '${b.available ?? b.quantity}/${b.quantity}', width: 56),
                      ],
                    ),
                  ),
                ),
                Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('${items.length} kayıt  (Adet: rafta/toplam)  •  turuncu = barkodu bizim, etiket basılacak'))),
              ]),
            ),
          ),
          SizedBox(
            width: 420,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 12),
              child: Card(
                child: ListView(padding: const EdgeInsets.all(14), children: [
                  Text(sel == null ? 'Yeni kitap' : 'Kitabı düzenle${places[sel!.id] == null ? '' : '  •  rafta ${places[sel!.id]}. sırada'}', style: Theme.of(context).textTheme.titleMedium),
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
                    Labeled('Barkod numarası', bc, width: 368, suffix: IconButton(focusNode: wandFocus, tooltip: 'Barkod üret', icon: const Icon(Icons.auto_fix_high), onPressed: _genBarcode)),
                    Labeled('Kitap adı', title, width: 368, focus: titleFocus),
                    _suggest('Yazar', author, authors),
                    _suggest('Yayınevi', pub, publishers),
                    Labeled('Sayfa sayısı', pages, width: 178),
                    _suggest('Türü', cat, cats, width: 178, minChars: 0),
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
                    if (sel != null) OutlinedButton.icon(onPressed: () => _labels(List.filled(sel!.quantity, sel!)), icon: const Icon(Icons.qr_code), label: Text('Barkod yazdır (${sel!.quantity})')),
                    if (sel != null && widget.onSaved == null)
                      OutlinedButton.icon(
                        onPressed: () { setState(() { rebind = !rebind; camSeen = null; }); scanFocus.requestFocus(); },
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(rebind ? 'Vazgeç' : 'Barkod değiştir'),
                      ),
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
