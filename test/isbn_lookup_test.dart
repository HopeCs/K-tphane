import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/services/isbn_lookup.dart';

void main() {
  test('Google Books yanıtı', () {
    final i = IsbnLookup.parseGoogle({'items': [{'volumeInfo': {'title': 'Sefiller', 'authors': ['Victor Hugo'], 'publisher': 'Can', 'pageCount': 500}}]});
    expect(i, (title: 'Sefiller', author: 'Victor Hugo', publisher: 'Can', pages: '500'));
    expect(IsbnLookup.parseGoogle({'totalItems': 0}), isNull);
  });

  test('Open Library yanıtı, eksik alanlar boş', () {
    final i = IsbnLookup.parseOpenLibrary({'ISBN:1': {'title': 'Sefiller', 'authors': [{'name': 'Victor Hugo'}]}}, '1');
    expect(i, (title: 'Sefiller', author: 'Victor Hugo', publisher: '', pages: ''));
    expect(IsbnLookup.parseOpenLibrary({}, '1'), isNull);
  });
}
