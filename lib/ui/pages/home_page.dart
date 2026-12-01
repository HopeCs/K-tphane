import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../common.dart';

/// Ana sayfa: sayaçlar + (bugün alanlar / bugün getirenler / kitap listesi / üye listesi).
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.refresh});
  final ValueNotifier<int> refresh;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final repo = Repo.i;
  Map<String, int> st = {};
  List<Loan> taken = [], returned = [], overdue = [];
  List<Book> books = [];
  List<Member> members = [];
  final bq = TextEditingController(), mq = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final s = await repo.stats();
    final t = await repo.loansOnDate(DateTime.now(), returned: false);
    final r = await repo.loansOnDate(DateTime.now(), returned: true);
    final o = await repo.overdueLoans();
    final b = await repo.books(q: bq.text, limit: 500);
    final m = await repo.members(q: mq.text, status: 'aktif');
    if (mounted) setState(() { st = s; taken = t; returned = r; overdue = o; books = b; members = m; });
  }

  Widget _stat(IconData i, String label, int? v, {Color? color}) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 30, color: color ?? Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${v ?? 0}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ]),
        ),
      );

  List<GridCol<Loan>> get _loanCols => [
        GridCol('Üye', (l) => l.memberName, flex: 3),
        GridCol('Sınıf', (l) => l.memberClass, width: 60),
        GridCol('Kitap', (l) => l.bookTitle, flex: 4),
        GridCol('Teslim', (l) => dateFmt.format(l.dueAt), width: 86),
      ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            _stat(Icons.library_books, 'Toplam kitap', st['toplamKitap']),
            _stat(Icons.inventory_2, 'Rafta (güncel)', st['guncelKitap']),
            _stat(Icons.people, 'Üye', st['uye']),
            _stat(Icons.north_east, 'Bugün verilen', st['bugunVerilen']),
            _stat(Icons.south_west, 'Bugün getirilen', st['bugunGetirilen']),
            _stat(Icons.menu_book, 'Emanette', st['emanette']),
            _stat(Icons.alarm, 'Gecikmiş', st['gecikmis'], color: (st['gecikmis'] ?? 0) > 0 ? Colors.red : null),
          ]),
        ),
        const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
          Tab(text: 'Kitap alanların listesi (bugün)'),
          Tab(text: 'Kitap getirenler (bugün)'),
          Tab(text: 'Teslim günü geçenler'),
          Tab(text: 'Kitap listesi'),
          Tab(text: 'Üye listesi'),
        ]),
        Expanded(
          child: TabBarView(children: [
            _card(DataGridLite<Loan>(items: taken, columns: _loanCols)),
            _card(DataGridLite<Loan>(items: returned, columns: _loanCols)),
            _card(DataGridLite<Loan>(items: overdue, columns: [..._loanCols, GridCol('Gecikme', (l) => '${l.delayDays()} gün', width: 72)], rowColor: (_) => Colors.orange.withValues(alpha: .15))),
            _card(
              DataGridLite<Book>(items: books, columns: [GridCol('Barkod', (b) => b.barcode, flex: 3), GridCol('Kitap', (b) => b.title, flex: 5), GridCol('Yazar', (b) => b.author, flex: 3), GridCol('Tür', (b) => b.category, flex: 2), GridCol('Rafta', (b) => '${b.available ?? b.quantity}/${b.quantity}', width: 60)]),
              search: bq,
            ),
            _card(
              DataGridLite<Member>(items: members, columns: [GridCol('Ad', (m) => m.firstName, flex: 3), GridCol('Soyad', (m) => m.lastName, flex: 3), GridCol('Sınıf', (m) => m.classLabel, flex: 1), GridCol('No', (m) => m.studentNo, flex: 1)]),
              search: mq,
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _card(Widget grid, {TextEditingController? search}) => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          if (search != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(controller: search, onChanged: (_) => _load(), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara', isDense: true, border: OutlineInputBorder())),
            ),
          Expanded(child: Card(clipBehavior: Clip.antiAlias, child: grid)),
        ]),
      );
}
