import 'package:flutter/material.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/school.dart';
import '../common.dart';
import '../name_format.dart';
import '../phone_format.dart';

/// Üye ekleme/düzenleme formu (Üye Kaydet sayfasında ve düzenleme penceresinde kullanılır).
/// Öğrenci: ad, soyad, sınıf, şube, numara, cinsiyet, telefon, doğum tarihi.
/// Öğretmen: ad, soyad, cinsiyet, telefon. Kayıt tarihi her zaman otomatik (kayıt anı).
class MemberForm extends StatefulWidget {
  const MemberForm({super.key, this.member, required this.onSaved, this.onCancel, this.saveLabel = 'Kaydet', this.initialText = ''});
  final Member? member;
  final void Function(Member) onSaved;
  final VoidCallback? onCancel;
  final String saveLabel;

  /// Yeni kayıtta aramadan gelen yazı: rakamsa numaraya, değilse ad-soyada yazılır.
  final String initialText;
  @override
  State<MemberForm> createState() => _MemberFormState();
}

class _MemberFormState extends State<MemberForm> {
  final repo = Repo.i;
  final fn = TextEditingController(), ln = TextEditingController(), no = TextEditingController(), phone = TextEditingController();
  final fnFocus = FocusNode();
  String kind = 'ogrenci', gradeVal = '', sectionVal = '', gender = '';
  bool graduated = false;
  DateTime? birth;
  List<String> sections = [];

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    if (m != null) {
      fn.text = m.firstName;
      ln.text = m.lastName;
      no.text = m.studentNo;
      phone.text = PhoneFormatter.tidy(m.phone);
      kind = m.kind;
      gradeVal = m.grade;
      sectionVal = m.section;
      gender = m.gender;
      graduated = m.graduated;
      birth = m.birthDate == null ? null : DateTime.tryParse(m.birthDate!);
    }
    final text = widget.initialText.trim();
    if (m == null && text.isNotEmpty) {
      if (RegExp(r'^\d+$').hasMatch(text)) {
        no.text = text;
      } else {
        final words = NameFormatter.format(text).split(RegExp(r'\s+'));
        if (words.length > 1) ln.text = words.removeLast();
        fn.text = words.join(' ');
      }
    }
    repo.sections().then((s) => mounted ? setState(() => sections = s) : null);
  }

  bool get teacher => kind == School.kindTeacher;

  void reset() {
    fn.clear();
    ln.clear();
    no.clear();
    phone.clear();
    setState(() { gradeVal = ''; sectionVal = ''; gender = ''; graduated = false; birth = null; });
    fnFocus.requestFocus();
  }

  Future<void> _save() async {
    if (fn.text.trim().isEmpty) return toast(context, 'Ad boş olamaz.', error: true);
    final m = widget.member ?? Member(firstName: '');
    final before = m.id == null ? null : (Repo.nameKey(m.fullName), m.studentNo, m.kind);
    m
      ..kind = kind
      ..firstName = fn.text.trim()
      ..lastName = ln.text.trim()
      ..gender = gender
      ..phone = phone.text.trim()
      ..grade = teacher ? '' : gradeVal
      ..section = teacher ? '' : sectionVal
      ..studentNo = teacher ? '' : no.text.trim()
      ..birthDate = teacher || birth == null ? null : ymd(birth!)
      ..graduated = teacher ? false : graduated;

    // Aynı kişiyi iki kez kaydetmeyi önle. Düzenlemede yalnız ad/numara/tür değişince bakılır.
    if (before != (Repo.nameKey(m.fullName), m.studentNo, m.kind)) {
      final same = await repo.sameName(m);
      if (same.isNotEmpty) {
        if (!mounted) return;
        final list = same.map((x) => '${x.fullName} (${x.classLabel}${x.studentNo.isEmpty ? '' : ' No ${x.studentNo}'}${x.graduated ? ', mezun' : ''})').join('\n');
        if (same.any((x) => Repo.samePerson(m, x))) {
          await showDialog<void>(
            context: context,
            builder: (d) => AlertDialog(
              title: const Text('Bu üye zaten kayıtlı'),
              content: Text(list),
              actions: [FilledButton(autofocus: true, onPressed: () => Navigator.pop(d), child: const Text('Tamam'))],
            ),
          );
          return;
        }
        if (!await confirm(context, 'Bu üye zaten kayıtlı', '$list\n\nAynı kişiyse tekrar kaydetmeyin. Farklı biriyse devam edin.', yes: 'Yine de kaydet')) return;
      }
    }
    if (!teacher && m.studentNo.isNotEmpty) {
      final byNo = (await repo.members(q: m.studentNo, by: 'no')).where((x) => x.id != m.id && x.studentNo == m.studentNo && !x.isTeacher).toList();
      if (byNo.isNotEmpty) {
        if (!mounted) return;
        if (!await confirm(context, 'Bu numara başkasında kayıtlı', '${m.studentNo} numarası ${byNo.first.fullName} adlı öğrencide kayıtlı. Yine de kaydedilsin mi?', yes: 'Yine de kaydet')) return;
      }
    }
    if (!mounted) return;
    await guard(context, () async {
      await repo.saveMember(m);
      widget.onSaved(m);
    });
  }

  Widget _drop(String label, String value, List<String> items, void Function(String) set, {String Function(String)? text}) => SizedBox(
        width: 154,
        child: DropdownButtonFormField<String>(
          key: ValueKey('$label$value${widget.member?.id}'),
          initialValue: value,
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
          items: [
            const DropdownMenuItem(value: '', child: Text('— seçiniz —')),
            for (final i in {...items, if (value.isNotEmpty) value}) DropdownMenuItem(value: i, child: Text(text?.call(i) ?? i)),
          ],
          onChanged: (v) => set(v ?? ''),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final editing = widget.member != null;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: const [ButtonSegment(value: 'ogrenci', icon: Icon(Icons.school), label: Text('Öğrenci')), ButtonSegment(value: 'ogretmen', icon: Icon(Icons.badge), label: Text('Öğretmen'))],
        selected: {kind},
        onSelectionChanged: (s) => setState(() => kind = s.first),
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 12, children: [
        Labeled('Ad', fn, width: 318, focus: fnFocus, autofocus: !editing, formatters: [NameFormatter()]),
        Labeled('Soyad', ln, width: 318, formatters: [NameFormatter()]),
        if (!teacher) ...[
          _drop('Sınıf', gradeVal, School.grades, (v) => gradeVal = v, text: (g) => '$g. sınıf'),
          _drop('Şube', sectionVal, sections, (v) => sectionVal = v),
          Labeled('Okul numarası', no, width: 318),
        ],
        _drop('Cinsiyet', gender, const ['Erkek', 'Kız'], (v) => gender = v),
        Labeled('Cep telefonu', phone, width: 154, number: true, formatters: [PhoneFormatter()]),
        if (!teacher)
          SizedBox(
            width: 318,
            child: OutlinedButton.icon(
              onPressed: () async { final d = await pickDate(context, birth ?? DateTime(2009)); if (d != null) setState(() => birth = d); },
              icon: const Icon(Icons.cake_outlined, size: 18),
              label: Text(birth == null ? 'Doğum tarihi seç' : 'Doğum tarihi: ${dateFmt.format(birth!)}'),
            ),
          ),
        if (!teacher && editing)
          SizedBox(
            width: 318,
            child: CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: graduated, onChanged: (v) => setState(() => graduated = v ?? false), title: const Text('Mezun oldu')),
          ),
      ]),
      const SizedBox(height: 10),
      Text(editing ? 'Kayıt tarihi: ${dateFmt.format(DateTime.tryParse(widget.member!.registeredAt ?? '') ?? DateTime.now())} (değiştirilemez)' : 'Kayıt tarihi otomatik: bugün (${dateFmt.format(DateTime.now())})', style: const TextStyle(fontSize: 12, color: Colors.black54)),
      const SizedBox(height: 14),
      Row(children: [
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: Text(widget.saveLabel)),
        const SizedBox(width: 8),
        if (widget.onCancel != null) OutlinedButton(onPressed: widget.onCancel, child: const Text('Vazgeç')),
        if (widget.onCancel == null) OutlinedButton.icon(onPressed: reset, icon: const Icon(Icons.cleaning_services_outlined, size: 18), label: const Text('Temizle')),
      ]),
    ]);
  }
}
