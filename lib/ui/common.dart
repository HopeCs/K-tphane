import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../data/repo.dart';

final dateFmt = DateFormat('dd.MM.yyyy');

/// Oturum: yönetici giriş yaptı mı.
class Session extends ChangeNotifier {
  String? user;
  bool get loggedIn => user != null;
  void login(String u) {
    user = u;
    notifyListeners();
  }

  void logout() {
    user = null;
    notifyListeners();
  }
}

final session = Session();

void toast(BuildContext c, String msg, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red.shade700 : null,
      behavior: SnackBarBehavior.floating,
      width: 520,
    ));
}

/// Gözden kaçmayan büyük bildirim: yeşil = tamam, kırmızı = hata.
void bigToast(BuildContext c, String title, String detail, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
      behavior: SnackBarBehavior.floating,
      width: 640,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      content: Row(children: [
        Icon(error ? Icons.error : Icons.check_circle, color: Colors.white, size: 48),
        const SizedBox(width: 18),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            Text(detail, style: const TextStyle(color: Colors.white, fontSize: 17)),
          ]),
        ),
      ]),
    ));
}

Future<bool> confirm(BuildContext c, String title, String body,
    {String yes = 'Evet', String no = 'Vazgeç'}) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(body)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
        FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return r ?? false;
}

/// Hata gösterir ve [fn]'i güvenle çalıştırır.
Future<T?> guard<T>(BuildContext c, Future<T> Function() fn) async {
  try {
    return await fn();
  } on LendException catch (e) {
    if (c.mounted) toast(c, e.message, error: true);
  } catch (e) {
    if (c.mounted) toast(c, 'Hata: $e', error: true);
  }
  return null;
}

class GridCol<T> {
  GridCol(this.title, this.value, {this.flex = 1, this.width});
  final String title;
  final String Function(T) value;
  final int flex;
  final double? width;
}

/// Hafif, sanal listeli tablo (binlerce satırda hızlı).
class DataGridLite<T> extends StatelessWidget {
  const DataGridLite({
    super.key,
    required this.columns,
    required this.items,
    this.selected,
    this.onTap,
    this.onDoubleTap,
    this.rowColor,
  });
  final List<GridCol<T>> columns;
  final List<T> items;
  final T? selected;
  final void Function(T)? onTap;
  final void Function(T)? onDoubleTap;
  final Color? Function(T)? rowColor;

  Widget _cell(GridCol<T> c, Widget w) =>
      c.width != null ? SizedBox(width: c.width, child: w) : Expanded(flex: c.flex, child: w);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Container(
        color: cs.surfaceContainerHighest,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(children: [
          for (final c in columns)
            _cell(c, Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5))),
        ]),
      ),
      Expanded(
        child: items.isEmpty
            ? const Center(child: Text('Kayıt yok', style: TextStyle(color: Colors.grey)))
            : ListView.builder(
                itemCount: items.length,
                itemExtent: 34,
                itemBuilder: (_, i) {
                  final it = items[i];
                  final sel = identical(it, selected) || (selected != null && it == selected);
                  return InkWell(
                    onTap: onTap == null ? null : () => onTap!(it),
                    onDoubleTap: onDoubleTap == null ? null : () => onDoubleTap!(it),
                    child: Container(
                      color: sel ? cs.primaryContainer : (rowColor?.call(it) ?? (i.isEven ? null : cs.surfaceContainerLow)),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(children: [
                        for (final c in columns)
                          _cell(c, Text(c.value(it), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                      ]),
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}

class Labeled extends StatelessWidget {
  const Labeled(this.label, this.controller, {super.key, this.width = 200, this.maxLines = 1, this.number = false, this.onSubmitted, this.focus, this.autofocus = false, this.suffix, this.formatters});
  final String label;
  final TextEditingController controller;
  final double width;
  final int maxLines;
  final bool number;
  final void Function(String)? onSubmitted;
  final FocusNode? focus;
  final bool autofocus;
  final Widget? suffix;
  final List<TextInputFormatter>? formatters;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          focusNode: focus,
          autofocus: autofocus,
          keyboardType: number ? TextInputType.number : null,
          onSubmitted: onSubmitted,
          inputFormatters: formatters,
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder(), suffixIcon: suffix),
        ),
      );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.actions = const []});
  final String text;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Row(children: [
          Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const Spacer(),
          ...actions,
        ]),
      );
}

Future<DateTime?> pickDate(BuildContext c, DateTime? initial) => showDatePicker(
      context: c,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      locale: const Locale('tr', 'TR'),
    );

/// Dosya seç (uzantı listesi boşsa resim seçer). İptalde null.
Future<String?> pickPath({List<String>? ext}) async {
  final f = await FilePicker.pickFile(
    type: ext == null ? FileType.image : FileType.custom,
    allowedExtensions: ext,
  );
  return f?.path;
}

/// "Kaydet" penceresi ile dosya yazar. İptalde false.
Future<bool> saveBytes(String name, Uint8List bytes) async {
  final r = await FilePicker.saveFile(fileName: name, bytes: bytes);
  return r != null;
}

/// Barkod okutma geri bildirimi (ses). Desteklenmeyen platformda sessizce geçer.
class ScanFeedback {
  static void ok() => SystemSound.play(SystemSoundType.click);
  static void error() => SystemSound.play(SystemSoundType.alert);
}
