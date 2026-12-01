import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/ui/phone_format.dart';

void main() {
  String type(String s) {
    var v = TextEditingValue.empty;
    for (final ch in s.split('')) {
      v = PhoneFormatter().formatEditUpdate(v, TextEditingValue(text: v.text + ch, selection: TextSelection.collapsed(offset: v.text.length + 1)));
    }
    return v.text;
  }

  test('telefon 3 3 2 2 yazılır', () {
    expect(type('5321234567'), '532 123 45 67');
    expect(type('05321234567'), '532 123 45 67');
    expect(type('53212'), '532 12');
    expect(type('532123456789'), '532 123 45 67');
    expect(type('53a2'), '532');
    expect(PhoneFormatter.format('+90 532 123 45 67'), '532 123 45 67');
    expect(PhoneFormatter.tidy('05321234567'), '532 123 45 67');
    expect(PhoneFormatter.tidy('2241234 / 5321234567'), '2241234 / 5321234567'); // tanınmayan aynen kalır
  });

  test('ortadan silince imleç yerinde kalır', () {
    // "532 123" içinde 1 silinir (imleç boşluktan sonra)
    final out = PhoneFormatter().formatEditUpdate(
      const TextEditingValue(text: '532 123', selection: TextSelection.collapsed(offset: 5)),
      const TextEditingValue(text: '532 23', selection: TextSelection.collapsed(offset: 4)),
    );
    expect((out.text, out.selection.baseOffset), ('532 23', 3));
  });
}
