import 'package:intl/intl.dart';
import '../data/models.dart';
import '../data/repo.dart';

String fmtDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso);
  return d == null ? iso : DateFormat('dd.MM.yyyy').format(d);
}

class ReportData {
  ReportData(this.title, this.columns, this.rows);
  final String title;
  final List<String> columns;
  final List<List<String>> rows;
}

/// Eski programdaki rapor ekranının tamamı. Her biri tablo döndürür;
/// ekranda gösterilir, yazdırılır, PDF/Excel'e verilir.
class Reports {
  Reports(this.r);
  final Repo r;

  String _s(Object? v) => v == null ? '' : '$v';

  /// Özet satırından sınıf etiketi: öğretmen / 9/A / boş.
  String _cls(Map<String, Object?> x) {
    if (x['kind'] == 'ogretmen') return 'Öğretmen';
    final g = _s(x['grade']), sc = _s(x['section']);
    return sc.isEmpty ? g : '$g/$sc';
  }

  Future<ReportData> allBooks() async {
    final b = await r.books();
    return ReportData('Tüm Kitaplar', ['Barkod', 'Kitap Adı', 'Yazar', 'Yayınevi', 'Yıl', 'Sayfa', 'Tür', 'Raf', 'Dolap', 'Adet', 'Rafta'],
        [for (final x in b) [x.barcode, x.title, x.author, x.publisher, x.year, x.pages, x.category, x.shelfNo, x.cabinetNo, '${x.quantity}', '${x.available ?? x.quantity}']]);
  }

  Future<ReportData> booksByCategory({String? category}) async {
    final b = await r.books(category: category);
    b.sort((a, c) => a.category.toLowerCase().compareTo(c.category.toLowerCase()));
    return ReportData(category == null ? 'Kitaplar (Türe Göre)' : 'Tür: $category',
        ['Tür', 'Kitap Adı', 'Yazar', 'Barkod', 'Adet'],
        [for (final x in b) [x.category, x.title, x.author, x.barcode, '${x.quantity}']]);
  }

  Future<ReportData> booksByAuthor(String author) async {
    final b = await r.books(author: author);
    return ReportData('Yazar: $author', ['Kitap Adı', 'Yayınevi', 'Tür', 'Barkod', 'Adet'],
        [for (final x in b) [x.title, x.publisher, x.category, x.barcode, '${x.quantity}']]);
  }

  Future<ReportData> whoReadAuthor(String author) async {
    final rows = await r.loansWhere('l.book_author=?', [author], order: 'l.loaned_at DESC');
    return ReportData('"$author" yazarını okuyanlar', ['Üye', 'Sınıf', 'No', 'Kitap', 'Aldığı', 'Getirdiği'],
        [for (final x in rows) [x.memberName, x.memberClass, x.memberNo, x.bookTitle, fmtDate(x.m['loaned_at'] as String?), fmtDate(x.m['returned_at'] as String?)]]);
  }

  Future<ReportData> authorList() async {
    final rows = await r.rawRows('''SELECT author, COUNT(*) AS titles, SUM(quantity) AS total FROM books
      WHERE active=1 AND author<>'' GROUP BY author ORDER BY total DESC, author COLLATE NOCASE''');
    return ReportData('Yazar Listesi', ['Yazar', 'Kitap Çeşidi', 'Toplam Adet'],
        [for (final x in rows) [_s(x['author']), _s(x['titles']), _s(x['total'])]]);
  }

  Future<ReportData> bookStats() async {
    final st = await r.stats();
    final cats = await r.rawRows('''SELECT CASE WHEN category='' THEN '(türü yok)' ELSE category END AS c,
      COUNT(*) AS n, SUM(quantity) AS q FROM books WHERE active=1 GROUP BY category ORDER BY q DESC''');
    return ReportData('Kitap İstatistiği', ['Tür', 'Kitap Çeşidi', 'Toplam Adet'], [
      ['TOPLAM', '', '${st['toplamKitap']}'],
      ['Rafta (güncel)', '', '${st['guncelKitap']}'],
      ['Emanette', '', '${st['emanette']}'],
      for (final x in cats) [_s(x['c']), _s(x['n']), _s(x['q'])],
    ]);
  }

  Future<ReportData> memberList() async {
    final m = await r.members(status: 'aktif');
    return ReportData('Üye Listesi (mezun olmayanlar)', ['Ad', 'Soyad', 'Sınıf', 'No', 'Cinsiyet', 'Telefon'],
        [for (final x in m) [x.firstName, x.lastName, x.classLabel, x.studentNo, x.gender, x.phone]]);
  }

  Future<ReportData> graduates() async {
    final m = await r.members(status: 'mezun');
    return ReportData('Mezun Öğrenciler', ['Ad', 'Soyad', 'Numara', 'Kayıt Tarihi'],
        [for (final x in m) [x.firstName, x.lastName, x.studentNo, fmtDate(x.registeredAt)]]);
  }

  Future<ReportData> membersByClass() async {
    final m = await r.members(status: 'aktif');
    return ReportData('Üyeler (Sınıfa Göre)', ['Sınıf', 'No', 'Ad', 'Soyad'],
        [for (final x in m) [x.classLabel, x.studentNo, x.firstName, x.lastName]]);
  }

