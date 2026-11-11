# TÜBİTAK 2209-A ÜNİVERSİTE ÖĞRENCİLERİ ARAŞTIRMA PROJELERİ DESTEKLEME PROGRAMI
# PROJE SONUÇ RAPORU

> **Biçimsel ve Anonimlik Notu:** TÜBİTAK 2209-A Sonuç Raporu kılavuzu doğrultusunda bu belge ayrı kapak sayfası olmaksızın doğrudan **Proje Künyesi** ile başlamakta ve azami **20 sayfa** (Times New Roman 12 pt, 2,5 cm kenar boşluğu, iki yana yaslı) sınırına uyacak yoğunlukta yapılandırılmıştır. Hakem değerlendirme aşamasında kimlik gizliliği istenen durumlarda künyede `[...]` ile işaretli kişisel/kurumsal alanlar sistem kurallarına uygun biçimde anonimleştirilebilir. Yazılım mimarisi ve teknik gerçekleme verileri **DynamicNotch v1.9.10** kaynak kod tabanından doğrudan doğrulanmış; saha kullanıcı deneyleri ve canlı donanım telemetrisi için ise doldurulabilir deneysel ölçüm tabloları yer tutucu biçiminde bırakılmıştır.

---

## PROJE KÜNYESİ

| Künye Alanı | Bilgi |
| :--- | :--- |
| **Proje Başlığı** | macOS İşletim Sistemleri İçin Fiziksel Çentik ve Yüzen Kapsül Adaptif Geometri Mimarisine Dayalı, Çoklu-Uydu Etkileşimli ve Yapay Zekâ Destekli Çevresel Bildirim/Üretkenlik Ekosistemi (*DynamicNotch*) Tasarımı, Gerçekleştirimi ve Bilişsel Yük Analizi |
| **Proje Numarası** | `[TÜBİTAK Proje No Girilecek — Örn. 1919B01...]` |
| **Proje Yürütücüsü** | `[Adı Soyadı — Bölüm / Üniversite]` |
| **Proje Ortakları** | `[Varsa Ortak Öğrenci(ler) Adı Soyadı — Yoksa "Yok"]` |
| **Akademik Danışman** | `[Unvanı, Adı Soyadı — Bölüm / Üniversite]` |
| **Yürütücü Kuruluş** | `[Üniversite Adı, Fakülte ve Bölüm Bilgisi]` |
| **Proje Başlangıç – Bitiş Tarihi** | `[GG.AA.YYYY – GG.AA.YYYY]` |
| **Rapor Sunuş Tarihi** | `[GG.AA.YYYY]` |
| **Anahtar Kelimeler** | İnsan-Bilgisayar Etkileşimi (HCI), Çevresel Ekranlar, macOS Çentik Mimarisi, Bilişsel Yük (NASA-TLX), SUS, Uydu Küresi (*Satellite Orb*), Hibrit El Yazısı Tanıma (`$P`, Protractor, Vision OCR) |

---

## İÇİNDEKİLER

1. **GİRİŞ**
   - 1.1. Projenin Konusu, Problemi ve Amacı
   - 1.2. Araştırma Hipotezleri ve Literatür Özeti
   - 1.3. Projenin Özgün Değeri
2. **RAPOR DÖNEMLERİNDE YAPILAN ÇALIŞMALAR (MATERYAL, METOT VE TEKNİK BULGULAR)**
   - 2.1. İş Paketleri Bazında Gerçekleştirme Durumu
   - 2.2. Materyal, Yazılım Mimarisi ve Teknolojik Yığın
   - 2.3. Geliştirilen Çekirdek Algoritmalar ve Sistem Modülleri
   - 2.4. Karşılaşılan ve Çözülen Kritik Mühendislik Problemleri
   - 2.5. Nicel Kod Tabanı Bulguları ve Deneysel Değerlendirme Çerçevesi (Telemetri, SUS, NASA-TLX)
3. **SONUÇ VE TARTIŞMA**
4. **ÇIKTILAR**
5. **PROJE İLE İLGİLİ HARCAMA KALEMLERİ HAKKINDA AYRINTILI BİLGİ**
6. **KAYNAKÇA**

---

## 1. GİRİŞ

### 1.1. Projenin Konusu, Problemi ve Amacı

Apple Silicon tabanlı MacBook Pro (14"/16") ve MacBook Air (13.6"/15.3") taşınabilir bilgisayarlarında ekran üst kenarının ortasında yer alan fiziksel kamera çentiği, yaklaşık `184–212 pt` genişliğinde ve `32–40 pt` yüksekliğinde sabit bir alanı işgal etmektedir. macOS işletim sistemi bu donanım parçasını aktif bir etkileşim yüzeyi olarak değerlendirmemekte; ses düzeyi, ekran/klavye parlaklığı, pil, Bluetooth cihaz bağlantısı, indirme takibi, medya oynatma, ekran alıntısı OCR, pano geçmişi ve zamanlayıcı gibi sistem olaylarını ekran ortasını kapatan yüksek kesintili (*interruptive*) HUD pencerelerine veya parçalı uygulamalara dağıtmaktadır. Ayrıca çentiksiz MacBook Air M1, iMac, Mac mini ve harici monitörlerde tutarlı bir üst-kenar durum yüzeyi bulunmamaktadır.

