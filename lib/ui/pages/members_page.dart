import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../common.dart';
import '../theme.dart';
import 'member_form.dart';

/// Üyeler: sadece liste. Bir üyeye tıklayınca bilgileri ve kitap geçmişi sağda açılır.
class MembersPage extends StatefulWidget {
  const MembersPage({super.key});
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  final repo = Repo.i;
  final q = TextEditingController();
  List<Member> items = [];
  List<String> grades = [];
  Map<int, (int, int)> counts = {};
  List<Loan> history = [];
  Member? sel;
  String status = 'aktif', kindFilter = '', gradeFilter = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await repo.members(q: q.text, grade: gradeFilter, status: status == 'hepsi' ? null : status, kind: kindFilter);
    final g = await repo.grades();
    final c = await repo.openLoanCounts();
    if (mounted) setState(() { items = r; grades = g; counts = c; });
  }

  Future<void> _select(Member m) async {
    final h = await repo.loansOfMember(m.id!);
    if (mounted) setState(() { sel = m; history = h; });
  }

  /// Aranan kişi listede yoksa: arama yazısıyla dolu yeni üye formu.
  Future<void> _register() async {
    final saved = await showDialog<Member>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Yeni üye'),
        content: SizedBox(
          width: 660,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6),
            child: MemberForm(initialText: q.text, onCancel: () => Navigator.pop(d), onSaved: (m) => Navigator.pop(d, m)),
          ),
        ),
      ),
    );
    if (saved == null || !mounted) return;
    toast(context, '${saved.fullName} kaydedildi.');
    q.text = saved.fullName;
    status = 'hepsi';
    kindFilter = gradeFilter = '';
    await _load();
    final fresh = await repo.memberById(saved.id!);
    if (fresh != null && mounted) await _select(fresh);
  }

  Widget _notFound() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('"${q.text.trim()}" bulunamadı. Kaydetmek ister misiniz?', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _register, icon: const Icon(Icons.person_add), label: const Text('Üyeyi kaydet')),
          ]),
        ),
      );

  Future<void> _edit() async {
    final m = sel;
    if (m == null) return;
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${m.fullName} — düzenle'),
        content: SizedBox(
          width: 660,
          child: MemberForm(member: m, saveLabel: 'Değişiklikleri kaydet', onCancel: () => Navigator.pop(d), onSaved: (_) => Navigator.pop(d)),
        ),
      ),
    );
    final fresh = await repo.memberById(m.id!);
    await _load();
    if (fresh != null && mounted) await _select(fresh);
  }

  Future<void> _delete() async {
    final m = sel;
    if (m == null) return;
    if (!await confirm(context, 'Üyeyi sil', '${m.fullName} silinsin mi? Geçmiş emanet kayıtları korunur.')) return;
    if (!mounted) return;
    await guard(context, () async {
      await repo.deleteMember(m.id!);
      if (mounted) setState(() { sel = null; history = []; });
      await _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const PageTitle('Üyeler'),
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
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara: ad, soyad, numara veya sınıf (9A)', isDense: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [ButtonSegment(value: 'aktif', label: Text('Aktif')), ButtonSegment(value: 'mezun', label: Text('Mezun')), ButtonSegment(value: 'hepsi', label: Text('Hepsi'))],
                      selected: {status},
                      onSelectionChanged: (s) { status = s.first; _load(); },
                    ),
                    DropdownButton<String>(
                      value: kindFilter,
                      items: const [DropdownMenuItem(value: '', child: Text('Herkes')), DropdownMenuItem(value: 'ogrenci', child: Text('Öğrenci')), DropdownMenuItem(value: 'ogretmen', child: Text('Öğretmen'))],
                      onChanged: (v) { kindFilter = v ?? ''; _load(); },
                    ),
                    DropdownButton<String>(
                      value: gradeFilter,
                      items: [const DropdownMenuItem(value: '', child: Text('Tüm sınıflar')), for (final g in grades) DropdownMenuItem(value: g, child: Text('$g. sınıf'))],
                      onChanged: (v) { gradeFilter = v ?? ''; _load(); },
                    ),
                  ]),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: items.isEmpty && q.text.trim().isNotEmpty ? _notFound() : DataGridLite<Member>(
                      items: items,
                      selected: sel,
                      onTap: _select,
                      rowColor: (m) => (counts[m.id]?.$2 ?? 0) > 0 ? Colors.orange.withValues(alpha: .16) : null,
                      columns: [
                        GridCol('Ad Soyad', (m) => m.fullName, flex: 5),
                        GridCol('Sınıf', (m) => m.classLabel, flex: 2),
                        GridCol('No', (m) => m.studentNo, flex: 2),
                        GridCol('Elindeki kitap', (m) {
                          final c = counts[m.id];
                          return c == null ? '' : (c.$2 > 0 ? '${c.$1} (gecikmiş)' : '${c.$1}');
                        }, flex: 3),
                      ],
                    ),
                  ),
                ),
                Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('${items.length} kişi  •  turuncu = gecikmiş kitabı var'))),
              ]),
            ),
          ),
          SizedBox(
            width: 480,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 12),
              child: sel == null
                  ? const Card(child: Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Bilgilerini görmek için soldaki listeden bir üyeye tıklayın.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)))))
                  : _Detail(member: sel!, history: history, onEdit: _edit, onDelete: _delete),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.member, required this.history, required this.onEdit, required this.onDelete});
  final Member member;
  final List<Loan> history;
  final VoidCallback onEdit, onDelete;

  Widget _info(String k, String v) => v.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(k, style: const TextStyle(color: Colors.black54))),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );

  Widget _chip(String t, Color bg, {Color? fg}) => Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg ?? Brand.greenDeep)),
      );

  @override
  Widget build(BuildContext context) {
    final m = member;
    final holding = history.where((l) => l.isOpen).toList();
    final penalty = history.fold<int>(0, (a, l) => a + l.delayDays());
    final overdue = holding.any((l) => l.delayDays() > 0);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: Brand.greenTint,
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.fullName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Row(children: [
              _chip(m.isTeacher ? 'ÖĞRETMEN' : 'ÖĞRENCİ', Brand.green, fg: Colors.white),
              if (!m.isTeacher && m.classLabel.isNotEmpty) _chip(m.classLabel, Colors.white),
              if (m.graduated) _chip('MEZUN', Colors.white),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Column(children: [
            _info('Okul numarası', m.studentNo),
            _info('Cinsiyet', m.gender),
            _info('Telefon', m.phone),
            if (!m.isTeacher) _info('Doğum tarihi', m.birthDate == null ? '' : dateFmt.format(DateTime.parse(m.birthDate!))),
            _info('Kayıt tarihi', m.registeredAt == null ? '' : dateFmt.format(DateTime.parse(m.registeredAt!))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Row(children: [
            _chip('${history.length} kitap okudu', Brand.greenTint),
            _chip('elinde ${holding.length}', overdue ? const Color(0xFFFFCCBC) : Brand.greenTint, fg: overdue ? Colors.red.shade900 : null),
            _chip('ceza puanı $penalty', penalty == 0 ? Brand.greenTint : const Color(0xFFFFE0B2)),
          ]),
        ),
        const Divider(height: 1),
        const Padding(padding: EdgeInsets.fromLTRB(14, 8, 14, 2), child: Text('Kitap geçmişi', style: TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
          child: history.isEmpty
              ? const Center(child: Text('Henüz kitap almamış', style: TextStyle(color: Colors.grey)))
              : ListView.separated(
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final l = history[i];
                    final open = l.isOpen;
                    final late = l.delayDays();
                    final missed = open && late > 0; // teslim günü geçti, hâlâ gelmedi
                    return ListTile(
                      dense: true,
                      // Süresi geçmiş kitap: üstü çizili + kırmızı
                      title: Text(
                        l.bookTitle,
                        style: TextStyle(fontWeight: FontWeight.w600, color: missed ? Colors.red.shade800 : null, decoration: missed ? TextDecoration.lineThrough : null, decorationThickness: 2),
                      ),
                      subtitle: Text(open
                          ? 'Verildi ${dateFmt.format(l.loanedAt)} • teslim günü ${dateFmt.format(l.dueAt)}${late > 0 ? ' • $late gün gecikmiş' : ''}'
                          : 'Verildi ${dateFmt.format(l.loanedAt)} • getirdi ${dateFmt.format(l.returnedAt!)}${late > 0 ? ' • $late gün geç' : ''}'),
                      trailing: missed
                          ? _chip('TESLİM EDİLMEDİ', const Color(0xFFFFCCBC), fg: Colors.red.shade900)
                          : open
                              ? _chip('ELİNDE', Brand.greenTint)
                              : const Icon(Icons.check_circle, color: Brand.green, size: 20),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            FilledButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit), label: const Text('Düzenle')),
            const SizedBox(width: 8),
            OutlinedButton.icon(onPressed: onDelete, icon: const Icon(Icons.delete_outline), label: const Text('Sil')),
          ]),
        ),
      ]),
    );
  }
}
