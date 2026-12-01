/// Okul yapısı: sınıf ve şube listeleri, normalizasyon.
class School {
  /// Varsayılan şubeler (Ayarlar'dan değiştirilebilir).
  static const defaultSections = ['A', 'B', 'K', 'M', 'N', 'R', 'P', 'S', 'T'];
  static const grades = ['9', '10', '11', '12'];

  static const kindStudent = 'ogrenci';
  static const kindTeacher = 'ogretmen';

  /// "a", " k " -> "A", "K". Listede yoksa [keepUnknown] false ise boş döner.
  static String normSection(String s, {List<String>? allowed, bool keepUnknown = false}) {
    final u = s.trim().toUpperCase();
    if (u.isEmpty) return '';
    if ((allowed ?? defaultSections).contains(u)) return u;
    return keepUnknown ? u : '';
  }

  static String normGrade(String g) => grades.contains(g.trim()) ? g.trim() : '';

  static List<String> parseSections(String csv) {
    final out = <String>[];
    for (final p in csv.split(RegExp(r'[,\s;]+'))) {
      final u = p.trim().toUpperCase();
      if (u.isNotEmpty && !out.contains(u)) out.add(u);
    }
    return out.isEmpty ? defaultSections : out;
  }
}
