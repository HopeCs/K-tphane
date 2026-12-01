# Windows Kurulumu

## 1. Gerekli programlar (bir kez)

1. [Git](https://git-scm.com/download/win)
2. [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) (3.47 veya yeni)
3. [Visual Studio Community](https://visualstudio.microsoft.com/tr/downloads/): kurulumda **"C++ ile masaüstü geliştirme"** (Desktop development with C++) seçilmeli. VS Code yeterli değildir.
4. Windows Ayarlar → **Geliştirici Modu**: açık.

## 2. Derleme (PowerShell)

```powershell
git clone https://github.com/HopeCs/K-tphane.git C:\kutuphane
cd C:\kutuphane
flutter doctor
flutter pub get
flutter build windows --release
```

Klasör yolunda Türkçe karakter olmasın. `flutter doctor` Windows satırında hata gösteriyorsa önce onu giderin (Android uyarıları önemsiz).

## 3. Programı çalıştırma

Çıktı: `C:\kutuphane\build\windows\x64\runner\Release\kutuphane.exe`

- Yalnız `.exe` yetmez: **tüm `Release` klasörünü** istediğiniz yere kopyalayın.
- `kutuphane.exe` için masaüstüne kısayol oluşturun.
- Başka bilgisayarda DLL hatası çıkarsa [Microsoft Visual C++ Redistributable (x64)](https://aka.ms/vs/17/release/vc_redist.x64.exe) kurun.

İlk giriş: `admin` / `12345`. **Girişten sonra Ayarlar → Şifre bölümünden değiştirin.**

## 4. Eski bilgisayardaki verileri taşıma

Kitap ve üye kayıtları bu depoda yoktur.

1. Eski bilgisayarda: Ayarlar → Yedekleme ve Veri → **Yedeği başka yere kaydet** → USB'ye alın.
2. Windows'ta programı bir kez açın.
3. `.db` dosyasını `%APPDATA%\com.okul\kutuphane\Kutuphane\Yedek` klasörüne kopyalayın (klasörün tam yolu aynı ekranda "Yedekler" başlığının altında yazar).
4. Programda aynı ekranı açın → o yedeğin yanındaki **Geri yükle**. Program kapanır; tekrar açın.

Yedek yüklendikten sonra şifre, eski bilgisayardaki şifredir.

## 5. Güncelleme

```powershell
cd C:\kutuphane
git pull
flutter pub get
flutter build windows --release
```

Ardından yeni `Release` klasörünü eskisinin üzerine kopyalayın. Veriler `%APPDATA%` altında durduğu için silinmez.