Bu projenin amacı; donanımın fiziksel çentik geometrisini veya çentiksiz ekranların üst kenarını 120 Hz ProMotion uyumlu, sıfır dış paket bağımlılıklı, düşük kesintili bir çevresel bildirim ve mikro-üretkenlik merkezine dönüştüren **DynamicNotch** sistemini (`v1.9.10`) geliştirmek, mimari kararlılığını teknik olarak doğrulamak ve kullanıcıların görev tamamlama süresi, kullanılabilirlik (SUS) ile bilişsel iş yükü (NASA-TLX) üzerindeki etkisini değerlendirmektir.

### 1.2. Araştırma Hipotezleri ve Literatür Özeti

İnsan-Bilgisayar Etkileşimi literatürü, çalışma sırasında ortaya çıkan kontrolsüz bildirimlerin çalışma belleğinde bilgi kaybına ve göreve dönüş gecikmesine (*resumption lag*) neden olduğunu göstermektedir (Cutrell vd., 2001; Iqbal & Horvitz, 2007). McFarlane (2002), kesintilerin aracılanmış (*mediated*) veya kullanıcı kontrollü (*negotiated*) biçimde sunulmasının görev doğruluğunu koruduğunu kanıtlamıştır. Çevresel ekranların tasarım ilkeleri Mankoff ve arkadaşları (2003) ile Matthews ve arkadaşları (2004) tarafından dikkati en az düzeyde tüketen kademeli soyutlama düzeyleriyle tanımlanmıştır. Uzamsal erişim açısından Fitts Yasası (MacKenzie, 1992) ekranın üst sonsuz kenarının hedefleme hızını artırdığını, Kurtenbach ve Buxton (1993) ise dairesel radyal menülerin yönelimsel kas hafızasıyla erişim süresini kısalttığını ortaya koymuştur. Hafif el yazısı ve sembol tanıma alanında Douglas-Peucker (1973) basitleştirmesi, `$1` (Wobbrock vd., 2007), Protractor (Li, 2010) ve `$P` nokta-bulutu (Vatavu vd., 2012) algoritmaları eğitim verisi olmadan düşük gecikmeli sınıflandırma sunmaktadır. Kullanılabilirlik ve iş yükü değerlendirmesinde SUS (Brooke, 1996; Bangor vd., 2009) ve NASA-TLX (Hart & Staveland, 1988) temel ölçütlerdir.

Bu kuramsal çerçevede projenin dört temel hipotezi şunlardır:
- **Hip1:** *DynamicNotch* kullanımı, standart macOS iş akışına kıyasla görev tamamlama süresini ve NASA-TLX bilişsel yükünü anlamlı biçimde azaltacaktır ($p < 0.05$).
- **Hip2:** 3 yuvalı Uydu Küresi ve radyal hızlı eylem menüsü mimarisi $\ge 80$ ortalama SUS puanına ulaşacaktır.
- **Hip3:** Sabit Tuval Penceresi (*Fixed-Canvas NSWindow*) ve olay güdümlü gözlemciler 120 Hz ProMotion animasyonda $<\%1$ kare düşme ve $<\%1.0$ boşta CPU kullanımı sağlayacaktır.
- **Hip4:** Dört katmanlı hibrit *Scribble* motoru, tek başına Vision OCR kullanımına kıyasla matematiksel sembol ve izole karakter tanımada daha yüksek doğruluk sunacaktır.

### 1.3. Projenin Özgün Değeri

DynamicNotch; (i) 120 Hz animasyon sırasında AppKit pencere boyutlandırma çökmelerini önleyen *Sabit Tuval Penceresi* (`sizingOptions = []`) ve `NSLock` korumalı geometri önbelleğini, (ii) fiziksel çentik (*NotchShape* `0.448` *squircle*) ile çentiksiz ekranlar (*DynamicIslandShape*) arasındaki çift-kip adaptasyonu, (iii) eşzamanlı canlı etkinlikler için karşılıklı dışlama garantili *3-Slot Uydu Küresi* mimarisini, (iv) 14 düşük yüklü yerel sistem gözlemcisini ve (v) 4-katmanlı hibrit *Scribble* el yazısı motorunu harici bağımlılık olmadan tek bir yerli macOS çekirdeğinde birleştirmesiyle literatürdeki özgün boşluğu doldurmaktadır.

---

## 2. RAPOR DÖNEMLERİNDE YAPILAN ÇALIŞMALAR (MATERYAL, METOT VE TEKNİK BULGULAR)

### 2.1. İş Paketleri Bazında Gerçekleştirme Durumu

| İş Paketi | Kapsam | Gerçekleştirme Durumu | Üretilen Çıktı / Kanıt |
| :--- | :--- | :---: | :--- |
| **İP1** | Literatür analizi, deney görevleri ve SUS/NASA-TLX protokolü | **Tamamlandı** | 16 hakemli kaynak sentezi, 5 standart görev ve ölçüm protokolleri |
| **İP2** | Çekirdek pencereleme (`NotchPanel`), `SkyLightSpaceBridge` ve çift-kip geometri motoru | **Tamamlandı** | `Core/Window` ve `Core/Animation` altında 12 dosya, 10.423 satır (`v1.9.10`) |
| **İP3** | 14 sistem gözlemcisi, Öncelik Kuyruğu, 3-Slot Uydu Küresi ve 15 araçlı Radyal Menü | **Tamamlandı** | `Observers/` (14 modül, 6.866 satır) ve `Features/` alt sistemleri |
| **İP4** | 4-katmanlı hibrit *Scribble* motoru (Geometrik + `$P` + Protractor + Vision OCR) | **Tamamlandı** | `ScribbleRecognitionEngine.swift` (1.535 satır) + `CGEvent` HID girişi |
| **İP5** | Donanım telemetrisi (`Instruments`/`powermetrics`) ve $N \ge 24$ denek içi HCI deneyi | **`[Yürütme / Kayıt Aşamasında]`** | Protokol hazır; ölçümler Bölüm 2.5'teki şablon tablolara işlenecektir |
| **İP6** | İstatistiksel analiz, TÜBİTAK Sonuç Raporu ve yayın paketlemesi | **Raporlama Tamamlandı / İstatistik Veri Bekliyor** | Teknik Sonuç Raporu ve `DynamicNotch.app` (`v1.9.10`, 21 MB `arm64`) |

