import 'dart:convert';
import 'dart:io';

typedef BookInfo = ({String title, String author, String publisher, String pages});

/// ISBN'den kitap bilgisi: önce Google Books, bulunamazsa Open Library.
class IsbnLookup {
  static Future<BookInfo?> find(String isbn) async {
    // Yalnız kitap ISBN'i sorulur; bizim iç barkodlarımız dışarı gitmez.
    if (!RegExp(r'^97[89]\d{10}$').hasMatch(isbn)) return null;
    final g = await _get(Uri.https('www.googleapis.com', '/books/v1/volumes', {'q': 'isbn:$isbn'}), parseGoogle);
    return g ?? await _get(Uri.https('openlibrary.org', '/api/books', {'bibkeys': 'ISBN:$isbn', 'format': 'json', 'jscmd': 'data'}), (j) => parseOpenLibrary(j, isbn));
  }

  static Future<BookInfo?> _get(Uri url, BookInfo? Function(Map) parse) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final res = await (await client.getUrl(url)).close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      return parse(jsonDecode(await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 8))) as Map);
    } catch (_) {
      return null; // internet yok / bozuk yanıt: elle yazılır
    } finally {
      client.close(force: true);
    }
  }

  static BookInfo? parseGoogle(Map j) {
    final v = (j['items'] as List?)?.firstOrNull?['volumeInfo'] as Map?;
    if (v == null || v['title'] == null) return null;
    return (title: '${v['title']}', author: (v['authors'] as List?)?.join(', ') ?? '', publisher: '${v['publisher'] ?? ''}', pages: _pages(v['pageCount']));
  }

  static BookInfo? parseOpenLibrary(Map j, String isbn) {
    final v = j['ISBN:$isbn'] as Map?;
    if (v == null || v['title'] == null) return null;
    String names(String key) => (v[key] as List?)?.map((e) => e['name']).join(', ') ?? '';
    return (title: '${v['title']}', author: names('authors'), publisher: names('publishers'), pages: _pages(v['number_of_pages']));
  }

  static String _pages(Object? n) => n is int && n > 0 ? '$n' : '';
}
