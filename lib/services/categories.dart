/// Kitap türünü tek yazıma indirir: büyük/küçük harf, bilinen yazım hataları, eş adlar.
class Categories {
  static const unknown = 'Belirtilmedi';

  static const _junk = {'', '-', '...', '128', 'adam', 'yok', 'zafer toprak', 'belirtilmedi'};

  /// küçük harfli yazım -> doğru ad
  static const _alias = {
    'romam': 'Roman', 'rooman': 'Roman', 'oman': 'Roman', 'romann': 'Roman',
    'din': 'Din', 'dini': 'Din', 'dini kitaplar': 'Din', 'din kitabı': 'Din', 'dini bilgi': 'Din',
    'hiklaye': 'Hikaye',
    'biyogrofi': 'Biyografi',
    'kilasik': 'Klasik',
    'çoçuk romanı': 'Çocuk Romanı',
    'polisiye-roman': 'Polisiye Roman',
    'dünya klasiği': 'Dünya Klasikleri',
    'edbiyat eseri': 'Edebiyat Eseri',
    'türk edbiyatı eseri': 'Türk Edebiyatı Eseri',
    'siir': 'Şiir', 'siir2': 'Şiir',
    'saglık': 'Sağlık',
    'yabacı': 'Yabancı',
  };

  static String _lower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  static String _capital(String w) =>
      '${w[0] == 'i' ? 'İ' : w[0] == 'ı' ? 'I' : w[0].toUpperCase()}${w.substring(1)}';

  static String normalize(String raw) {
    final key = _lower(raw).replaceAll('â', 'a').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (_junk.contains(key)) return unknown;
    if (key.startsWith('ingilizce')) return 'İngilizce';
    final alias = _alias[key];
    if (alias != null) return alias;
    return key.replaceAllMapped(RegExp(r'[^ \-/()]+'), (m) => m[0] == 've' ? 've' : _capital(m[0]!));
  }
}
