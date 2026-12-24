# UyduBul Pro — AR Uydu Bulucu & Güncel Frekans Arama (iOS & Android)

Uydu sistemleri ustaları ve son kullanıcılar için geliştirilmiş **Canlı AR Gökyüzü Uydu Bulucu**, **Pusula & LNB Skew Hesaplayıcı** ve **Çevrimdışı Destekli Güncel Türksat & Uydu Kanal Frekans Arama** uygulaması.

## Özellikler
1. **Canlı AR Gökyüzü Uydu Bulucu (`AR Gökyüzü`):**
   - Telefonun kamerasını gökyüzüne kaldırdığında GPS + Pusula + İvmeölçer sensörleriyle tüm görünür uyduları (**Türksat 42°E, Hotbird 13°E, Eutelsat 7°E, Astra 19.2°E, Azerspace 46°E** vb.) ve jeosenkron uydu kuşağını canlı görüntü üzerine çizer.
   - Seçili uyduya hizalandığında nişangah yeşile döner ve telefon **titreşimle (Haptic)** kilitlenir.
   - Masaüstünde veya simülatör modunda ekranı sürükleyerek 360° gökyüzünü test edebilirsin.
2. **Pusula & Görsel LNB Skew (`Pusula & LNB`):**
   - Gerçek jeosenkron yörünge matematiğiyle **Azimuth (Yön)**, **Elevation (Yükseklik)** ve **LNB Skew (Polarizasyon dönme açısı)** hesaplar.
   - Türkiye ve KKTC şehirleri için hazır konum seçici + tek tuşla GPS güncelleme.
3. **Güncel Kanal & Frekans Arama (`Frekans Ara`):**
   - Kanal adı veya frekansla anında arama, uydu ve **Şifresiz (FTA)** filtresi, Türksat 42°E Otomatik Şebeke Tarama bilgisi ve tek tuşla WhatsApp'a kopyalama.
   - `lib/services/frequency_sync_service.dart` içindeki `remoteJsonUrl` alanına kendi Supabase veya GitHub JSON adresini eklediğinde App Store güncellemesi gerekmeden tüm kullanıcıların frekansları anında güncellenir!

---

## Nasıl Çalıştırılır?

### 1. Proje Platform Klasörlerini Tamamla ve Paketleri İndir
PowerShell'de proje klasörüne girip şu 2 komutu çalıştır:
```powershell
cd C:\Users\DARG\.gemini\antigravity\scratch\uydubul_pro
flutter create .
flutter pub get
```

### 2. Bilgisayarda Hemen Test Et (Chrome veya Windows)
```powershell
flutter run -d chrome
```
*(Masaüstünde AR ekranı otomatik **Simülatör Modu** ile açılır — fareyle gökyüzünü sürükleyip Türksat 42°E'yi kilitleyebilir, Pusula/LNB ve Frekans Arama ekranlarını test edebilirsin!)*

### 3. iPhone (App Store) İçin Gerekli `ios/Runner/Info.plist` İzinleri
`flutter create .` çalıştırdıktan sonra oluşan `ios/Runner/Info.plist` dosyasına şu 3 izin satırını ekle:
```xml
<key>NSCameraUsageDescription</key>
<string>Gökyüzündeki uyduların konumunu canlı kamera üzerinde göstermek için kamera izni gereklidir.</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>Bulunduğunuz konuma göre çanak anten yönü, eğimi ve LNB açısını doğru hesaplamak için konum izni gereklidir.</string>
<key>NSMotionUsageDescription</key>
<string>Telefonun gökyüzüne eğimini algılayarak uydu hizalaması yapmak için hareket sensörü izni gereklidir.</string>
```
