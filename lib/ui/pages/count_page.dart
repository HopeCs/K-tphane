import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../services/stock_count.dart';
import '../common.dart';
import '../theme.dart';
import 'books_page.dart';

/// Kitap Kontrol: raftaki kitaplar okutulur; bitince okutulmayanlar kayıttan düşülür.
class CountPage extends StatefulWidget {
  const CountPage({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<CountPage> createState() => _CountPageState();
}

class _CountPageState extends State<CountPage> {
  final repo = Repo.i;
  late final stock = StockCount(repo.db);
  final scanCtl = TextEditingController(), countCtl = TextEditingController();
  final scanFocus = FocusNode();
  List<Book> all = [];
  Map<int, int> counts = {};
  Book? current;
  String? unknownCode;
  bool busy = false;

  /// Okutmalar sırayla işlenir: okuyucu hızlı basınca sayı kaybolmasın.
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => scanFocus.requestFocus());
  }

  Future<void> _load() async {
    final b = await repo.books();
    final c = await stock.counts();
    if (mounted) setState(() { all = b; counts = c; });
  }

  void _show(Book b) {
    setState(() { current = b; unknownCode = null; });
    countCtl.text = '${counts[b.id] ?? 0}';
  }

  void _scan(String raw) {
    scanCtl.clear();
    scanFocus.requestFocus();
    if (raw.trim().isEmpty) return;
    _queue = _queue.then((_) => _handle(raw.trim())).catchError((Object e) {
      if (mounted) toast(context, 'Hata: $e', error: true);
    });
  }

  Future<void> _handle(String code) async {
    final found = await stock.matches(code);
    if (!mounted) return;
    if (found.isEmpty) {
      ScanFeedback.error();
      setState(() { current = null; unknownCode = code; });
      return;
    }
    var book = found.length == 1 ? found.first : null;
    book ??= await showDialog<Book>(
      context: context,
      builder: (d) => SimpleDialog(
        title: const Text('Bu barkod birden çok kitapta. Elinizdeki hangisi?'),
        children: [for (final b in found) SimpleDialogOption(onPressed: () => Navigator.pop(d, b), child: Text('${b.title}  —  ${b.author}'))],
      ),
    );
    if (book == null || !mounted) return;
    await stock.add(book.id!);
    ScanFeedback.ok();
    await _load();
    if (mounted) _show(book);
    scanFocus.requestFocus();
  }

  Future<void> _setCount(Book b, int n) async {
    setState(() => n > 0 ? counts[b.id!] = n : counts.remove(b.id));
    await stock.setCount(b.id!, n);
  }

  Future<void> _register() async {
    final saved = await Navigator.of(context).push<Book>(MaterialPageRoute(
      builder: (c) => Scaffold(
        appBar: AppBar(title: const Text('Kitap kaydet')),
        body: BooksPage(newBarcode: unknownCode, onSaved: (b) => Navigator.of(c).pop(b)),
      ),
    ));
    if (saved == null || !mounted) return;
    await stock.add(saved.id!);
    await _load();
    if (mounted) _show(saved);
    scanFocus.requestFocus();
  }