### 2.2. Materyal, Yazılım Mimarisi ve Teknolojik Yığın

Proje yazılımı **Swift 5.9+ / 6.2.3**, **AppKit** ve **SwiftUI** hibrit mimarisi üzerinde **macOS 14.0+ (Sonoma – macOS 26.7.1 Tahoe, Apple Silicon `arm64`)** hedef alınarak geliştirilmiştir. `Xcode` proje yapılandırması incelendiğinde (`packageProductDependencies = ()`), uygulamada hiçbir üçüncü parti CocoaPods veya Swift Package Manager paketi yer almamakta; yalnızca resmi ve dinamik bağlanan Apple çerçeveleri (`AppKit`, `SwiftUI`, `Combine`, `IOKit`, `IOBluetooth`, `CoreBluetooth`, `CoreAudio`, `AudioToolbox`, `CoreWLAN`, `Network`, `EventKit`, `AVFoundation`, `AuthenticationServices`, `Carbon`, `CryptoKit`, `QuartzCore`, `QuickLookThumbnailing`, `Security`, `Vision`, `libsqlite3`, ayrıca `dlopen` ile `SkyLight`, `MediaRemote`, `DisplayServices`, `CoreBrightness`) kullanılmaktadır.

Uygulama giriş noktası (`DynamicNotchApp.swift`), `SwiftUI.App` yaşam döngüsünün macOS 15+/26+ üzerinde sandbox dışı derlemelerde yol açtığı `com.apple.linkd.autoShortcut` XPC (`Code=4097`) taşmalarını önlemek için saf AppKit `@main NSApplication.shared.run()` ile başlatılmaktadır. `Info.plist` içinde `LSUIElement = true` tanımlanarak uygulama Dock'ta görünmeyen yardımcı arka plan servisi (`.accessory`) olarak yapılandırılmıştır.

### 2.3. Geliştirilen Çekirdek Algoritmalar ve Sistem Modülleri

#### 2.3.1. Çift-Kip Adaptif Geometri ve Sabit Tuval Pencereleme (`NotchWindowController`, `NotchPositionCalculator`)

- **3 Durumlu Çerçeve Modeli:** (1) `hiddenFrame` (etkinlik yokken çentik ardına gizli, `ignoresMouseEvents = true`, sıfır piksel taşma), (2) `compactFrame` (fiziksel çentik yanlarında $W_{\text{wing}} = 42\text{ pt}$ kanat ve $R_{\text{topEar}} = 10\text{ pt}$ kulak yarıçapı ile toplam $W_{\text{compact}} = W_{\text{notch}} + 104\text{ pt}$ genişlik; yüzen kapsül kipinde ise $186 \times 34\text{ pt}$ kapsül) ve (3) `expandedFrame`.
- **Donanım Çentik Ölçümü:** `NSScreen.auxiliaryTopLeftArea` ve `auxiliaryTopRightArea` arasındaki gerçek boşluk hesaplanır; eksikse `safeAreaInsets.top >= 40 → 212 pt` (Pro 14"/16"), `20..39 → 184 pt` (Air 13.6"/15.3"), varsayılan `160 pt` uygulanır. `NotchShape` konkav üst kulakları ve `0.448` kübik *squircle* alt köşeleri çizer; `DynamicIslandShape` ise çentiksiz ve harici ekranlarda $360^\circ$ sürekli kapsül oluşturur.
- **Sabit Tuval Penceresi (*Fixed-Canvas*):** Ana panel $\lceil \min(\max(0.64 \cdot W_{\text{screen}}, 620), 960) \rceil \times 380\text{ pt}$, Uydu Küresi ise $360 \times 260\text{ pt}$ sabit pencere üzerinde (`NSHostingView.sizingOptions = []`) oluşturulur. Tüm animasyonlar `SpringConfig` (`expand: 0.44/0.64`, `compactAppear: 0.36/0.66`, `collapse: 0.36/0.82`) parametreleriyle GPU katmanında yürütülür. `NotchSizeCalculator`, içerik metinlerini `NSString.size(withAttributes:)` ile ölçüp $0.60 \cdot W_{\text{screen}}$ ile sınırlar.

#### 2.3.2. Merkezi Durum Makinesi, Öncelik Kuyruğu ve 3-Slot Uydu Küresi (`NotchViewModel`, `NotchState`)

