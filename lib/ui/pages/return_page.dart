import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../common.dart';
import '../loan_actions.dart';

/// Emanet verilen kitabı geri alma.
class ReturnPage extends StatefulWidget {
  const ReturnPage({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<ReturnPage> createState() => _ReturnPageState();
}

class _ReturnPageState extends State<ReturnPage> {
  final repo = Repo.i;
  final bc = TextEditingController(), mem = TextEditingController();
  final bFocus = FocusNode();
  List<Loan> items = [];
  Loan? sel;

  @override
  void initState() {
    super.initState();
    _all();
    WidgetsBinding.instance.addPostFrameCallback((_) => bFocus.requestFocus());
  }

  Future<void> _all() async {
    bc.clear();
    mem.clear();
    final r = await repo.openLoans();
    if (mounted) setState(() { items = r; sel = null; });
  }

  Future<void> _find({bool scan = false}) async {
    final r = await repo.openLoans(barcode: bc.text, member: mem.text);
    if (!mounted) return;
    setState(() { items = r; sel = r.length == 1 ? r.first : null; });
    if (r.isEmpty) {
      if (scan) ScanFeedback.error();
      toast(context, 'Bu bilgilere uygun emanet kayıt yok (kitap zaten rafta olabilir).', error: true);
    }
    if (scan && r.length == 1) await _return(r.first, quick: true);
  }

  Future<void> _return(Loan l, {bool quick = false}) async {
    if (!await returnLoanAction(context, l, quick: quick) || !mounted) return;
    await _all();
    widget.onChanged?.call();
    bFocus.requestFocus();
  }

  Future<void> _extend(Loan l) async {
    if (!await extendLoanAction(context, l) || !mounted) return;
    await _find();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const PageTitle('Emanet Verilen Kitabı Geri Alma'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Labeled('BARKOD OKUT: kitap barkodu', bc, width: 300, focus: bFocus, onSubmitted: (_) => _find(scan: true)),
          Labeled('Öğrenci numarası', mem, width: 220, onSubmitted: (_) => _find()),
          FilledButton.icon(onPressed: () => _find(), icon: const Icon(Icons.search), label: const Text('Getir')),
          OutlinedButton.icon(onPressed: _all, icon: const Icon(Icons.list), label: const Text('Tümünü göster')),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: DataGridLite<Loan>(
              items: items,
              selected: sel,
              onTap: (l) => setState(() => sel = l),
              onDoubleTap: _return,
              rowColor: (l) => l.delayDays() > 0 ? Colors.orange.withValues(alpha: .18) : null,
              columns: [
                GridCol('Üye', (l) => l.memberName, flex: 3),
                GridCol('Sınıf', (l) => l.memberClass, width: 64),
                GridCol('No', (l) => l.memberNo, width: 56),
                GridCol('Kitap', (l) => l.bookTitle, flex: 4),
                GridCol('Yazar', (l) => l.bookAuthor, flex: 3),
                GridCol('Verildi', (l) => dateFmt.format(l.loanedAt), width: 86),
                GridCol('Teslim', (l) => dateFmt.format(l.dueAt), width: 86),
                GridCol('Gecikme', (l) => l.delayDays() > 0 ? '${l.delayDays()} gün' : '-', width: 72),
              ],
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Row(children: [
          Expanded(child: Text('${items.length} emanet  •  turuncu = gecikmiş  •  çift tıklayarak da teslim alabilirsiniz', maxLines: 2, overflow: TextOverflow.ellipsis)),
          OutlinedButton.icon(onPressed: sel == null ? null : () => _extend(sel!), icon: const Icon(Icons.more_time), label: const Text('Süre uzat')),
          const SizedBox(width: 8),
          FilledButton.icon(onPressed: sel == null ? null : () => _return(sel!), icon: const Icon(Icons.assignment_return), label: const Text('Teslim al')),
        ]),
      ),
    ]);
  }
}
