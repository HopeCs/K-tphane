import 'package:flutter/services.dart';

/// Telefonu yazarken "532 123 45 67" (3 3 2 2) biçimine sokar. Baştaki 0 / +90 atılır.
class PhoneFormatter extends TextInputFormatter {
  static String _digits(String s) {
    var d = s.replaceAll(RegExp(r'\D'), '');
    if (d.length > 10 && d.startsWith('90')) d = d.substring(2);
    return d.replaceFirst(RegExp(r'^0+'), '');
  }

  static String format(String s) {
    var d = _digits(s);
    if (d.length > 10) d = d.substring(0, 10);
    final out = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 3 || i == 6 || i == 8) out.write(' ');
      out.write(d[i]);
    }
    return out.toString();
  }

  /// Kayıtlı değer: tam 10 haneli numaraysa biçimlenir, değilse aynen kalır.
  static String tidy(String s) => _digits(s).length == 10 ? format(s) : s;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = format(newValue.text);
    // İmleç, solundaki rakam sayısı korunarak yerleştirilir.
    final end = newValue.selection.end.clamp(0, newValue.text.length);
    var before = _digits(newValue.text.substring(0, end)).length;
    var pos = 0;
    while (pos < text.length && before > 0) {
      if (text[pos] != ' ') before--;
      pos++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: pos));
  }
}
