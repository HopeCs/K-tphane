/// Her kelimenin (boşluk veya tire sonrası) ilk harfi büyük; Türkçe i -> İ, ı -> I.
String capitalizeName(String s) => s.replaceAllMapped(RegExp(r'(^|[\s-])([^\s-])'), (m) {
      final c = m[2]!;
      return '${m[1]}${c == 'i' ? 'İ' : c == 'ı' ? 'I' : c.toUpperCase()}';
    });