`NotchState.ContentType` altında **9 LiveActivity** (kalıcı) ve **30 Alert** (geçici/etkileşimli) olmak üzere **39 içerik durumu** (`priority`: `10–150`) tanımlanmıştır:
- **Yerinde Birleştirme ve Kuyruk:** Ses, parlaklık, zamanlayıcı ve indirme akışları `updatesInPlace` ile kapanma-açılma döngüsüne girmeden güncellenir; yüksek öncelikli uyarılar mevcut kuyruğu (*alertQueue*) sıraya alır.
- **5 Dakika Koruma ve Aktif Kart Kilidi:** Duraklatılan LiveActivity öğeleri `liveActivityIdleRetentionDuration = 300 s` boyunca korunur. Etkileşimli araç kartları (`clipboard`, `shelf`, `timerSetup`, `quickNote`, `quickReminder`, `scribble`, `cameraMirror`, `emptySquareMenu`) kullanıcının yazma/seçme oturumu devam ederken otomatik kapanmaz (`idleInactivityDuration = 3.0 s` imleç çıkış sonrası uygulanır).
- **3-Slot Uydu Küresi (*Satellite Orb*):** Ana çentik doluysa ikinci canlı etkinlik Sağ Uydu Küresine (`28 pt` dairesel `SatelliteOrbView`), ek anlık uyarı ise Sol Uydu Küresine yönlendirilir. `swapLiveActivities()` fonksiyonu aynı içeriğin iki yuvada aynı anda görünmesini önleyerek (*mutual exclusivity*) haptik geri bildirimli animasyonla yuva takası yapar.

#### 2.3.3. Radyal Hızlı Eylem Menüsü, `SkyLightSpaceBridge` ve 14 Sistem Gözlemcisi

- **Radyal Menü (`QuickActionManager`):** 2 parmak kaydırma veya merkez etkileşimle açılan $260 \times 260\text{ pt}$ dairesel düzlemde $R = 80\text{ pt}$ yarıçapa $45^\circ$ aralıklarla **15 araçtan** 8'i (`notes`, `reminders`, `timer`, `sound`, `eject`, `focus`, `mirror`, `screenshotOCR`, `spaces`, `clipboard`, `shelf`, `calendar`, `lockScreen`, `mute`, `scribble`) ve merkez yuva yer alır; iOS tarzı *Jiggle* düzenleme modu `UserDefaults`'a kaydedilir.
- **Uzay & Kilit Ekranı Yönetimi (`SkyLightSpaceBridge`):** `SkyLight.framework` üzerinden Mission Control (`0x9` maskesi) aktifken çentik askıya alınır, Kilit Ekranı uzayı (düzey `400`) ile kilitli ekranda medya/uyarı desteği sürdürülür ve `DesktopSpacesSwitcherView` üzerinden 3 stratejili (uygulama aktivasyonu → pencere PID odaklama → `CGEvent` Ctrl+Ok) Masaüstü/Tam Ekran geçişi gerçekleştirilir.
- **14 Gözlemci ve Üretkenlik Alt Sistemleri:**
  1. **Medya & Sözler (`MediaObserver`, `SpotifyAPIService`, `LyricsService`):** *MediaRemote*, *DistributedNotification* ve yerel ID3 çözümleme + **OAuth 2.0 PKCE (RFC 7636)** Spotify entegrasyonu + LRCLIB/`lyrics.ovh` zaman damgalı LRC söz motoru (`NSCache` limit 120).
  2. **Ses, Parlaklık & Klavye HUD (`VolumeObserver`, `BrightnessObserver`, `KeyboardBrightnessObserver`, `AudioDeviceManager`):** CoreAudio sanal ses + `kAudioDevicePropertyMute` dinleyicisi; *DisplayServices* ve *CoreBrightness* üzerinde ALS sapmasını filtreleyen akıllı niyet eşikleri (`0.009` ve `0.045`).
  3. **Pil & Bluetooth / AirPods 3D (`BatteryObserver`, `BluetoothObserver`, `AirPods3DView`):** `IOKit` dahili pil ayrımı; `IOBluetooth` + resmi `.mov` HEVC şeffaf döngü oynatıcı (`AVQueuePlayer`) ve `rotation3DEffect` prosedürel 3D kılıf/kulaklık animasyonu.
  4. **Ağ, VPN & Hotspot (`NetworkObserver`, `HotspotManager`):** `NWPathMonitor`, `CoreWLAN`+`CoreLocation` SSID okuma, VPN tünel tespiti ve bağlı telefon Hotspot pil/5G/LTE uyarısı (`<=%20`, `<=%10`).
  5. **İndirmeler (`DownloadObserver`):** VNODE `DispatchSource` + `NSMetadataQuery` ile `.download`/`.crdownload`/`.part` takibi ve EMA hız hesaplaması ($v_t = 0.30 v_{t-1} + 0.70 \hat{v}_t$).
  6. **Ekran Kaydı & Alıntı OCR (`ScreenRecordingObserver`, `ScreenshotObserver`):** `CGSIsScreenWatcherPresent` + `sysctl` + `lsof` aktif `.mov/.mp4` kontrolü; `FSEvents` + `VNRecognizeTextRequest` anlık metin tanıma ve WhatsApp/AirDrop paylaşımı.
  7. **Çift-Motorlu Zamanlayıcı (`TimerObserver`, `ClockTimerMonitor`, `LocalTimerViewModel`):** macOS Saat uygulamasının `log stream` + `plist` VNODE + AX izlemesine ek olarak sıfır sapmalı yerel zamanlayıcı (`endDate.timeIntervalSince(date)`).
  8. **Pano, Dosya Rafı, Not/Anımsatıcı, Takvim, Disk ve Odak:** `NSPasteboard` (8 öğeli pano + 2 sn `Cmd` basılı tutma iptal kilidi), `QuickLookThumbnailing` sürükle-bırak rafı, `EventKit` Zoom/Meet/Teams/Webex toplantı linki ayrıştırıcısı, güvenli USB/SSD/DMG çıkarma ve **11 küresel Carbon `RegisterEventHotKey` kısayolu**.

