import 'package:flutter/services.dart';
import '../data/names.dart';

/// Ad/soyad yazılırken her kelimenin ilk harfini büyütür.
class NameFormatter extends TextInputFormatter {
  static String format(String s) => capitalizeName(s);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: format(newValue.text)); // uzunluk değişmez, imleç yerinde kalır
}
