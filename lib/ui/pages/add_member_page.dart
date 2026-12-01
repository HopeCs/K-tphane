import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../services/excel_service.dart';
import '../common.dart';
import 'member_form.dart';

/// Üye Kaydet: sadece yeni üye formu (+ Excel'den toplu kayıt). Liste "Üyeler" sayfasındadır.
class AddMemberPage extends StatefulWidget {
  const AddMemberPage({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<AddMemberPage> createState() => _AddMemberPageState();
}

class _AddMemberPageState extends State<AddMemberPage> {
  final repo = Repo.i;
  Key formKey = UniqueKey();
  List<Member> recent = [];
  double? progress;

  @override
  void initState() {
    super.initState();
    _recent();
  }

  Future<void> _recent() async {
    final r = await repo.recentMembers();
    if (mounted) setState(() => recent = r);
  }

  Future<void> _excel() async {
    final path = await pickPath(ext: ['xlsx']);
    if (path == null || !mounted) return;
    await guard(context, () async {
      setState(() => progress = 0);
      final r = await ExcelService(repo).importMembers(path, progress: (p) => setState(() => progress = p));
      await _recent();
      widget.onChanged?.call();
      if (mounted) toast(context, 'Excel: $r');
    });
    if (mounted) setState(() => progress = null);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageTitle('Üye Kaydet', actions: [
          OutlinedButton.icon(onPressed: _excel, icon: const Icon(Icons.table_view), label: const Text('Excel\'den toplu kayıt (.xlsx)')),
        ]),
        if (progress != null) LinearProgressIndicator(value: progress),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 700,
                child: Card(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Yeni üye', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      MemberForm(
                        key: formKey,
                        onSaved: (m) {
                          toast(context, '${m.fullName} kaydedildi.');
                          widget.onChanged?.call();
                          setState(() => formKey = UniqueKey());
                          _recent();
                        },
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Card(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(padding: EdgeInsets.fromLTRB(14, 12, 14, 6), child: Text('Son eklenenler', style: TextStyle(fontWeight: FontWeight.w700))),
                    Expanded(
                      child: ListView(children: [
                        for (final m in recent)
                          ListTile(dense: true, leading: Icon(m.isTeacher ? Icons.badge : Icons.school, size: 20), title: Text(m.fullName), subtitle: Text('${m.classLabel}${m.studentNo.isEmpty ? '' : ' • No ${m.studentNo}'}')),
                        if (recent.isEmpty) const ListTile(dense: true, title: Text('Henüz üye yok')),
                      ]),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ]);
}
