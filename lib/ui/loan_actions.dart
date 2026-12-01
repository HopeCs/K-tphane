import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'common.dart';

/// Teslim alma (Kitap Al ve Takvim ortak kullanır). Teslim alındıysa true.
/// [quick]: barkodla geldiyse gecikme yoksa sormadan teslim alır (hız için).
Future<bool> returnLoanAction(BuildContext context, Loan l, {bool quick = false}) async {
  final late = l.delayDays();
  final ok = quick && late == 0
      ? true
      : await confirm(context, 'Kitabı teslim al',
          '${l.memberName}\n"${l.bookTitle}"\nVeriliş: ${dateFmt.format(l.loanedAt)}   Teslim tarihi: ${dateFmt.format(l.dueAt)}${late > 0 ? '\n\nGECİKME: $late gün (ceza puanı: $late)' : ''}',
          yes: 'Teslim al');
  if (!ok || !context.mounted) return false;
  final done = await guard(context, () async {
    await Repo.i.returnLoan(l.id, session.user ?? '');
    return true;
  });
  if (done != true || !context.mounted) return false;
  ScanFeedback.ok();
  toast(context, '"${l.bookTitle}" teslim alındı (${l.memberName}).');
  return true;
}

/// Süre uzatma penceresi. Uzatıldıysa true.
Future<bool> extendLoanAction(BuildContext context, Loan l) async {
  final def = int.tryParse(await Repo.i.setting('default_days', '7')) ?? 7;
  if (!context.mounted) return false;
  final days = await showDialog<int>(context: context, builder: (_) => _ExtendDialog(l, def));
  if (days == null || !context.mounted) return false;
  final done = await guard(context, () async {
    await Repo.i.extendLoan(l.id, days);
    return true;
  });
  if (done != true || !context.mounted) return false;
  toast(context, '"${l.bookTitle}" yeni teslim tarihi: ${dateFmt.format(l.extendedDue(days))}');
  return true;
}

class _ExtendDialog extends StatefulWidget {
  const _ExtendDialog(this.loan, this.initial);
  final Loan loan;
  final int initial;
  @override
  State<_ExtendDialog> createState() => _ExtendDialogState();
}

class _ExtendDialogState extends State<_ExtendDialog> {
  late final ctl = TextEditingController(text: '${widget.initial}')
    ..selection = TextSelection(baseOffset: 0, extentOffset: '${widget.initial}'.length);

  int get days => int.tryParse(ctl.text) ?? 0;

  void _ok() {
    if (days > 0) Navigator.pop(context, days);
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.loan;
    return AlertDialog(
      title: const Text('Süre uzat'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l.memberName}\n"${l.bookTitle}"\nŞimdiki teslim tarihi: ${dateFmt.format(l.dueAt)}'),
          const SizedBox(height: 14),
          TextField(
            key: const Key('extendDays'),
            controller: ctl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            decoration: const InputDecoration(labelText: 'Kaç gün uzatılsın?', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _ok(),
          ),
          const SizedBox(height: 10),
          Text(days > 0 ? 'Yeni teslim tarihi: ${dateFmt.format(l.extendedDue(days))}' : 'Gün sayısı girin', style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: days > 0 ? _ok : null, child: const Text('Uzat')),
      ],
    );
  }
}
