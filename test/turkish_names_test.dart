import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kutuphane/data/db.dart';
import 'package:kutuphane/data/models.dart';
import 'package:kutuphane/data/repo.dart';
import 'package:kutuphane/ui/name_format.dart';

void main() {
  test('üye araması Türkçe harf ve büyük/küçük harf ayırmaz', () async {
    final dir = Directory.systemTemp.createTempSync('trn');
    final db = await AppDb.open(file: '${dir.path}/k.db');
    final repo = Repo(db.db);
    await repo.saveMember(Member(firstName: 'İREM', lastName: 'ŞAHİN', grade: '9', section: 'A', studentNo: '1'));
    await repo.saveMember(Member(firstName: 'Işıl', lastName: 'Çelik', grade: '10', section: 'B', studentNo: '2'));
    Future<int> n(String q, [String by = 'hepsi']) async => (await repo.members(q: q, by: by)).length;
    expect(await n('i'), 2);
    expect(await n('irem'), 1);
    expect(await n('İrem şahin', 'ad'), 1);
    expect(await n('sahin'), 1);
    expect(await n('IŞIL'), 1);
    expect(await n('çelik'), 1);
    expect(await n('9a'), 1);
    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('ad soyadın her kelimesi büyük harfle başlar (i -> İ, ı -> I)', () async {
    expect(NameFormatter.format('ayşe nur'), 'Ayşe Nur');
    expect(NameFormatter.format('irem  ılgın'), 'İrem  Ilgın');
    expect(NameFormatter.format('öz-şahin '), 'Öz-Şahin ');
    expect(NameFormatter.format('YILMAZ'), 'YILMAZ'); // geri kalan harflere dokunulmaz
    const typed = TextEditingValue(text: 'ali v', selection: TextSelection.collapsed(offset: 5));
    final out = NameFormatter().formatEditUpdate(TextEditingValue.empty, typed);
    expect((out.text, out.selection.end), ('Ali V', 5));

    final dir = Directory.systemTemp.createTempSync('trn2');
    final db = await AppDb.open(file: '${dir.path}/k.db');
    final repo = Repo(db.db);
    await repo.saveMember(Member(firstName: 'fatma zehra', lastName: 'inan'));
    expect((await repo.members()).single.fullName, 'Fatma Zehra İnan');
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
