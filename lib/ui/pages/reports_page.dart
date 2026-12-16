import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../services/excel_service.dart';
import '../../services/pdf_service.dart';
import '../../services/reports.dart';
import '../common.dart';

/// Rapor sonucunu gösterir; yazdır / PDF kaydet / Excel kaydet.
Future<void> showReport(BuildContext c, ReportData d) => showDialog<void>(
      context: c,
      builder: (_) => Dialog.fullscreen(child: _ReportView(d)),
    );

class _ReportView extends StatelessWidget {
  const _ReportView(this.d);
  final ReportData d;

  @override
  Widget build(BuildContext context) {
    final cols = [for (var i = 0; i < d.columns.length; i++) GridCol<List<String>>(d.columns[i], (r) => r[i], flex: i == 0 ? 3 : 2)];
    return Scaffold(
      appBar: AppBar(
        title: Text(d.title),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.print),
            label: const Text('Yazdır'),
            onPressed: () => guard(context, () async {
              final pdf = await PdfService.create();
              await pdf.printPdf(await pdf.reportPdf(d, await Institution.load(Repo.i)), d.title, format: PdfService.reportFormat(d));
            }),
          ),
          TextButton.icon(
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('PDF kaydet'),
            onPressed: () => guard(context, () async {
              final pdf = await PdfService.create();
              final bytes = await pdf.reportPdf(d, await Institution.load(Repo.i));
              final ok = await saveBytes('rapor_${ExcelService.stamp()}.pdf', bytes);
              if (ok && context.mounted) toast(context, 'PDF kaydedildi.');
            }),
          ),
          TextButton.icon(
            icon: const Icon(Icons.table_chart),
            label: const Text('Excel kaydet'),
            onPressed: () => guard(context, () async {
              final bytes = ExcelService(Repo.i).reportBytes(d);
              final ok = await saveBytes('rapor_${ExcelService.stamp()}.xlsx', bytes);
              if (ok && context.mounted) toast(context, 'Excel kaydedildi.');
            }),
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ],
      ),
      body: Column(children: [
        Expanded(child: DataGridLite<List<String>>(columns: cols, items: d.rows)),
        Padding(padding: const EdgeInsets.all(8), child: Align(alignment: Alignment.centerLeft, child: Text('${d.rows.length} kayıt'))),
      ]),
    );
  }
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final repo = Repo.i;
  late final rep = Reports(repo);
  List<String> cats = [], authors = [];
  String? cat, author;
  DateTime from = DateTime.now().subtract(const Duration(days: 30)), to = DateTime.now(), day = DateTime.now();
  double minBooks = 5;

  // “Üye detay” sekmesi
  final mq = TextEditingController();
  List<Member> members = [];
  Member? member;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final c = await repo.categories();
    final a = await repo.authors();
    final m = await repo.members();
    if (mounted) setState(() { cats = c; authors = a; members = m; });
  }

  void _run(Future<ReportData> Function() f) => guard(context, () async => showReport(context, await f()));

  Widget _btn(IconData i, String t, Future<ReportData> Function() f) => SizedBox(
        width: 300,
        child: OutlinedButton.icon(onPressed: () => _run(f), icon: Icon(i, size: 18), label: Align(alignment: Alignment.centerLeft, child: Text(t))),
      );

  Widget _datePick(String label, DateTime v, void Function(DateTime) set) => OutlinedButton.icon(
        onPressed: () async { final d = await pickDate(context, v); if (d != null) setState(() => set(d)); },
        icon: const Icon(Icons.event, size: 18),
        label: Text('$label ${dateFmt.format(v)}'),
      );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PageTitle('Rapor Sayfası'),
        const TabBar(tabs: [Tab(text: 'Kitap Listesi Raporları'), Tab(text: 'Kimi Neyi Okudu'), Tab(text: 'Üye Kitap Okuma Detaylı İnceleme')]),
        Expanded(
          child: TabBarView(children: [
            // ── 1. sekme
            ListView(padding: const EdgeInsets.all(16), children: [
              Wrap(spacing: 24, runSpacing: 24, crossAxisAlignment: WrapCrossAlignment.start, children: [
                Column(spacing: 8, children: [
                  _btn(Icons.library_books, 'Tüm kitapları listele', rep.allBooks),
                  _btn(Icons.bar_chart, 'Kitap istatistiği', rep.bookStats),
                  _btn(Icons.category, 'Kitapları türlerine göre listele', () => rep.booksByCategory()),
                  _btn(Icons.people, 'Üye listesini göster', rep.memberList),
                  _btn(Icons.school_outlined, 'Mezun öğrencileri göster', rep.graduates),
                  _btn(Icons.school, 'Üyeleri sınıfa göre listele', rep.membersByClass),
                  _btn(Icons.menu_book, 'Kitap bulunan üyeleri göster', rep.membersHoldingBooks),
                  _btn(Icons.alarm, 'Kitap getirmeyi geciktiren üyeler', rep.overdue),
                  _btn(Icons.gavel, 'Ceza puanları', rep.penalties),
                  _btn(Icons.person_off, 'Kitap almayan üyeleri göster', rep.membersWithoutBooks),
                  _btn(Icons.person, 'Kitap alan üyeleri göster', rep.membersWithBooks),
                  _btn(Icons.list_alt, 'Yazar listesini göster', rep.authorList),
                ]),
                SizedBox(
                  width: 330,
                  child: Column(spacing: 10, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    DropdownButtonFormField<String>(
                      initialValue: cat,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Kitap türü seç', isDense: true, border: OutlineInputBorder()),
                      items: [for (final c in cats) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
                      onChanged: (v) => setState(() => cat = v),
                    ),
                    FilledButton.tonal(onPressed: cat == null ? null : () => _run(() => rep.booksByCategory(category: cat)), child: const Text('Seçili türdeki kitapları göster')),
                    const SizedBox(height: 6),
                    Autocomplete<String>(
                      optionsBuilder: (v) => v.text.isEmpty ? authors.take(30) : authors.where((a) => Repo.fold(a).contains(Repo.fold(v.text))).take(30),
                      onSelected: (v) => setState(() => author = v),
                      fieldViewBuilder: (c, ctl, fn, _) => TextField(controller: ctl, focusNode: fn, onChanged: (v) => author = authors.contains(v) ? v : null, decoration: const InputDecoration(labelText: 'Yazar seç / ara', isDense: true, border: OutlineInputBorder())),
                    ),
                    FilledButton.tonal(onPressed: author == null ? null : () => _run(() => rep.booksByAuthor(author!)), child: const Text('Seçili yazarın kitaplarını listele')),
                    FilledButton.tonal(onPressed: author == null ? null : () => _run(() => rep.whoReadAuthor(author!)), child: const Text('Bu yazarı kimler okudu?')),
                  ]),
                ),
                SizedBox(
                  width: 360,
                  child: Column(spacing: 10, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(spacing: 8, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Text('İki tarih aralığında kitap alanlar', style: TextStyle(fontWeight: FontWeight.w600)),
                          Row(spacing: 8, children: [Expanded(child: _datePick('Başlangıç', from, (d) => from = d)), Expanded(child: _datePick('Bitiş', to, (d) => to = d))]),
                          FilledButton.tonal(onPressed: () => _run(() => rep.loansBetween(from, to)), child: const Text('Listele')),
                        ]),
                      ),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(spacing: 8, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Text('Tarihe göre kitap alan üyeler', style: TextStyle(fontWeight: FontWeight.w600)),
                          _datePick('Tarih', day, (d) => day = d),
                          FilledButton.tonal(onPressed: () => _run(() => rep.loansOnDate(day)), child: const Text('Göster')),
                        ]),
                      ),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const Text('Kitap sayısına göre filtreleme', style: TextStyle(fontWeight: FontWeight.w600)),
                          Slider(value: minBooks, min: 1, max: 50, divisions: 49, label: '${minBooks.round()}', onChanged: (v) => setState(() => minBooks = v)),
                          Text('En az ${minBooks.round()} kitap almış olanlar'),
                          const SizedBox(height: 6),
                          FilledButton.tonal(onPressed: () => _run(() => rep.topReaders(min: minBooks.round())), child: const Text('En çok kitap alanları listele')),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ]),
            ]),
            // ── 2. sekme: kitap seç, kimler okudu
            _WhoRead(repo: repo),
            // ── 3. sekme: üye detay
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                TextField(
                  controller: mq,
                  onChanged: (v) async {
                    final r = await repo.members(q: v);
                    if (mounted) setState(() => members = r);
                  },
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Öğrenci ara: ad, soyad veya numara', isDense: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: DataGridLite<Member>(
                      items: members,
                      selected: member,
                      onTap: (m) => setState(() => member = m),
                      onDoubleTap: (m) => _run(() => rep.memberDetail(m)),
                      columns: [GridCol('Ad', (m) => m.firstName, flex: 3), GridCol('Soyad', (m) => m.lastName, flex: 3), GridCol('Sınıf', (m) => m.classLabel, flex: 1), GridCol('No', (m) => m.studentNo, flex: 1)],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  FilledButton.icon(
                    onPressed: member == null ? null : () => _run(() => rep.memberDetail(member!)),
                    icon: const Icon(Icons.info_outline),
                    label: const Text('Üye hakkında ayrıntılı bilgi (okuduğu kitaplar, ceza puanı)'),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Seçilen kitabı kimlerin okuduğu.
class _WhoRead extends StatefulWidget {
  const _WhoRead({required this.repo});
  final Repo repo;
  @override
  State<_WhoRead> createState() => _WhoReadState();
}

class _WhoReadState extends State<_WhoRead> {
  final q = TextEditingController();
  List<Book> books = [];
  Book? sel;
  List<Loan> readers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await widget.repo.books(q: q.text, limit: 300);
    if (mounted) setState(() => books = r);
  }

  Future<void> _pick(Book b) async {
    final rows = await widget.repo.loansWhere('l.book_barcode=? AND l.book_title=?', [b.barcode, b.title], order: 'l.loaned_at DESC');
    if (mounted) setState(() { sel = b; readers = rows; });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(
            child: Column(children: [
              TextField(controller: q, onChanged: (_) => _load(), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Kitap ara', isDense: true, border: OutlineInputBorder())),
              const SizedBox(height: 8),
              Expanded(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: DataGridLite<Book>(items: books, selected: sel, onTap: _pick, columns: [GridCol('Barkod', (b) => b.barcode, flex: 2), GridCol('Kitap', (b) => b.title, flex: 4), GridCol('Yazar', (b) => b.author, flex: 3)]),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: DataGridLite<Loan>(items: readers, columns: [
                GridCol('Üye', (l) => l.memberName, flex: 3),
                GridCol('Sınıf', (l) => l.memberClass, width: 60),
                GridCol('Aldığı', (l) => dateFmt.format(l.loanedAt), width: 86),
                GridCol('Getirdiği', (l) => l.returnedAt == null ? 'emanette' : dateFmt.format(l.returnedAt!), width: 86),
              ]),
            ),
          ),
        ]),
      );
}