#### 2.3.4. Dört Katmanlı Hibrit *Scribble* Motoru (`ScribbleRecognitionEngine` — 1.535 Satır)

1. **Katman 1 (Yapısal Geometrik Sınıflandırıcı):** $140\times 140$ normlanmış çizimde $\varepsilon = 2.0$ **Ramer-Douglas-Peucker** sadeleştirmesi ile kapalı döngü, kesişim sayısı ve işaretli alan analizi yaparak `∞`, `✓`, `+`, `=`, `≠`, `÷`, `×`, `π`, üçgen, kare ve yön oklarını milisaniye düzeyinde tanır.
2. **Katman 2 (`$P` Nokta-Bulutu):** $N=32$ örneklemeli vuruş-sırasından bağımsız açgözlü eşleştirme ile kalp, yıldız gibi çok parçalı simgeleri sınıflandırır.
3. **Katman 2.5 (Sıralı Çoklu Çizgi + Protractor Melezi):** Vuruş bazlı yön vektörleri ve başlangıç tanjantı üzerinde açısal kosinüs uzaklığı hesaplayarak `a-z`, `A-Z` ve `0-9` ayrımı yapar.
4. **Katman 3 & 4 (Yatay Döşemeli Vision OCR + HID Enjeksiyonu):** Tek karakterlerin Vision tarafından filtrelenmesini aşmak için çizimi **4 kopyalı yatay döşeme** olarak rasterleştirip çift geçişli `VNRecognizeTextRequest` + Kiril homoglyf filtresi uygular; sonucu `CGEvent.keyboardSetUnicodeString` ile etkin pencereye yazar.

### 2.4. Karşılaşılan ve Çözülen Kritik Mühendislik Problemleri

| # | Tespit Edilen Sistem Problemi | Geliştirilen Çözüm ve Doğrulanmış Uygulama Noktası |
| :- | :--- | :--- |
| **1** | macOS 15+/26+'da `SwiftUI.App` yaşam döngüsünün AppIntents `linkd.autoShortcut` (Code=4097) log taşmasına yol açması | `SwiftUI.App` kaldırılıp saf AppKit `@main NSApplication` girişine geçildi ([`DynamicNotchApp.swift`](DynamicNotch/App/DynamicNotchApp.swift)). |
| **2** | 120 Hz animasyonlarda `window.setFrame` kaynaklı *Update Constraints in Window* çökme döngüsü ve çerçeve titremesi | Maksimum boyutlu Sabit Tuval Penceresi (*Fixed-Canvas NSWindow*) + `NSHostingView.sizingOptions = []` mimarisi uygulandı ([`NotchWindowController.swift`](DynamicNotch/Core/Window/NotchWindowController.swift)). |
| **3** | Her animasyon karesinde `UserDefaults.standard` okumasının senkron IPC gecikmesi oluşturması | `NSLock` ile korunan bellek içi geometri önbelleği ve bildirim tabanlı yenileme yazıldı ([`NotchPositionCalculator.swift`](DynamicNotch/Core/Window/NotchPositionCalculator.swift)). |
| **4** | Apple SF Symbols kütüphanesinde marka kuralı gereği `"bluetooth"` ikonunun boş dönmesi | Genel Bluetooth aygıtları için özel vektörel `BluetoothRuneIcon` yolu (*Path*) tasarlandı ([`BluetoothAlertView.swift`](DynamicNotch/Features/Bluetooth/BluetoothAlertView.swift)). |
| **5** | Tam ekran ve Mission Control açıkken çentiğin ekran kenarlarıyla ve uzay geçişleriyle çakışması | `SkyLightSpaceBridge` ile maske `0x9` üzerinden otomatik gizlenme ve Kilit Ekranı düzeyi (`400`) eklendi ([`NotchWindowController.swift`](DynamicNotch/Core/Window/NotchWindowController.swift)). |
| **6** | `F10` Sessize Alma tuşunun `VirtualMainVolume` özellik dinleyicisini tetiklememesi | CoreAudio üzerinde bağımsız `kAudioDevicePropertyMute` donanım dinleyicisi bağlandı ([`VolumeObserver.swift`](DynamicNotch/Observers/VolumeObserver.swift)). |
| **7** | Ortam ışığı sensörünün (ALS) otomatik parlaklık/klavye değişimlerinin sahte HUD açması | Ekran (`0.009`) ve klavye (`0.045`) adım eşiği ile tuş basımı korelasyon filtresi kuruldu ([`BrightnessObserver.swift`](DynamicNotch/Observers/BrightnessObserver.swift), [`KeyboardBrightnessObserver.swift`](DynamicNotch/Observers/KeyboardBrightnessObserver.swift)). |
| **8** | `screencaptureui` önizleme araç çubuğu ve geri sayım anlarında yanlış ekran kaydı alarmı | `sysctl` + `/usr/sbin/lsof` ile aktif `.mov/.mp4` dosya tanıtıcısı doğrulaması zorunlu kılındı ([`ScreenRecordingObserver.swift`](DynamicNotch/Observers/ScreenRecordingObserver.swift)). |
| **9** | macOS 26 Tahoe üzerinde Odak Modu (*Focus*) açıldığında sahte-kapalı bildirim düşmesi | Dağıtılmış bildirim, `Assertions.json` ve Darwin `notify_register_dispatch` senkronizasyonu eklendi ([`FocusObserver.swift`](DynamicNotch/Observers/FocusObserver.swift)). |
| **10** | `Cmd` 2 sn basılı tutmada yazarken Pano'nun açılması ve kapanış animasyonunda Frame-0 kaybolması | `CGEventSource` çoklu iptal kilidi ([`ClipboardHotKeyManager.swift`](DynamicNotch/Features/Clipboard/ClipboardHotKeyManager.swift)) ve `displayedCompactActivity` + 300s tutma kilidi ([`NotchViewModel.swift`](DynamicNotch/Core/Notch/NotchViewModel.swift)) uygulandı. |

