import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../common.dart';
import '../theme.dart';
import 'books_page.dart';

/// Kitap verme: 3 adım. 1) Öğrenciyi isimle bul  2) Kitabı barkodla okut (veya listeden seç)  3) Onayla.
class LendPage extends StatefulWidget {
  const LendPage({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<LendPage> createState() => _LendPageState();
}

class _LendPageState extends State<LendPage> {
  final repo = Repo.i;
  final nameCtl = TextEditingController(), scanCtl = TextEditingController(), bookCtl = TextEditingController(), daysCtl = TextEditingController(text: '7');
  final nameFocus = FocusNode(), scanFocus = FocusNode(), giveFocus = FocusNode();

  int step = 0; // 0 öğrenci, 1 kitap, 2 onay
  List<Member> members = [];
  Map<int, (int, int)> counts = {};
  List<Book> books = [];
  List<Loan> memberLoans = [];
  Member? member;
  Book? book;
  int days = 7; // 0: alan boş/geçersiz
  int defaultDays = 7;
  static const maxDays = 9999; // pratikte sınırsız; tarih taşmasın diye
  final daysFocus = FocusNode();
  String? unknownCode; // okutulup bulunamayan barkod
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // Alana girince sayı seçili gelsin: yazılan rakam eskisinin sonuna eklenmesin.
    daysFocus.addListener(() {
      if (!daysFocus.hasFocus) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) daysCtl.selection = TextSelection(baseOffset: 0, extentOffset: daysCtl.text.length);
      });
    });
    repo.setting('default_days', '7').then((v) {
      if (!mounted) return;
      defaultDays = (int.tryParse(v) ?? 7).clamp(1, maxDays);
      setState(() => _setDays(defaultDays));
    });
    _loadMembers();
    WidgetsBinding.instance.addPostFrameCallback((_) => nameFocus.requestFocus());
  }

  Future<void> _loadMembers() async {
    final r = await repo.members(q: nameCtl.text, by: 'hepsi', status: 'aktif');
    final c = await repo.openLoanCounts();
    if (mounted) setState(() { members = r; counts = c; });
  }

  Future<void> _loadBooks() async {
    final r = await repo.books(q: bookCtl.text, limit: 100);
    if (mounted) setState(() => books = r);
  }

  void _setDays(int v) {
    days = v.clamp(1, maxDays);
    daysCtl.text = '$days';
  }

  /// Kayıtlı olmayan kitap: kayıt ekranını açar, kaydedilince emanete devam eder.
  Future<void> _registerBook() async {
    final saved = await Navigator.of(context).push<Book>(MaterialPageRoute(
      builder: (c) => Scaffold(
        appBar: AppBar(title: const Text('Kitap kaydet')),
        body: BooksPage(
          newBarcode: unknownCode,
          newTitle: bookCtl.text.trim(),
          onSaved: (b) => Navigator.of(c).pop(b),
        ),
      ),
    ));
    if (!mounted) return;
    final fresh = saved == null ? null : await repo.bookById(saved.id!);
    if (!mounted) return;
    _loadBooks();
    if (fresh == null) return scanFocus.requestFocus();
    setState(() => unknownCode = null);
    _pickBook(fresh);
  }

  // ───── adım geçişleri
  Future<void> _pickMember(Member m) async {
    final loans = await repo.openLoansOfMember(m.id!);
    if (!mounted) return;
    setState(() { member = m; memberLoans = loans; step = 1; book = null; unknownCode = null; });
    scanCtl.clear();
    bookCtl.clear();
    _loadBooks();
    WidgetsBinding.instance.addPostFrameCallback((_) => scanFocus.requestFocus());
  }

  void _pickBook(Book b) {
    if ((b.available ?? 1) <= 0) {
      ScanFeedback.error();
      return toast(context, '"${b.title}" şu an rafta yok, hepsi emanette.', error: true);
    }
    ScanFeedback.ok();
    setState(() { book = b; step = 2; unknownCode = null; });
    WidgetsBinding.instance.addPostFrameCallback((_) => giveFocus.requestFocus());
  }

  Future<void> _scan(String raw) async {
    final code = raw.trim();
    scanCtl.clear();
    if (code.isEmpty) return;
    final b = await repo.bookByBarcode(code);
    if (!mounted) return;
    setState(() => unknownCode = b == null ? code : null);
    if (b == null) {
      ScanFeedback.error();
      if (mounted) toast(context, '"$code" barkodlu kitap bulunamadı. Barkodu kontrol edin veya aşağıdan adıyla arayın.', error: true);
      return scanFocus.requestFocus();
    }
    _pickBook(b);
  }

  void _restart() {
    setState(() { step = 0; member = null; book = null; memberLoans = []; unknownCode = null; _setDays(defaultDays); });
    nameCtl.clear();
    _loadMembers();
    WidgetsBinding.instance.addPostFrameCallback((_) => nameFocus.requestFocus());
  }

  Future<void> _give() async {
    final m = member, b = book;
    if (m == null || b == null || busy || days < 1) return;
    setState(() => busy = true);
    await guard(context, () async {
      await repo.lend(m, b, days, session.user ?? '');
      ScanFeedback.ok();
      widget.onChanged?.call();
      if (mounted) toast(context, '"${b.title}" → ${m.fullName}   (teslim: ${dateFmt.format(DateTime.now().add(Duration(days: days)))})');
      _restart();
    });
    if (mounted) setState(() => busy = false);
  }

  // ───── görünüm
  Widget _stepper() {
    const labels = ['1  Öğrenciyi seç', '2  Kitabı okut', '3  Onayla'];
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) Expanded(child: Container(height: 2, color: i <= step ? Brand.green : Colors.black12)),
        InkWell(
          onTap: i < step ? () => setState(() => step = i) : null,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: i == step ? Brand.green : (i < step ? Brand.greenTint : Colors.white),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: i <= step ? Brand.green : Colors.black26),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (i < step) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.check_circle, size: 18, color: Brand.green)),
              Text(labels[i], style: TextStyle(fontWeight: FontWeight.w700, color: i == step ? Colors.white : (i < step ? Brand.greenDark : Colors.black54))),
            ]),
          ),
        ),
      ],
    ]);
  }

  Widget _memberChip() => Card(
        color: Brand.greenTint,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            const Icon(Icons.person, color: Brand.greenDark),
            const SizedBox(width: 10),
            Text(member!.fullName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            Text('${member!.classLabel}  •  No ${member!.studentNo}'),
            const Spacer(),
            TextButton.icon(onPressed: _restart, icon: const Icon(Icons.swap_horiz), label: const Text('Öğrenciyi değiştir')),
          ]),
        ),
      );

  Widget _stepStudent() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Kitabı alacak öğrencinin adını veya soyadını yazın (sınıf veya numara da olur).', style: TextStyle(fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: nameCtl,
          focusNode: nameFocus,
          autofocus: true,
          onChanged: (_) => _loadMembers(),
          onSubmitted: (_) {
            if (members.length == 1) _pickMember(members.first);
          },
          style: const TextStyle(fontSize: 18),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Örn: ayşe  veya  yılmaz  veya  9A', filled: true, fillColor: Brand.greenTint, border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        Text(members.length == 1 ? '1 öğrenci bulundu: Enter ile seçin' : '${members.length} öğrenci  •  seçmek için satıra tıklayın', style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 6),
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: members.isEmpty
                ? const Center(child: Text('Öğrenci bulunamadı', style: TextStyle(color: Colors.grey)))
                : ListView.separated(
                    itemCount: members.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final m = members[i];
                      final c = counts[m.id];
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(radius: 16, backgroundColor: Brand.greenTint, child: Text(m.firstName.isEmpty ? '?' : m.firstName[0].toUpperCase(), style: const TextStyle(color: Brand.greenDark, fontWeight: FontWeight.w700))),
                        title: Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${m.classLabel}  •  No ${m.studentNo}'),
                        trailing: c == null
                            ? null
                            : Chip(
                                visualDensity: VisualDensity.compact,
                                backgroundColor: c.$2 > 0 ? const Color(0xFFFFE0B2) : Brand.greenTint,
                                label: Text(c.$2 > 0 ? 'elinde ${c.$1} kitap (${c.$2} gecikmiş)' : 'elinde ${c.$1} kitap'),
                              ),
                        onTap: () => _pickMember(m),
                      );
                    },
                  ),
          ),
        ),
      ]);

  Widget _stepBook() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _memberChip(),
        if (memberLoans.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFFFFF3E0),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('DİKKAT: Bu öğrencinin elinde ${memberLoans.length} kitap var:', style: const TextStyle(fontWeight: FontWeight.w700)),
                for (final l in memberLoans) Text('•  ${l.bookTitle}  —  teslim: ${dateFmt.format(l.dueAt)}${l.delayDays() > 0 ? '  (${l.delayDays()} gün gecikmiş)' : ''}'),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 12),
        const Text('Kitabın barkodunu okuyucuyla okutun:', style: TextStyle(fontSize: 14)),
        const SizedBox(height: 6),
        TextField(
          controller: scanCtl,
          focusNode: scanFocus,
          autofocus: true,
          onSubmitted: _scan,
          style: const TextStyle(fontSize: 18),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.qr_code_scanner), hintText: 'Barkod okutun...', filled: true, fillColor: Brand.greenTint, border: OutlineInputBorder()),
        ),
        if (unknownCode != null || (books.isEmpty && bookCtl.text.trim().isNotEmpty)) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(unknownCode != null ? '"$unknownCode" barkodlu kitap kayıtlı değil.' : 'Bu isimde kitap kayıtlı değil.', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w600))),
            FilledButton.icon(onPressed: _registerBook, icon: const Icon(Icons.library_add), label: const Text('Kitabı kaydet')),
          ]),
        ],
        const SizedBox(height: 14),
        const Text('Barkod yoksa kitabı adından veya yazarından bulun:', style: TextStyle(fontSize: 14)),
        const SizedBox(height: 6),
        TextField(controller: bookCtl, onChanged: (_) => _loadBooks(), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Kitap adı / yazar', isDense: true, border: OutlineInputBorder())),
        const SizedBox(height: 6),
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: DataGridLite<Book>(
              items: books,
              onTap: _pickBook,
              rowColor: (b) => (b.available ?? 1) <= 0 ? Colors.red.withValues(alpha: .10) : null,
              columns: [GridCol('Kitap', (b) => b.title, flex: 5), GridCol('Yazar', (b) => b.author, flex: 3), GridCol('Barkod', (b) => b.barcode, flex: 3), GridCol('Rafta', (b) => (b.available ?? b.quantity) <= 0 ? 'YOK' : '${b.available ?? b.quantity}', width: 56)],
            ),
          ),
        ),
      ]);

  Widget _stepConfirm() {
    final due = DateTime.now().add(Duration(days: days));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Emanet özeti', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Brand.greenDark)),
                const Divider(height: 24),
                _row(Icons.person, 'Öğrenci', '${member!.fullName}  (${member!.classLabel}, No ${member!.studentNo})'),
                _row(Icons.menu_book, 'Kitap', book!.title),
                _row(Icons.edit, 'Yazar', book!.author.isEmpty ? '-' : book!.author),
                _row(Icons.qr_code, 'Barkod', book!.barcode.isEmpty ? '-' : book!.barcode),
                const Divider(height: 24),
                Row(children: [
                  const Text('Kaç gün verilsin?', style: TextStyle(fontWeight: FontWeight.w600)),
                  const Spacer(),
                  IconButton.filledTonal(onPressed: days > 1 ? () => setState(() => _setDays(days - 1)) : null, icon: const Icon(Icons.remove)),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      key: const Key('days'),
                      controller: daysCtl,
                      focusNode: daysFocus,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                      decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                      onChanged: (v) => setState(() => days = int.tryParse(v) ?? 0),
                      onSubmitted: (_) => _give(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(onPressed: () => setState(() => _setDays(days + 1)), icon: const Icon(Icons.add)),
                ]),
                const SizedBox(height: 6),
                _row(Icons.event, 'Veriliş', dateFmt.format(DateTime.now())),
                _row(Icons.event_available, 'Teslim tarihi', days < 1 ? 'Gün sayısı girin' : dateFmt.format(due)),
                if (memberLoans.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text('DİKKAT: Öğrencinin elinde zaten ${memberLoans.length} kitap var.', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w600))),
                const SizedBox(height: 18),
                Row(children: [
                  OutlinedButton.icon(onPressed: () => setState(() => step = 1), icon: const Icon(Icons.arrow_back), label: const Text('Geri')),
                  const Spacer(),
                  FilledButton.icon(
                    focusNode: giveFocus,
                    autofocus: true,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    onPressed: busy || days < 1 ? null : _give,
                    icon: const Icon(Icons.check),
                    label: const Text('KİTABI VER'),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(IconData i, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 18, color: Brand.greenDark),
          const SizedBox(width: 10),
          SizedBox(width: 110, child: Text(k, style: const TextStyle(color: Colors.black54))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PageTitle('Emanet Kitap Verme'),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: _stepper()),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: switch (step) { 0 => _stepStudent(), 1 => _stepBook(), _ => _stepConfirm() },
          ),
        ),
      ]);
}
