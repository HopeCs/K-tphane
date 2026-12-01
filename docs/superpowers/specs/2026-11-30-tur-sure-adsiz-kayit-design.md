# Tür temizliği, elle süre, adsız kitaplar, hızlı kitap kaydı

Onay: 2026-11-30 (sohbette).

## Amaç / kapsam
1. Aynı türün farklı yazımları birleşir (büyük/küçük harf, yazım hatası). `İngilizce…` -> `İngilizce`,
   Din çeşitleri -> `Din`, anlamsız/boş -> `Belirtilmedi`. Alt türler (Polisiye Roman, Çocuk Romanı)
   ve Hikaye/Öykü ayrı kalır. Yeni kayıt ve Excel'de de aynı kural.
2. Emanet onayında gün sayısı elle yazılabilir; +/- kalır.
3. `(adsız)`/boş adlı, emanet geçmişi olmayan kitaplar silinir.
4. Emanette barkod bulunamazsa "Kitabı kaydet": barkod dolu form, kaydedince onaya devam.

Kapsam dışı: tür listesi yönetim ekranı, başka alanların temizliği.

## Yaklaşımlar
- DB v5 geçişi (seçildi): her kurulumda bir kez, önce yedek.
- Elle SQL: yalnız bu Mac'i düzeltir.

## Ek (onay: 2026-11-30): aynı kitabın kopyaları tek satır
- Aynı barkod (yer tutucu değil) + aynı ad (yazım farkı dahil, sayı/cilt farkı yok) = tek satır, adetler toplanır.
- En sık yazım kalır, boş alanlar diğerlerinden dolar, emanetler kalan satıra bağlanır. DB v6, önce yedek.
- Kısa adlar ("The Lost World") ayrı kalır.
- Yeni kayıtta "Adedi artır" sorulur; Excel ve eski veri aktarımı kendiliğinden birleştirir.
- Yaklaşımlar: DB geçişi (seçildi) / yalnız listede gruplama (stok ve barkod hâlâ dağınık kalır).

## Ek (onay: 2026-11-30): Kitap Kontrol (raf sayımı)
- Barkod okut = +1; sayı elle de yazılır/sıfırlanır. Sayım veritabanında (DB v7, `stock_count`), app kapansa da sürer.
- Kayıtsız barkod: "Kitabı kaydet", sayıma 1. Aynı barkod birden çok kitapta: sorulur.
- Bitir (yönetici): önizleme, `SİL` yazılır, yedek. Yeni adet = okutulan + emanette. 0 ise kayıttan düşülür (active=0).
- İptal: yalnız sayım silinir.
- Yaklaşımlar: kalıcı tablo (seçildi) / yalnız ekranda tutma (kapanınca kaybolur).