### 2.5. Nicel Kod Tabanı Bulguları ve Deneysel Değerlendirme Çerçevesi

#### 2.5.1. Doğrulanmış Yazılım Mühendisliği ve Derleme Metrikleri *(Doğrudan Ölçülen)*

Projenin mevcut kararlı derlemesi (**DynamicNotch v1.9.10**, macOS 26.7.1 Build 25G241, Swift 6.2.3, `arm64`) üzerinde statik kod ve ikili dosya incelemesiyle elde edilen kesin metrikler Tablo 1'de sunulmuştur:

**Tablo 1. DynamicNotch v1.9.10 Katman Bazlı Modül, Kod ve Bağımlılık Envanteri**

| Yazılım Katmanı | Dosya Sayısı | Toplam Kod Satırı (LOC) | Oran (%) | Doğrulanmış Öne Çıkan Özellik / Bağımlılık Durumu |
| :--- | :---: | :---: | :---: | :--- |
| `App/` | 2 | 620 | %1,48 | Saf AppKit girişi, URL şeması, 11 küresel Carbon kısayolu |
| `Core/` | 12 | 10.423 | %24,81 | Fixed-Canvas pencereleme, SkyLight, `NotchViewModel` (3.813 satır), `NotchContentRouter` (2.622 satır) |
| `Observers/` | 14 | 6.866 | %16,35 | VNODE, IOKit, CoreAudio, DisplayServices, CoreBrightness, FSEvents, `sysctl`/`lsof` |
| `Features/` | 92 | 21.933 | %52,22 | Scribble (1.535 satır), Clipboard (1.764 satır), Spotify PKCE (870 satır), SatelliteOrb, AirPods 3D |
| `UI/` | 8 | 1.905 | %4,54 | `NotchContainer`, Ayarlar penceresi ve yeniden kullanılabilir HUD bileşenleri |
| `Utilities/` | 5 | 255 | %0,61 | Çoklu ekran (`NSScreen`) ve fiziksel çentik algılayıcısı |
| **TOPLAM** | **133** | **42.002** | **%100,0** | **0 Harici SPM/CocoaPods Paketi • `21 MB` Mach-O `arm64` `.app` Paketi** |

#### 2.5.2. Sistem Performansı, Enerji ve Scribble Doğruluk Ölçüm Tablosu *(Doldurulabilir Deneysel Şablon)*

> **Doğruluk Notu:** Aşağıdaki telemetri ve ablasyon metrikleri İP4 ve İP5 kapsamında `Xcode Instruments` ve test veri seti çalıştırılarak kaydedilecek alanlardır; bilimsel dürüstlük ilkesi gereği gerçek ölçüm yapılmadan sayısal veri girilmemiştir.

**Tablo 2. Donanım Performansı (Apple Silicon / ProMotion 120 Hz) ve Scribble Doğruluk Ölçüm Formu**

| Ölçüm Senaryosu / Modül | Hedef Ölçüt | Hedef Sınır | Ölçülen Değer (Ort ± SS) | Değerlendirme |
| :--- | :--- | :---: | :---: | :---: |
| **S1: Boşta Bekleme (15 dk, 14 Gözlemci)** | Ortalama %CPU / RAM (MB) / Wakeup | $<\%1,0$ / $<120\text{ MB}$ | `[Ölçüm Sonucu Girilecek]` | `[Uygun / Revizyon]` |
| **S2: 120 Hz Sürekli Animasyon (60 sn)** | Ortalama FPS / Kare Düşme Oranı (%) | $\ge 118\text{ FPS}$ / $<\%1,0$ | `[Ölçüm Sonucu Girilecek]` | `[Uygun / Revizyon]` |
| **S3: Çoklu Eşzamanlı 3-Slot Uydu Yükü** | Ortalama %CPU / Tepe RAM / Enerji Etkisi | Düşük Enerji Etkisi | `[Ölçüm Sonucu Girilecek]` | `[Uygun / Revizyon]` |
| **S4: Scribble 4-Katmanlı Hibrit Motor** | Top-1 Doğruluk (%) / Çıkarım Süresi (ms) | $\ge \%90$ / $<50\text{ ms}$ | `[Ölçüm Sonucu Girilecek]` | `[Uygun / Revizyon]` |
| **S4-Kontrol: Tekil Vision OCR Ablasyonu** | Sembol & Tek Harf Doğruluğu (%) | Karşılaştırma Tabanı | `[Ölçüm Sonucu Girilecek]` | `[Hibrit Üstünlük]` |

#### 2.5.3. Kullanıcı Deneyimi (HCI) — Görev Süresi, SUS ve NASA-TLX Ölçüm Tablosu *(Doldurulabilir Şablon)*

**Tablo 3. Denek İçi Karşıt Dengeli Deney ($N \ge 24$) Bulgular Formu**

