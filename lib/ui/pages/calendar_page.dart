import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../common.dart';
import '../loan_actions.dart';
import '../theme.dart';

const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
const _weekdays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// Aylık takvim: hangi gün hangi kitaplar getirilecek (teslim edilmemiş emanetler).
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, this.onChanged, this.today});
  final VoidCallback? onChanged;

  /// Test için; verilmezse bugün.
  final DateTime? today;
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late final DateTime today = DateUtils.dateOnly(widget.today ?? DateTime.now());
  late DateTime month = DateTime(today.year, today.month);

  /// Seçili gün; null ise bütün gecikenler gösterilir.
  late DateTime? day = today;
  List<Loan> open = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Repo.i.openLoans();
    if (mounted) setState(() => open = r);
  }

  bool _late(Loan l) => l.dueAt.isBefore(today);

  void _showMonth(DateTime m) => setState(() {
        month = DateTime(m.year, m.month);
        day = DateUtils.isSameMonth(month, today) ? today : month;
      });

  Future<void> _act(Future<bool> Function() action) async {
    if (!await action() || !mounted) return;
    await _load();
    widget.onChanged?.call();
  }

  Widget _cell(DateTime d, int count) {
    final selected = DateUtils.isSameDay(d, day);
    final isToday = DateUtils.isSameDay(d, today);
    final late = d.isBefore(today);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: selected ? Brand.greenTint : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: selected || isToday ? Brand.green : const Color(0xFFD5E8DB), width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('day-${ymd(d)}'),
          onTap: () => setState(() => day = d),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${d.day}', style: TextStyle(fontSize: 12, fontWeight: isToday ? FontWeight.w800 : FontWeight.w500, color: isToday ? Brand.green : null)),
              if (count > 0)
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: late ? Colors.red.shade700 : Brand.green, borderRadius: BorderRadius.circular(10)),
                        child: Text('$count kitap', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _grid(Map<String, int> counts) {
    final lead = month.weekday - 1; // Pazartesi = 0
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final weeks = (lead + days + 6) ~/ 7;
    return Column(children: [
      Row(children: [
        for (final w in _weekdays) Expanded(child: Center(child: Text(w, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)))),
      ]),
      const SizedBox(height: 4),
      for (var w = 0; w < weeks; w++)
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: () {
                  final n = w * 7 + i - lead + 1;
                  if (n < 1 || n > days) return const SizedBox();
                  final d = DateTime(month.year, month.month, n);
                  return _cell(d, counts[ymd(d)] ?? 0);
                }(),
              ),
          ]),
        ),
    ]);
  }

  Widget _tile(Loan l) => ListTile(
        key: ValueKey(l.id),
        dense: true,
        tileColor: _late(l) ? Colors.orange.withValues(alpha: .14) : null,
        title: Text(l.bookTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          l.memberName,
          l.memberClass,
          if (l.memberNo.isNotEmpty) 'No ${l.memberNo}',
          if (day == null) 'teslim ${dateFmt.format(l.dueAt)}',
          if (_late(l)) '${l.delayDays(today)} gün gecikti',
        ].where((s) => s.isNotEmpty).join('  •  ')),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Süre uzat', icon: const Icon(Icons.more_time), onPressed: () => _act(() => extendLoanAction(context, l))),
          IconButton(tooltip: 'Teslim al', color: Brand.green, icon: const Icon(Icons.assignment_return), onPressed: () => _act(() => returnLoanAction(context, l))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final l in open) {
      counts.update(ymd(l.dueAt), (n) => n + 1, ifAbsent: () => 1);
    }
    final late = open.where(_late).toList();
    final list = day == null ? late : open.where((l) => DateUtils.isSameDay(l.dueAt, day)).toList();
    final heading = day == null ? 'Gecikmiş kitaplar' : '${day!.day} ${_months[day!.month - 1]} ${day!.year}';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageTitle('Teslim Takvimi', actions: [
        FilterChip(
          label: Text('Gecikenler (${late.length})'),
          selected: day == null,
          labelStyle: late.isEmpty ? null : TextStyle(color: Colors.red.shade800, fontWeight: FontWeight.w700),
          onSelected: (on) => setState(() => day = on ? null : today),
        ),
      ]),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              flex: 3,
              child: Column(children: [
                Row(children: [
                  IconButton(tooltip: 'Önceki ay', icon: const Icon(Icons.chevron_left), onPressed: () => _showMonth(DateTime(month.year, month.month - 1))),
                  SizedBox(width: 170, child: Text('${_months[month.month - 1]} ${month.year}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium)),
                  IconButton(tooltip: 'Sonraki ay', icon: const Icon(Icons.chevron_right), onPressed: () => _showMonth(DateTime(month.year, month.month + 1))),
                  const Spacer(),
                  TextButton(onPressed: () => _showMonth(today), child: const Text('Bugün')),
                ]),
                Expanded(child: _grid(counts)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    padding: const EdgeInsets.all(10),
                    child: Text('$heading  —  ${list.length} kitap', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? const Center(child: Text('Getirilecek kitap yok', style: TextStyle(color: Colors.grey)))
                        : Material(type: MaterialType.transparency, child: ListView(children: [for (final l in list) _tile(l)])),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}
