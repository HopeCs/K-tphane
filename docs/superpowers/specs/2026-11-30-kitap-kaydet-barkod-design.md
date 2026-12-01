# Kitap kaydet: tek barkod kutusu, belirgin bildirim

Onay: 2026-11-30 (sohbette, yaklaşım A).

## Amaç
Barkod bir kez okutulur, gerisini program yapar. Şu an soldaki aramaya okutup, kitap yoksa barkodu sağdaki forma elle yazmak gerekiyor.

## Davranış
1. Kitap Kaydet üstünde büyük "BARKOD OKUT" kutusu; sayfa açılınca imleç oradadır.
2. Kayıt yoksa: boş form, barkod dolu, imleç "Kitap adı"nda.
3. Kayıt varsa: bilgiler forma gelir, "zaten kayıtlı (adet N)" yazar, "Adedi +1" düğmesi çıkar.
4. Kaydedince büyük yeşil "KİTAP KAYDEDİLDİ — ad, adet" bildirimi; güncellemede "KİTAP GÜNCELLENDİ", adet artışında "ADET ARTIRILDI".
5. Kaydedince (ve Adedi +1 sonrası) form boşalır, imleç barkod kutusuna döner.
6. Hata bildirimi aynı büyüklükte, kırmızı.

## Yaklaşımlar
- A, üstte ayrı barkod kutusu (seçildi): düzen tanıdık, arama ayrı.
- B, arama kutusunda Enter: az değişiklik, kutunun işi belirsiz.
- C, adım adım ekran: en açık, en büyük iş.

## Kapsam dışı
İnternetten ISBN ile bilgi çekme. Diğer ekranların düzeni.

## Yapana bırakılan
Okutulan barkod tire/boşluk/ISBN-10 ise mevcut `Barcodes.fix` kuralıyla düzeltilir. Rakam olmayan okutma kırmızı bildirimle reddedilir. Aynı barkod birden çok kitaptaysa ilki gelir ve kaç kitapta olduğu yazılır. Emanet ekranından açılan kayıt formu bugünkü gibi çalışır (barkod kutusu gizli, kaydedince geri döner).