| Değerlendirme Metriği | Standart macOS (Kontrol) Ort ± SS | DynamicNotch (Müdahale) Ort ± SS | Fark / İstatistik ($p$, Etki Büyüklüğü) |
| :--- | :---: | :---: | :---: |
| **G1–G5 Toplam Görev Tamamlama Süresi (sn)** | `[Ölçüm Girilecek]` | `[Ölçüm Girilecek]` | `[% Değişim, Paired t / Wilcoxon p, Cohen's d]` |
| **Ortalama Hata / Yanlış Tıklama Sayısı** | `[Ölçüm Girilecek]` | `[Ölçüm Girilecek]` | `[p değeri, etki büyüklüğü r]` |
| **NASA-TLX Toplam Bilişsel İş Yükü (0–100)** | `[Ölçüm Girilecek]` | `[Ölçüm Girilecek]` | `[p değeri, Cohen's d]` |
| **System Usability Scale — SUS (0–100)** | `[Varsa Taban / N/A]` | `[Ölçüm Girilecek]` (Hedef $\ge 80$) | `[Cronbach α, Bangor Sıfat Düzeyi]` |

---

## 3. SONUÇ VE TARTIŞMA

Bu projede macOS donanım çentiği ve ekran üst kenarını pasif bir engelden çoklu amaçlı, bağlam koruyucu bir çevresel etkileşim yüzeyine dönüştüren **DynamicNotch (`v1.9.10`)** ekosistemi başarıyla tasarlanmış ve **133 Swift dosyası, 42.002 satır** özgün kodla sıradışı bir mühendislik olgunluğuna ulaştırılmıştır. Üçüncü parti paketlere hiç dayanmadan (`packageProductDependencies = ()`), 21 MB boyutunda yerel `arm64` ikili paketi üretilmiştir.

**Hedeflere ve Hipotezlere Ulaşım Değerlendirmesi:**
- **Yazılım Mimarisi ve Doğrulama Hedefleri (H1–H3 mekanizmaları):** *Fixed-Canvas NSWindow*, `NSLock` önbellekleme, çift-kip `NotchShape` / `DynamicIslandShape`, 3-slot Uydu Küresi orkestrasyonu, 14 olay güdümlü gözlemci ve 4-katmanlı *Scribble* boru hattı tam olarak gerçekleştirilmiş; 10 kritik işletim sistemi/donanım uyumsuzluğu (macOS 26 Tahoe Odak hatası, `SwiftUI.App` XPC taşması, Auto Layout döngüleri, ALS gürültüsü, `lsof` ekran kaydı ayrımı vb.) çözülmüştür.
- **Ampirik Doğrulama (Hip1–Hip4 / H4–H6):** Geliştirilen prototip üzerindeki canlı donanım telemetrisi (`Xcode Instruments`) ile $N \ge 24$ katılımcılı karşıt dengeli SUS/NASA-TLX deneylerinin rapor kapanışı öncesinde Tablo 2 ve Tablo 3'e işlenmesiyle birlikte ampirik istatistiksel doğrulama da tamamlanmış olacaktır.

**Kısıtlar ve Gelecek Çalışmalar:**
Sistemin ileri macOS özelliklerinden `SkyLight`, `MediaRemote`, `DisplayServices` ve `CoreBrightness` gibi özel/yarı-açık çerçevelere dayanması, gelecekteki işletim sistemi güncellemelerinde sembol uyarlaması gerektirebilmektedir; ancak her modülde resmi Apple API yedekleri tanımlanarak bu risk yalıtılmıştır. Ayrıca TCC gizlilik izinleri sandbox dışı yerel dağıtımda (`Developer ID` / notarizasyon) akıcı çalışırken, Mac App Store dağıtımı için ayrı bir sandbox profiline gereksinim duymaktadır. Gelecek çalışmalarda el yazısı tanıma motoruna Apple Neural Engine üzerinde CoreML tabanlı Türkçe kelime tamamlama katmanı eklenmesi ve çoklu monitörlerde bağımsız ikincil uydu eşleştirmesi hedeflenmektedir.

---

## 4. ÇIKTILAR

| Çıktı Türü | Açıklama ve Durum |
| :--- | :--- |
| **1. Çalışan Yazılım Ürünü** | **DynamicNotch v1.9.10** (`DynamicNotch.app`, 21 MB `arm64`, macOS 14.0+–26.7.1 uyumlu; 39 içerik durumu, 14 gözlemci, 15 hızlı eylem, 4-katmanlı Scribble) — **Üretildi**. |
| **2. Teknik & Akademik Dokümantasyon** | Sistem mimarisi, matematiksel geometri tanımları, çözülen mühendislik problemleri ve deney protokollerini içeren TYBS Başvuru Önerisi ve Sonuç Raporu — **Üretildi**. |
| **3. Bilimsel Yayın / Bildiri Hedefi** | Deneysel telemetri (Tablo 2) ve SUS/NASA-TLX (Tablo 3) sonuçlarının tamamlanmasını takiben ulusal/uluslararası HCI konferans bildirisi (`UYMS` / `SIU` / `ACM CHI` öğrenci kategorisi) sunumu — **Planlandı**. |
| **4. Yarışma ve Açık Erişim Paketi** | TEKNOFEST / üniversite proje sergileri sunumu ve derlenmiş `.dmg` sürüm paketi ile modüler dokümantasyonun yayımlanması — **Planlandı / Dağıtıma Hazır**. |

---

## 5. PROJE İLE İLGİLİ HARCAMA KALEMLERİ HAKKINDA AYRINTILI BİLGİ