  Future<ReportData> membersHoldingBooks() async {
    final l = await r.loansWhere('l.returned_at IS NULL', [], order: 'l.member_name');
    return ReportData('Kitap Bulunan Üyeler', ['Üye', 'Sınıf', 'No', 'Kitap', 'Yazar', 'Aldığı', 'Teslim Tarihi'],
        [for (final x in l) [x.memberName, x.memberClass, x.memberNo, x.bookTitle, x.bookAuthor, fmtDate(x.m['loaned_at'] as String), fmtDate(x.m['due_at'] as String)]]);
  }

  Future<ReportData> overdue() async {
    final l = await r.overdueLoans();
    return ReportData('Kitap Getirmeyi Geciktirenler', ['Üye', 'Sınıf', 'No', 'Kitap', 'Teslim Tarihi', 'Gecikme (gün)'],
        [for (final x in l) [x.memberName, x.memberClass, x.memberNo, x.bookTitle, fmtDate(x.m['due_at'] as String), '${x.delayDays()}']]);
  }

  Future<ReportData> penalties() async {
    final rows = await r.memberReadingSummary();
    final f = rows.where((x) => ((x['penalty'] as num?) ?? 0) > 0).toList()
      ..sort((a, b) => (b['penalty'] as num).compareTo(a['penalty'] as num));
    return ReportData('Ceza Puanları (1 gün gecikme = 1 puan)', ['Üye', 'Sınıf', 'No', 'Ceza Puanı'],
        [for (final x in f) ['${x['first_name']} ${x['last_name']}'.trim(), _cls(x), _s(x['student_no']), '${(x['penalty'] as num).round()}']]);
  }

  Future<ReportData> membersWithoutBooks() async {
    final rows = (await r.memberReadingSummary(activeOnly: true)).where((x) => x['read_count'] == 0);
    return ReportData('Kitap Almayan Üyeler', ['Üye', 'Sınıf', 'No'],
        [for (final x in rows) ['${x['first_name']} ${x['last_name']}'.trim(), _cls(x), _s(x['student_no'])]]);
  }

  Future<ReportData> membersWithBooks() async {
    final rows = (await r.memberReadingSummary()).where((x) => (x['read_count'] as int) > 0);
    return ReportData('Kitap Alan Üyeler', ['Üye', 'Sınıf', 'No', 'Okuduğu Kitap'],
        [for (final x in rows) ['${x['first_name']} ${x['last_name']}'.trim(), _cls(x), _s(x['student_no']), _s(x['read_count'])]]);
  }

  Future<ReportData> topReaders({int min = 1}) async {
    final rows = (await r.memberReadingSummary()).where((x) => (x['read_count'] as int) >= min).take(200);
    return ReportData('En Çok Kitap Alanlar (en az $min kitap)', ['Sıra', 'Üye', 'Sınıf', 'No', 'Kitap Sayısı'], [
      for (final e in rows.indexed) ['${e.$1 + 1}', '${e.$2['first_name']} ${e.$2['last_name']}'.trim(), _cls(e.$2), _s(e.$2['student_no']), _s(e.$2['read_count'])]
    ]);
  }

  Future<ReportData> loansBetween(DateTime a, DateTime b) async {
    final l = await r.loansBetween(a, b);
    return ReportData('${DateFormat('dd.MM.yyyy').format(a)} - ${DateFormat('dd.MM.yyyy').format(b)} Arası Kitap Alanlar',
        ['Üye', 'Sınıf', 'No', 'Kitap', 'Aldığı', 'Getirdiği'],
        [for (final x in l) [x.memberName, x.memberClass, x.memberNo, x.bookTitle, fmtDate(x.m['loaned_at'] as String), fmtDate(x.m['returned_at'] as String?)]]);
  }

  Future<ReportData> loansOnDate(DateTime d) => loansBetween(d, d).then((x) =>
      ReportData('${DateFormat('dd.MM.yyyy').format(d)} Tarihinde Kitap Alanlar', x.columns, x.rows));

  /// "Üye kitap okuma detaylı inceleme": üyenin tüm kitapları ve ceza puanı.
  Future<ReportData> memberDetail(Member m) async {
    final l = await r.loansOfMember(m.id!);
    final pts = l.fold<int>(0, (a, x) => a + x.delayDays());
    return ReportData('${m.fullName} (${m.classLabel}, No ${m.studentNo}) - Ceza Puanı: $pts',
        ['Kitap', 'Yazar', 'Aldığı', 'Teslim Tarihi', 'Getirdiği', 'Gecikme'],
        [for (final x in l) [x.bookTitle, x.bookAuthor, fmtDate(x.m['loaned_at'] as String), fmtDate(x.m['due_at'] as String), fmtDate(x.m['returned_at'] as String?), '${x.delayDays()}']]);
  }
}

/// Ayarlar sayfasındaki rapor başlığı önizlemesi için örnek tablo.
class ReportPreview {
  static final sample = ReportData('Örnek Rapor', ['Sütun 1', 'Sütun 2'], [['Örnek', 'Veri']]);
}