  Future<void> _finish() async {
    await _queue;
    final plan = await stock.plan();
    if (!mounted) return;
    final ok = await showDialog<bool>(context: context, builder: (_) => _FinishDialog(plan));
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    await guard(context, () async {
      final done = await stock.finish();
      await _load();
      widget.onChanged?.call();
      if (!mounted) return;
      setState(() => current = null);
      toast(context, 'Sayım bitti: ${done.removed.length} kitap düşüldü, ${done.changed.length} kitabın adedi güncellendi.');
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> _cancel() async {
    if (!await confirm(context, 'Sayımı iptal et', 'Okutmaların hepsi silinir. Kitap kayıtlarına dokunulmaz.', yes: 'İptal et')) return;
    await _queue;
    await stock.cancel();
    await _load();
    if (mounted) setState(() { current = null; unknownCode = null; });
  }

  Widget _currentCard() {
    if (unknownCode != null) {
      return Card(
        color: const Color(0xFFFFF3E0),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(child: Text('"$unknownCode" barkodlu kitap kayıtlı değil.', style: const TextStyle(fontWeight: FontWeight.w700))),
            FilledButton.icon(onPressed: _register, icon: const Icon(Icons.library_add), label: const Text('Kitabı kaydet')),
          ]),
        ),
      );
    }
    final b = current;
    if (b == null) return const SizedBox.shrink();
    return Card(
      color: Brand.greenTint,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('${b.author}  •  kayıtlı adet ${b.quantity}'),
            ]),
          ),
          const Text('Okutulan:  '),
          SizedBox(
            width: 90,
            child: TextField(
              key: const Key('countN'),
              controller: countCtl,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
              onTap: () => countCtl.selection = TextSelection(baseOffset: 0, extentOffset: countCtl.text.length),
              onChanged: (v) => _setCount(b, int.tryParse(v) ?? 0),
              onSubmitted: (_) => scanFocus.requestFocus(),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: () { countCtl.text = '0'; _setCount(b, 0); }, child: const Text('Sıfırla')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counted = all.where((b) => counts.containsKey(b.id)).toList();
    final total = counted.fold<int>(0, (n, b) => n + counts[b.id]!);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const PageTitle('Kitap Kontrol (Raf Sayımı)'),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              key: const Key('countScan'),
              controller: scanCtl,
              focusNode: scanFocus,
              onSubmitted: _scan,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.qr_code_scanner), hintText: 'Raftaki kitabın barkodunu okutun...', filled: true, fillColor: Brand.greenTint, border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            _currentCard(),
            const SizedBox(height: 8),
            Text('${counted.length} kayıt okutuldu ($total adet)  •  ${all.length - counted.length} kayıt henüz okutulmadı', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Expanded(
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: DataGridLite<Book>(
                  items: counted,
                  onTap: _show,
                  columns: [
                    GridCol('Kitap', (b) => b.title, flex: 5),
                    GridCol('Yazar', (b) => b.author, flex: 3),
                    GridCol('Barkod', (b) => b.barcode, flex: 3),
                    GridCol('Kayıtlı', (b) => '${b.quantity}', width: 60),
                    GridCol('Okutulan', (b) => '${counts[b.id]}', width: 70),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Expanded(child: Text('Bütün raflar bitmeden "Sayımı bitir" demeyin.', style: TextStyle(color: Colors.black54))),
              OutlinedButton(onPressed: counted.isEmpty || busy ? null : _cancel, child: const Text('Sayımı iptal et')),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: counted.isEmpty || busy ? null : _finish, icon: const Icon(Icons.done_all), label: const Text('Sayımı bitir')),
            ]),
          ]),
        ),
      ),
    ]);
  }
}

class _FinishDialog extends StatefulWidget {
  const _FinishDialog(this.plan);
  final StockPlan plan;
  @override
  State<_FinishDialog> createState() => _FinishDialogState();
}

class _FinishDialogState extends State<_FinishDialog> {
  String typed = '';

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final ok = const {'SİL', 'SIL', 'sil', 'Sil'}.contains(typed.trim());
    final lines = [
      for (final b in plan.removed) 'DÜŞECEK:  ${b.title}  —  ${b.author}  (adet ${b.quantity})',
      for (final (b, n) in plan.changed) 'ADET ${b.quantity} → $n:  ${b.title}  —  ${b.author}',
    ];
    return AlertDialog(
      title: const Text('Sayımı bitir'),
      content: SizedBox(
        width: 640,
        height: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${plan.removed.length} KİTAP KAYITTAN DÜŞECEK', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.red.shade800)),
          Text('${plan.changed.length} kitabın adedi değişecek. Emanetteki kitaplar adede dahildir.'),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: lines.length,
              itemBuilder: (_, i) => Text(lines[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('confirmDelete'),
            decoration: const InputDecoration(labelText: 'Onaylamak için SİL yazın', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => typed = v),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: ok ? () => Navigator.pop(context, true) : null, child: const Text('Bitir ve uygula')),
      ],
    );
  }
}