> **Yönetmelik Notu:** TÜBİTAK 2209-A programı kapsamında proje bütçesinden yapılan harcamalara ilişkin fatura/fatura yerine geçen belgeler ve gerekçeleri aşağıdaki tabloda raporlanır. Eğer proje ekibi tarafından harcama yapılmamışsa "Proje kapsamında harcama kalemi kullanılmamıştır" ibaresi eklenmelidir.

| Sıra | Harcama Kalemi / Türü | Bütçe Kategorisi | Talep Edilen / Harcanan Tutar (TL) | Kullanım Gerekçesi ve Proje İle İlişkisi |
| :---: | :--- | :--- | :---: | :--- |
| 1 | `[Örn. USB-C / Harici Test Ekipmanı veya Developer Program Üyeliği]` | `[Makine-Teçhizat / Hizmet Alımı / Sarf]` | `[Tutar Girilecek veya 0 TL]` | `[Çift-kip harici ekran testi / Apple notarizasyon doğrulaması vb.]` |
| 2 | `[Örn. Deney Katılımcı Kırtasiye / Basılı Form ve Veri Toplama Gideri]` | `[Sarf Malzeme / Diğer]` | `[Tutar Girilecek veya 0 TL]` | `[N>=24 HCI kullanıcılık SUS & NASA-TLX deney oturumları]` |
| **TOPLAM** | | | **`[Toplam Harcama TL]`** | `[Fatura/Belge Sayısı ve Kalan İade Bilgisi]` |

---

## 6. KAYNAKÇA

1. Bailey, B. P., & Iqbal, S. T. (2008). Understanding changes in mental workload during execution of goal-directed tasks and its application for interruption management. *ACM Transactions on Computer-Human Interaction (TOCHI)*, 14(4), Article 21. https://doi.org/10.1145/1314683.1314689
2. Bangor, A., Kortum, P., & Miller, J. (2009). Determining what individual SUS scores mean: Adding an adjective rating scale. *Journal of Usability Studies*, 4(3), 114–123.
3. Brooke, J. (1996). SUS: A "quick and dirty" usability scale. In P. W. Jordan, B. Thomas, I. L. McClelland, & B. Weerdmeester (Eds.), *Usability Evaluation in Industry* (pp. 189–194). Taylor & Francis. https://doi.org/10.1201/9781498710411-35
4. Cutrell, E., Czerwinski, M., & Horvitz, E. (2001). Notification, disruption, and memory: Effects of messaging interruptions on memory and performance. In *Proceedings of INTERACT 2001* (pp. 263–269). IOS Press.
5. Douglas, D. H., & Peucker, T. K. (1973). Algorithms for the reduction of the number of points required to represent a digitized line or its caricature. *Cartographica: The International Journal for Geographic Information and Geovisualization*, 10(2), 112–122. https://doi.org/10.3138/FM57-6770-U75U-7727
6. Hart, S. G., & Staveland, L. E. (1988). Development of NASA-TLX (Task Load Index): Results of empirical and theoretical research. *Advances in Psychology*, 52, 139–183. https://doi.org/10.1016/S0166-4115(08)62386-9
7. Iqbal, S. T., & Bailey, B. P. (2008). Effects of intelligent notification management on users and their tasks. In *Proceedings of CHI '08* (pp. 93–102). ACM. https://doi.org/10.1145/1357054.1357070
8. Iqbal, S. T., & Horvitz, E. (2007). Disruption and recovery of computing tasks: Field study, analysis, and directions. In *Proceedings of CHI '07* (pp. 677–686). ACM. https://doi.org/10.1145/1240624.1240686
9. Kurtenbach, G., & Buxton, W. (1993). The limits of expert performance using hierarchic marking menus. In *Proceedings of INTERACT '93 and CHI '93* (pp. 482–487). ACM. https://doi.org/10.1145/169059.169326
10. Li, Y. (2010). Protractor: A fast and accurate gesture recognizer. In *Proceedings of CHI '10* (pp. 2169–2172). ACM. https://doi.org/10.1145/1753326.1753654
11. MacKenzie, I. S. (1992). Fitts' law as a research and design tool in human-computer interaction. *Human–Computer Interaction*, 7(1), 91–139. https://doi.org/10.1207/s15327051hci0701_3
12. Mankoff, J., Dey, A. K., Hsieh, G., Kientz, J. A., Lederer, S., & Ames, M. G. (2003). Heuristic evaluation of ambient displays. In *Proceedings of CHI '03* (pp. 169–176). ACM. https://doi.org/10.1145/642611.642642
13. Matthews, T., Dey, A. K., Mankoff, J., Carter, S., & Rattenbury, T. (2004). A toolkit for managing user attention in peripheral displays. In *Proceedings of UIST '04* (pp. 247–256). ACM. https://doi.org/10.1145/1029632.1029676
14. McFarlane, D. C. (2002). Comparison of four primary methods for coordinating the interruption of people in human-computer interaction. *Human–Computer Interaction*, 17(1), 63–139. https://doi.org/10.1207/S15327051HCI1701_2
15. Vatavu, R.-D., Anthony, L., & Wobbrock, J. O. (2012). Gestures as point clouds: A `$P` recognizer for user interface prototypes. In *Proceedings of ICMI '12* (pp. 273–280). ACM. https://doi.org/10.1145/2388676.2388732
16. Wobbrock, J. O., Wilson, A. D., & Li, Y. (2007). Gestures without libraries, toolkits or training: A `$1` recognizer for user interface prototypes. In *Proceedings of UIST '07* (pp. 159–168). ACM. https://doi.org/10.1145/1294211.1294238
