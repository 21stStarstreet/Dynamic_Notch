# DynamicNotch Optimizasyon ve İyileştirme Yol Haritası

**Hedef Sürüm Tabanı:** DynamicNotch `v1.9.10` (`macOS 14.0+`, Swift 5.9)  
**Kod Tabanı Ölçeği:** 139 Swift dosyası · 57.967 satır kod (LOC) · ~21,2 MB `.app` paketi  
**Amaç:** Uygulamanın arka plan CPU/enerji tüketimini, SwiftUI/GPU/VRAM yükünü, RAM kullanımını, çökme/kilitlenme (deadlock & data race) risklerini ve mimari teknik borcunu faz bazlı, ölçülebilir ve güvenli adımlarla ortadan kaldırmak.

---

## 1. Yönetici Özeti ve Mevcut Durum (Baseline)

Yapılan statik kod ve yaşam döngüsü denetimi sonucunda tespit edilen ana darboğazlar dört temel eksende toplanmaktadır:

1. **Arka Plan Enerji ve Subprocess Fırtınası:** Uygulama **tamamen boştayken** (müzik, indirme, zamanlayıcı, ekran kaydı veya hotspot aktif değilken) dahi saniyede **~27,6 timer uyandırması (~99.000+ wakeup/saat)** üretmektedir. Buna ek olarak Konum izni kapalıyken veya Ethernet'te saatte **2.400'e kadar** `ipconfig`/`networksetup` alt süreci + **1.200** yeni `CWWiFiClient` XPC oturumu açılmakta; 7/24 çalışan bir `/usr/bin/log stream --level debug` alt süreci yaşamakta; Spotify/Apple Music sadece açıkken saatte **900–1.800 `NSAppleScript`** derlemesi yapılmaktadır.
2. **Kritik Kararlılık, Deadlock ve Thread-Safety Riskleri:** `ScreenRecordingObserver` içinde `/usr/sbin/lsof` boru (pipe) okumadan `waitUntilExit()` çağrılması kalıcı kilitlenme (deadlock) ve GCD thread havuzu tükenmesi riski taşımaktadır. `VisionOCRService` çift `continuation.resume` çökme riskine; `MediaObserver`, `DownloadObserver`, `CalendarManager` ve `KeyboardBrightnessObserver` doğrudan Swift bellek bozulması (`EXC_BAD_ACCESS`) riski doğuran data race'lere; `NSAppleScript` çağrıları eşzamanlı çoklu thread erişimine; `HotspotManager` korumalı olmayan KVC (`SIGABRT`) çağrılarına sahiptir.
3. **SwiftUI Yeniden Çizim Fırtınaları ve GPU/Metal İsrafı:** 36 `@Published` özellikli monolitik `NotchViewModel` tüm kök view'larda gözlemlenmektedir. `NotchContainerView` hem compact kanatları hem de tam genişletilmiş içeriği (`NotchContentRouter`) aynı anda mount edip sadece `.opacity(0.0)` ile gizlediği için arka planda görünmez **30–60 FPS `TimelineView`** döngüleri çalışmaktadır. Global `.mouseMoved` üzerinde her pikselde ağır geometri/kilit/`UserDefaults` sorguları, Control Center'da `.drawingGroup()` ile 10–25+ offscreen Metal texture ve kırpılan `.shadow()` katmanları kare hızını düşürmektedir.
4. **RAM, Disk Sızıntısı ve Paket Şişkinliği:** `ClipboardObserver` 8 adet tam çözünürlüklü Retina `NSImage` tutarak 150–400 MB RAM tüketmektedir. `$TMPDIR` altına yazılan pano/ekran görüntüsü/OCR geçici dosyaları hiç silinmemektedir. `AirPods_Pro_1_Official.mov` ve `AirPods_Pro_2_Official.mov` (her biri 4,8 MB = 9,6 MB) SHA-256 bazında **birebir aynı** dosyadır; Release binary (`9,7 MB`) strip edilmemektedir.

### Boşta Çalışan Timer ve Arka Plan Görev Envanteri

| Gözlemci / Yönetici | Konum | Boşta Aralık | Aktif Aralık | Kuyruk / QoS | Display Sleep'te Durur mu? | Ekran Kilidinde Durur mu? | Ayarlar Toggle'ı Durdurur mu? |
|---|---|---|---|---|---|---|---|
| `BrightnessObserver` | `DynamicNotch/Observers/BrightnessObserver.swift:148-155` | **100 ms (10 Hz)** | 100 ms | `workerQueue` (`.userInteractive`) | Evet (`:106`) | **Hayır** | **Hayır** |
| `KeyboardBrightnessObserver` | `DynamicNotch/Observers/KeyboardBrightnessObserver.swift:230-236` | **100 ms (10 Hz)** | 100 ms | `workerQueue` (`.userInteractive`) | Evet (`:195`) | **Hayır** | **Hayır** |
| `ClipboardObserver` | `DynamicNotch/Observers/ClipboardObserver.swift:156-162` | **500 ms (2 Hz)** | 500 ms | **`.main`** | Evet (`:142`) | **Hayır** | **Hayır** |
| `ScreenshotObserver` (Pano) | `DynamicNotch/Observers/ScreenshotObserver.swift:498-504` | **500 ms (2 Hz)** | 500 ms | **`.main`** (Çift pano polling) | Evet (`:373`) | **Hayır** | **Hayır** |
| `ScreenshotObserver` (Dosya) | `DynamicNotch/Observers/ScreenshotObserver.swift:481-495` | **1,0 sn (1 Hz)** | 1,0 sn | `processingQueue` (`.userInitiated`) | Evet (`:373`) | **Hayır** | **Hayır** |
| `MediaObserver` | `DynamicNotch/Observers/MediaObserver.swift:283-307` | **1,0 sn (1 Hz)** | 1,0 sn | **`.main`** -> worker/global | **Hayır** | **Hayır** | **Hayır** |
| `ScreenRecordingObserver` | `DynamicNotch/Observers/ScreenRecordingObserver.swift:126-135` | **2,0 sn (0,5 Hz)** | 1,0 sn | **`.main`** -> `.global(.utility)` | Evet (`:103`) | **Hayır** | **Hayır** |
| `HotspotManager` | `DynamicNotch/Features/Hotspot/HotspotManager.swift:74-80` | **3,0 sn (0,33 Hz)** | 3,0 sn | **`.main`** -> `hotspotQueue` | Evet (`:56`) | **Hayır** | **Hayır** |
| `LockScreenObserver` | `DynamicNotch/Observers/LockScreenObserver.swift:124-153` | **4,0 sn (0,25 Hz)** | 4,0 sn | **`.main`** -> `.global(.utility)` | Evet (`:108`) | **Hayır** | **Hayır** |
| `ClockTimerMonitor` (Prefs) | `DynamicNotch/Features/Timer/Services/ClockTimerMonitor.swift:272-292` | **5,0 sn (0,2 Hz)** | 1,0 sn | `queue` (`.userInitiated`) | **Hayır** | **Hayır** | **Hayır** |
| `ClockTimerMonitor` (Log) | `DynamicNotch/Features/Timer/Services/ClockTimerMonitor.swift:302-396` | **7/24 alt süreç** | **7/24 alt süreç** | `/usr/bin/log stream --level debug` | **Hayır** | **Hayır** | **Hayır** |
| `CalendarManager` | `DynamicNotch/Features/Calendar/CalendarManager.swift:157-165` | **15,0 sn (0,067 Hz)** | 15,0 sn | **`.main`** | **Hayır** | **Hayır** | **Hayır** |
| `DownloadObserver` | `DynamicNotch/Observers/DownloadObserver.swift:500-512` | Olay güdümlü | **500 ms (2 Hz)** | **`.main`** -> `downloadScanQueue` | **Hayır** | **Hayır** | **Hayır** |
| `NowPlayingViewModel` | `DynamicNotch/Features/NowPlaying/NowPlayingViewModel.swift:104-116` | Oynatıcı kapanırsa **1,0 sn sızar** | 1,0 sn (tolerance yok) | **`.main`** | **Hayır** | **Hayır** | **Hayır** |
| `NotchWindowController` (MC) | `DynamicNotch/Core/Window/NotchWindowController.swift:2166-2192` | **0,45 sn (~2,22 Hz)** | 0,10 sn (10 Hz) | `RunLoop.main` (`.common`) | **Hayır** | Evet (`:2181`) | **Hayır** |
| `NotchWindowController` (Watchdog) | `DynamicNotch/Core/Window/NotchWindowController.swift:1803-1880` | Kapalı | **0,28 sn (~3,57 Hz)** (tolerance yok) | `RunLoop.current` (`.common`) | **Hayır** | Kapanışta durur | N/A |
| `ClipboardHotKeyManager` (Cmd) | `DynamicNotch/Features/Clipboard/ClipboardHotKeyManager.swift:304-311` | Kapalı | **0,06 sn (16,6 Hz)** (`Cmd` basılıyken) | **`.main`** | N/A | N/A | **Hayır** |

### Fazlara Genel Bakış

| Faz | Odak Alanı | Öncelik / Risk | Görev Sayısı | Beklenen Ölçülebilir Kazanım |
|---|---|---|---|---|
| **Faz 1** | Acil Stabilite, Thread-Safety & Boşta Enerji/CPU Düşüşü | **P0 — Kritik** | 10 (`F1.1`–`F1.10`) | Deadlock/crash/data-race giderimi; boşta **~27,6 -> <1 wakeup/sn (%95+ düşüş)**; saatte 2.400 subprocess + 7/24 `log stream` eliminasyonu |
| **Faz 2** | SwiftUI Rendering, GPU/Metal & Global Mouse/Event Akıcılığı | **P1 — Yüksek** | 6 (`F2.1`–`F2.6`) | `opacity(0)` 30–60 FPS `TimelineView` eliminasyonu; 60–120 Hz `@Published` & `.mouseMoved` fırtınasının bitirilmesi; tutarlı 120 FPS arayüz |
| **Faz 3** | Yaşam Döngüsü, Bellek (RAM/VRAM), Açılış Hızı & Paket/Build | **P1–P2 — Orta-Yüksek** | 6 (`F3.1`–`F3.6`) | **150–400 MB+ RAM** ve **24–36 MB VRAM** tasarrufu; `.app` boyutunda **~%40–50 küçülme**; Ayarlar & ekran kilidi uyumu |
| **Faz 4** | Mimari Temizlik, Kod Tekrarı Giderme & Modülerleştirme | **P2 — Orta** | 5 (`F4.1`–`F4.5`) | 10 Carbon HotKey -> 1 merkez; **~2.200+ satır ölü kod** temizliği; dev dosyaların parçalanması ve hızlı derleme |

---

## 2. Faz 1 — Acil Stabilite, Thread-Safety ve Boşta Enerji/CPU Düşüşü

Bu faz, uygulamanın rastgele çökme, kilitlenme (deadlock), bellek bozulması (data race) risklerini ve arka plandaki en büyük enerji/CPU sızıntılarını ortadan kaldırmayı hedefler.

### - [x] `F1.1` `ScreenRecordingObserver` Pipe Deadlock ve `lsof` Thread Havuzu Tüketimi

- **Önem Derecesi & Kategori:** Kritik · Deadlock / CPU / Enerji
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Observers/ScreenRecordingObserver.swift:103, 121-135, 143-202, 212, 223-250, 256-292, 305-319`
- **Mevcut Sorun & Kök Neden:**
  - `checkOpenVideoFile(pid:)` (`:256-292`), `/usr/sbin/lsof -p <pid> -Fn` sürecini başlatıp önce `task.waitUntilExit()` çağırıyor (`:267`), ancak `pipe.fileHandleForReading.readDataToEndOfFile()` okumasını `waitUntilExit()` **sonrasında** yapıyor. `QuickTimePlayerX` veya `screencaptureui` çıktısı macOS'un 64 KB boru (pipe) tamponunu aştığında alt süreç yazarken bloklanır, üst süreç ise alt sürecin bitmesini bekleyerek **kalıcı pipe deadlock** durumuna düşer.
  - `checkRecordingState()` (`:143-162`) içinde **in-flight (devam eden işlem) kilidi** bulunmadığı için her 1–2 saniyede bir `DispatchQueue.global(qos: .utility)` üzerine yeni kilitlenen işler birikir; bu da 64 thread'lik GCD havuzunu tüketip yetim `lsof` süreçleri biriktirebilir.
  - Zoom, Teams, Discord, Loom, CleanShot veya Bartender gibi herhangi bir ekran izleyicisi açıkken `CGSIsScreenWatcherPresent()` (`:168`) `true` döner; tarama aralığı **1,0 sn**'ye düşer (`:158, 197`) ve her saniye `NSWorkspace.shared.runningApplications` (`:212`) + tam kernel `sysctl(KERN_PROC_ALL)` (`:223-250`) + `lsof` çalıştırılır.
  - `pkill` çağrıları (`:305-319`) stdout/stderr yönlendirmesi yapmaz.
- **Uygulanacak Teknik Çözüm:**
  1. `/usr/sbin/lsof` alt sürecini tamamen kaldırıp yerine doğrudan Darwin C API'si olan `proc_pidinfo(..., PROC_PIDLISTFDS, ...)` ve `proc_pidfdinfo(..., PROC_PIDFDVNODEPATHINFO, ...)` kullanarak süreç içi (in-process, 0 fork/exec, 0 pipe deadlock) dosya tanımlayıcısı taraması uygulamak. (Alternatif olarak herhangi bir `Process` kullanılacaksa mutlaka `readDataToEndOfFile()` işlemini `waitUntilExit()` öncesinde paralel kuyrukta boşaltmak).
  2. Tarama fonksiyonuna `isChecking` atomik/kilitli in-flight bayrağı ve belirgin bir zaman aşımı eklemek; `DispatchQueue.global(qos: .utility)` yerine tek bir seri `DispatchQueue` kullanmak.
  3. `CGSIsScreenWatcherPresent()` `true` olsa bile bilinen beyaz liste (Zoom/Discord/Meet vb.) ile gerçek kayıt sürecini (`screencaptureui`, `QuickTimePlayerX`) ayırarak 1 sn'lik tam `sysctl` taramasını sadece aktif şüpheli kayıt durumuna kısıtlamak.
  4. `pkill` alt süreçlerinin `standardOutput` ve `standardError` alanlarını `FileHandle.nullDevice` olarak atamak.
- **Riskler / Dikkat Edilecekler:** `proc_pidinfo` yalnızca aynı kullanıcının sahip olduğu süreçlerin dosya tanımlayıcılarını okuyabilir; `screencaptureui` ve `QuickTimePlayerX` kullanıcı oturumunda çalıştığı için yeterlidir, ancak erişim hatası (`<= 0`) durumlarında sessiz fallback sağlanmalıdır.
- **Doğrulama Kriteri:** `pgrep -fl lsof` komutu DynamicNotch çalışırken 0 sonuç vermeli; Zoom/QuickTime açıkken 10 dakikalık testte GCD thread sayısı stabil kalmalı ve `ScreenRecordingObserver` CPU kullanımı <%0,1 olmalıdır.

---

### - [x] `F1.2` `HotspotManager` + `NetworkObserver` Subprocess Fırtınası ve KVC Çökme Riski

- **Önem Derecesi & Kategori:** Kritik · Pil / CPU / Çökme Riski (`SIGABRT`)
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/Hotspot/HotspotManager.swift:48, 56, 74-80, 131-199, 247-352`
  - `DynamicNotch/Observers/NetworkObserver.swift:104-106, 148-156, 177, 185-209, 247-397, 401-458`
- **Mevcut Sorun & Kök Neden:**
  - `HotspotManager` açılışta (`:48`) kalıcı 3,0 sn'lik polling timer başlatıyor (`:74`). Konum izni verilmediğinde (macOS 14/15/26 varsayılanı) veya Wi-Fi kapalı/Ethernet bağlıyken `iface.ssid()` (`:131`) ve `lastNetworkJoined` (`:135`) `nil`/`"<redacted>"` döner.
  - Bunun üzerine `:144` `NetworkObserver.queryCurrentSSID()` metodunu çağırır. Bu metot her 3 saniyede: (1) yeni bir `CWWiFiClient()` (`NetworkObserver.swift:250` — yeni `airportd` XPC bağlantısı), (2) `SCDynamicStoreCopyValue` (`:329`), (3) `/usr/sbin/ipconfig getsummary` (`:346-373`) ve (4) `/usr/sbin/networksetup -getairportnetwork` (`:375-397`) süreçlerini `waitUntilExit()` ile çalıştırır. Sonuç: **boştayken saatte 2.400 subprocess + 1.200 `CWWiFiClient` XPC oturumu**.
  - Bağlıyken `resolveDeviceBattery` (`HotspotManager.swift:328-352`) tether bilgisini ikinci kez sorgular ve her 3 sn'de `IOBluetoothDevice.pairedDevices()` listesini tarar.
  - `HotspotManager` (`:139, 264-287, 303`) private `CWTetherDevice`/`CWNetwork` nesneleri üzerinde `"batteryLife"`, `"batteryPercent"`, `"batteryPercentage"`, `"batteryLevel"`, `"battery"` anahtarları için `responds(to:)` kontrolü yapmadan `value(forKey:)` çağırır; bu da anahtar yoksa yakalanamayan `NSUndefinedKeyException` (`SIGABRT`) fırlatır.
  - `NetworkObserver.init()` (`:105-106`) `requestWhenInUseAuthorization()` ve `requestAlwaysAuthorization()` çağrılarını peş peşe yapar; `didBecomeActive`, `screensDidWake`, 4× `CWEventDelegate`, `NWPathMonitor` ve `didFailWithError` birleşimsiz (uncoalesced) biçimde 6 adımlı yeniden deneme kaskadını (`:426`) tetikler.
- **Uygulanacak Teknik Çözüm:**
  1. `HotspotManager` içindeki kalıcı 3 sn polling timer'ı kaldırıp, taramayı `NetworkObserver`'ın `NWPathMonitor` ve `CWEventDelegate` ağ değişim olaylarına bağlamak. Yalnızca aktif bir Personal Hotspot bağlantısı tespit edildiğinde pil/RSSI güncellemesi için düşük frekanslı (ör. 30–60 sn) veya ağ değişimi tabanlı okuma yapmak.
  2. `NetworkObserver.queryCurrentSSID()` içinde her çağrıda `CWWiFiClient()` oluşturmak yerine tek paylaşılan `CWWiFiClient.shared()` kullanmak; Konum izni yoksa veya arayüz Wi-Fi değilse/bağlı değilse `ipconfig`/`networksetup` çağrılarını hiç çalıştırmamak, çalıştırıldığında ise ağ değişimi başına en az 15–30 sn cooldown/cache uygulamak.
  3. Tüm `value(forKey:)` çağrılarını önceden `let selector = NSSelectorFromString(key); guard obj.responds(to: selector)` ile korumak (mümkünse `@try/@catch` ObjC yardımcı köprüsü eklemek).
  4. `NetworkObserver` başlangıcında yalnızca uygun tek konum izni isteğini kullanmak; `refreshSSIDIfNeeded()` çağrılarını seri kuyrukta debouncing/in-flight bayrağı ile tekilleştirmek.
- **Riskler / Dikkat Edilecekler:** `CWWiFiClient` iPhone Hotspot pil yüzdesini bazen ağ adı değişmeden güncelleyebilir; bu durumda sadece aktif hotspot oturumu sırasında 30 sn aralıklı, tolerance'lı tek timer yeterli olacaktır.
- **Doğrulama Kriteri:** Boşta (Ethernet veya ev Wi-Fi'si üzerinde) `execsnoop` / Instruments ile 5 dakika boyunca 0 adet `ipconfig`/`networksetup` çağrısı gözlenmeli; hotspot simülasyonu/bağlantısında KVC çökmesi oluşmamalıdır.

---

### - [x] `F1.3` `ClockTimerMonitor` 7/24 `log stream` Süreci, Kırık `deinit` (UAF) ve `ClockTimerController` Main-Thread AX Taraması

- **Önem Derecesi & Kategori:** Kritik · Enerji / Yetim Süreç / Use-After-Free Çökme Riski
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/Timer/Services/ClockTimerMonitor.swift:77-79, 89, 109-113, 168-177, 202-221, 238-255, 272-292, 302-409, 886-921, 1002-1049, 1073-1111`
  - `DynamicNotch/Observers/TimerObserver.swift:56, 93`
  - `DynamicNotch/Features/Timer/Services/ClockTimerController.swift:16, 122-169`
- **Mevcut Sorun & Kök Neden:**
  - `startLogStream()` (`:302-351`) açılışta 7/24 `/usr/bin/log stream --style ndjson --predicate 'subsystem == "com.apple.mobiletimer.logging"' --level debug` alt süreci başlatır; `logd` sürekli debug filtrelemesi yapar (~15–30 MB RSS). Süreç kapanırsa `scheduleLogRestart()` (`:370-396`) backoff ve üst limit olmadan **her 2 saniyede bir sonsuza dek** yeniden başlatır.
  - `process.standardError = Pipe()` (`:321`) hiç okunmaz (64 KB stderr dolarsa deadlock), `readabilityHandler` EOF'ta (`data.isEmpty`, `:323-325`) handler'ı `nil` yapmadığı için `%100 CPU` busy-spin riski doğurur. `logBuffer.removeSubrange` (`:398-409`) üst sınır olmadan O(k·n) kaydırma yapar.
  - `deinit` (`:77-79`) `stopMonitoring()` çağırır (`:109-113`), o da `queue.async { [weak self] in self?.teardown(...) }` çalıştırır. `deinit` sırasında `weak self` zaten `nil` olduğu için `teardown()` **hiç çalışmaz**: `/usr/bin/log stream` yetim kalır, `fileDescriptor` sızar ve 5 adet `CFNotificationCenterGetDarwinNotifyCenter()` observer'ı (`:238-255`) `Unmanaged.passUnretained(self)` ile **use-after-free** çökme riski bırakır.
  - Üzerine ek olarak `CFPreferences` polling (`:272-292`, 5 sn boşta / 1 sn aktif) ve log kapandığında başlayan ama log geri gelse bile hiç durdurulmayan (`stopAccessibilityFallback()` ölü kod) `accessibilityTicker` (`:377, 388, 1012-1049`) `trackedTimerID == nil` iken dahi her 5 sn'de sistem menü çubuğunda AX ağacı tarar.
  - `fileMonitor` (`:168-177`) dosya tanımlayıcısını `setCancelHandler` yerine senkron kapatır ve `cfprefsd` atomik plist değişiminde (`.delete`/`.revoke`) yeniden açmaz.
  - `ClockTimerController` (`:16, 122-169`) `@MainActor` üzerinde `waitForButton` ile 20 defaya kadar senkron özyinelemeli `AXUIElement` IPC ağacı taraması yapar.
- **Uygulanacak Teknik Çözüm:**
  1. Sürekli `/usr/bin/log stream --level debug` sürecini kaldırıp yalnızca Darwin bildirimleri + `.delete`/`.revoke` destekli dosya/klasör (`~/Library/Preferences`) VNODE izleyicisine geçmek (eğer `log stream` yine de gerekiyorsa sadece `Clock.app` çalışırken veya aktif zamanlayıcı varken tembel/lazy başlatmak, backoff + maks deneme sınırı koymak, stderr'i `FileHandle.nullDevice` yapmak, EOF'ta `readabilityHandler = nil` atamak ve `logBuffer`'ı maks 64 KB ile sınırlamak).
  2. `deinit` içinde doğrudan senkron `teardown` çağırıp (veya dışarıdan yaşam döngüsü kapatma ile) `process.terminate()`, Darwin observer kaldırma ve `fileMonitor?.cancel()` işlemlerini garantilemek; `close(fd)` çağrısını `fileMonitor.setCancelHandler` içine taşımak.
  3. Kullanılmayan 5 sn'lik `CFPreferences` polling'i event-driven okuma ile değiştirmek ve `accessibilityTicker` için düzgün start/stop yaşam döngüsü + `trackedTimerID == nil` erken dönüşü + `leeway` eklemek.
  4. `ClockTimerController` içindeki `findButton` AX taramalarını `@MainActor` dışındaki seri bir yardımcı kuyruğa taşımak.
- **Riskler / Dikkat Edilecekler:** macOS sürümleri arasında `com.apple.mobiletimerd` plist yazma gecikmesi olabileceği için Darwin bildirimi sonrası 100–200 ms debounce ile `CFPreferences` okuması doğruluk sağlar.
- **Doğrulama Kriteri:** `pgrep -fl "log stream"` boşta 0 sonuç vermeli; `ClockTimerMonitor` örneği yok edildiğinde Darwin bildirimleri veya FD sızıntısı olmamalıdır.

---

### - [x] `F1.4` `BluetoothObserver` 3.000–6.000+ Kernel `IOService` Taraması ve Token Sızıntısı

- **Önem Derecesi & Kategori:** Kritik · CPU / Çökme & Bellek Sızıntısı
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Observers/BluetoothObserver.swift:56-84, 125-128, 146-175, 177-195, 240-261, 322-427`
  - `DynamicNotch/Features/ControlCenter/ControlModuleTileView.swift:2355, 2374`
  - `DynamicNotch/UI/Components/NotchContainer.swift:1221`
  - `DynamicNotch/Core/Notch/NotchContentRouter.swift:60, 66`
- **Mevcut Sorun & Kök Neden:**
  - `fetchBatteryPercentageFromIOKit` (`:371`) `["AppleDeviceManagementHIDEventService", "IOHIDEventService", "IOService"]` listesini tarar. `IOServiceMatching("IOService")` tüm macOS kernel IORegistry düğümlerini (tipik 2.500–6.000+ nesne) döndürür, hepsinde `IORegistryEntryCreateCFProperties` ile kullanıcı alanına sözlük kopyalar ve ilk eşleşmede bile (`foundPct != nil`, `:390`) döngüyü `break` etmez.
  - Pil bilgisi dönmeyen sıradan Bluetooth cihazı bağlandığında `deviceDidConnect` 500 ms içinde bunu **4 kez** çalıştırır (`resolveBatteryPercentage` `:148` + `resolveDetailedBattery` `:149 -> :334` + 500 ms sonra tekrar ikisi `:164-165`).
  - Daha kötüsü: SwiftUI `body` (`ControlModuleTileView`, `NotchContainer`, `NotchContentRouter`) doğrudan `bluetoothObserver.batteryPercentage(for: name)` (`:56-62`) çağırır. Negatif sonuç cache'i olmadığı için pili raporlanmayan bir kulaklık/hoparlör bağlıyken **her SwiftUI redraw** (hover, ses slider sürükleme, animasyon karesi) yeni bir 3.000+ düğümlü kernel `IOService` taraması + `/Library/Preferences/com.apple.Bluetooth.plist` okuması başlatır.
  - Ayrıca `device.register(forDisconnectNotification:selector:)` (`:125`) dönüş token'ı saklanmadığı için `unregister()` hiç çağrılmaz ve `isAudioDevice`/`isPeripheralDevice` senkron SDP sorgularını (`getServiceRecord(for:)`) ana thread'de yapar.
- **Uygulanacak Teknik Çözüm:**
  1. `serviceNames` listesinden `"IOService"` genel taramasını çıkarmak (yalnızca `"AppleDeviceManagementHIDEventService"` ve `"IOHIDEventService"` yeterli); eşleşme bulunduğunda döngüden hemen `break` ile çıkmak.
  2. `resolveDetailedBattery` ve `resolveBatteryPercentage` akışlarını birleştirip bağlantı başına 4 taramayı 1–2 taramaya indirmek.
  3. Negatif sonuçlar için cihaz adı/adresi bazında TTL'li (ör. 30–60 sn) önbellek tutmak; SwiftUI `body` içinden doğrudan IOKit taraması tetiklenmesini kesip salt önbellekten (`@Published` dictionary) okuma yapmak.
  4. `IOBluetoothUserNotification` nesnelerini bir sözlükte tutup `deviceDidDisconnect` ve `deinit` içinde `.unregister()` çağırmak; `getServiceRecord` SDP sorgularını arka plan kuyruğuna almak.
- **Riskler / Dikkat Edilecekler:** Bazı üçüncü parti cihazlar bağlandıktan ~1–2 sn sonra pil raporlamaya başlayabilir; bu nedenle yalnızca bağlantı olayında gecikmeli tek bir yenileme ve bağlantısızlık için 30 sn TTL güvenli denge sağlar.
- **Doğrulama Kriteri:** Pili olmayan bir Bluetooth hoparlör/klavye bağlıyken ses slider'ı sürüklendiğinde Instruments *Time Profiler*'da `IORegistryEntryCreateCFProperties` çağrısı %0 görünmelidir.

---

### - [x] `F1.5` `BrightnessObserver` ve `KeyboardBrightnessObserver` 20 Hz `.userInteractive` Polling & Data Race

- **Önem Derecesi & Kategori:** Kritik · Pil / Enerji / Data Race
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Observers/BrightnessObserver.swift:32, 36, 53-65, 83, 106, 148-155, 184`
  - `DynamicNotch/Observers/KeyboardBrightnessObserver.swift:45, 73-91, 144-184, 195, 230-236, 259-275, 305-340`
- **Mevcut Sorun & Kök Neden:**
  - Her iki gözlemci de ekran uyanık olduğu sürece `.userInteractive` kuyruklarda 100 ms aralıklı (her biri 10 Hz, toplam **20 Hz = 72.000 wakeup/saat**) timer çalıştırır (`DisplayServicesGetBrightness` WindowServer IPC + `KeyboardBrightnessClient.brightnessForKeyboard:` CoreBrightness XPC). Apple Silicon'da sürekli `.userInteractive` uyanmaları P-core kullanımını artırır ve App Nap / derin uyku verimini düşürür.
  - `KeyboardBrightnessObserver.setBrightness` (`:153-156`) `lastManualChangeTime` ve `lastReportedBrightness` alanlarını `.main` üzerinde yazarken `pollBrightnessOnWorker` (`:259-275`) bunları `workerQueue` üzerinde okuyup yazar (doğrudan data race). Ayrıca `setBrightness`/`stepUp`/`stepDown` (`:154, 175, 182`) private CoreBrightness `clientInstance` üzerinde `.main`'den senkron XPC yapar ve slider sürüklerken **her pikselde** `NSHapticFeedbackManager` tetikler (`:166`).
  - İki sınıf da `deinit` içinde timer'ı `workerQueue` dışından iptal eder, `dlopen` handle'ını sızdırır (`BrightnessObserver.swift:36`, `KeyboardBrightnessObserver.swift:73`) ve ekran kilidi/Ayarlar toggle'ında durmaz.
- **Uygulanacak Teknik Çözüm:**
  1. `BrightnessObserver`: Sabit 100 ms polling yerine `DisplayServicesRegisterForBrightnessChangeNotifications` (mevcutsa push callback) + medya/parlaklık tuşu veya Control Center slider etkileşimi algılandığında kısa süreli (ör. 2–3 sn pencereli) uyarlanabilir burst polling modeline geçmek.
  2. `KeyboardBrightnessObserver`: Mevcut `.systemDefined` klavye olay dinleyicileri (`:305-340`) ve `KeyboardBrightnessClient` bildirim kaydı (`registerNotificationForKeys:keyboardID:block:`) ile olay güdümlü hale getirmek; sürekli 100 ms XPC sorgusunu kaldırmak.
  3. `lastManualChangeTime`, `lastReportedBrightness` ve `clientInstance` erişimlerini tek `workerQueue` içinde izole etmek; haptic geri bildirimi adım eşiği (step threshold) / ~40 ms throttle ile sınırlamak; `deinit` içinde `workerQueue.sync` ile timer'ı güvenle iptal etmek.
- **Riskler / Dikkat Edilecekler:** macOS Control Center üzerinden yapılan ekran parlaklığı değişimlerinde push callback'in her donanımda (harici monitör DDC/CI vs. dahili ekran) çalışıp çalışmadığı test edilmeli; harici/fallback durumlar için yalnızca pencere odağı veya düşük frekanslı fallback düşünülmelidir.
- **Doğrulama Kriteri:** Boşta 1 dakikalık Instruments *System Trace* ölçümünde `BrightnessObserver` ve `KeyboardBrightnessObserver` timer uyanma sayısı 0 olmalı; donanım parlaklık tuşları ve Control Center slider'ı anında HUD göstermeye devam etmelidir.

---

### - [x] `F1.6` `MediaObserver`, `NowPlayingViewModel`, `LyricsService` ve `MediaFavoritesManager` Optimizasyonu

- **Önem Derecesi & Kategori:** Kritik · Pil / CPU / Data Race / Bellek
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Observers/MediaObserver.swift:45, 66-76, 108-117, 188, 191-206, 236-307, 330-548, 584-589, 695, 852-936, 978-1073, 1098-1429, 1621-1886, 1948-2134, 2218-2225`
  - `DynamicNotch/Core/Notch/NotchState.swift:71, 90` · `DynamicNotch/Utilities/Extensions/NSImage+Extensions.swift:13-77`
  - `DynamicNotch/Features/NowPlaying/NowPlayingViewModel.swift:21-25, 48-119, 144-174`
  - `DynamicNotch/Features/NowPlaying/LyricsService.swift:15-20, 58-113, 238, 339`
  - `DynamicNotch/Features/NowPlaying/MediaFavoritesManager.swift:38-39, 71, 89, 151-168`
- **Mevcut Sorun & Kök Neden:**
  - **Boşta ve uykuda çalışan 1 Hz timer + sürekli AppleScript:** `mediaRemoteSyncTimer` (`:283-307`) ekran uykusunda bile durmaz. Boştayken her 2 sn'de 3 zincirli MediaRemote IPC'si çalıştırır (push bildirimleri zaten kayıtlı olmasına rağmen); Spotify veya Music sadece açıkken (duraklatılmış/durmuş olsa dahi) her 4 sn'de (`:294-297 -> :1098-1112`), çalarken her 2 sn'de (`:1114-1192`) `NSAppleScript` derleyip çalıştırır (**saatte 900–1.800 derleme**). `isYouTubeDetectionEnabled` açıkken 4 sn'de bir 5 tarayıcıya AppleScript + JavaScript enjekte eder (`:1621-1770`).
  - **Her saniye boşa yapılan ağır görsel/regex işi:** Oynatma sırasında her 1,0 sn'de `shouldPublishTrackUpdate` (`:516`) değişmemiş parçayı elemeden önce: tam kapak `Data` byte karşılaştırması (`:117`), `NowPlayingInfo.init` içinde `artwork.dominantAccentColor()` (16×16 CGContext çizimi, `NotchState.swift:71`, `NSImage+Extensions.swift:13-77`) ve `MediaFavoritesManager.isFavorited` (her saniye 2+1 regex derlemesi + `queue.sync`, `MediaFavoritesManager.swift:38-39, 89`) çalışır. Ayrıca `MediaObserver` DistributedNotification handler'ları `dominantAccentColor()` çağrısını doğrudan `.main` üzerinde yapar (`:1010, 1073, 1338, 1411`).
  - **Çoklu Thread Data Race'leri (`@unchecked Sendable`):** `@Published currentTrack` `.main`'de yazılırken `mediaWorkerQueue` ve `.global(.utility)`'den kilitsiz okunur (`:330, 302` vd.). `youtubeDurationCache` (`:70`, sınırsız boyutlu) `.main` ve `.global(.utility)`'den kilitsiz mutasyona uğrar (`EXC_BAD_ACCESS` riski). `lastActiveApp`, `lastKnownYouTubeURL`/`Title` 3 farklı thread'de senkronizasyonsuzdur. `generateYouTubeArtwork` (`:889-936`) arka planda thread-safe olmayan `NSImage.lockFocus()` kullanır.
  - **YouTube HTML & `DispatchSemaphore` & `deinit`:** `fetchYouTubeDuration` (`:852-887`) tüm YouTube watch HTML'ini (~500 KB–1 MB) indirir; canlı yayınlarda (`duration == 0`) her 4 sn'de yeniden indirir. `:1879-1881` global kuyrukta `DispatchSemaphore` bloklar. `deinit` (`:191-206`) `MRMediaRemoteUnregisterForNowPlayingNotifications` çağırmadan `dlclose` yapar.
  - **`NowPlayingViewModel` + `LyricsService` + `MediaFavoritesManager`:** `tickTimer` (`NowPlayingViewModel.swift:104`) zero-tolerance ile sürekli çalışır ve `currentTrack = nil` olduğunda sızar (`MediaObserver.swift:1220, 1239, 1779`). `sync(with:)` şarkı sözü çekmecesi kapalıyken bile her parçada `LyricsService.fetchLyrics` üzerinden 4 adede kadar HTTP isteği atar; `CachedLyrics` (`LyricsService.swift:15-20`) TTL tutmadığı için geçici ağ hatalarını kalıcı önbelleğe alır ve her seferinde 14 regex derler (`:238, 339`). `MediaFavoritesManager.setFavorite` (`:151-168`) `@MainActor`'da tüm seti `UserDefaults`'a senkron yazar.
- **Uygulanacak Teknik Çözüm:**
  1. `mediaRemoteSyncTimer` boşta iken durdurulmalı (yalnızca aktif oynatma sırasında veya `DistributedNotificationCenter`/MediaRemote push eksikliğinde çalışmalı); `NSWorkspace.screensDidSleepNotification` dinleyerek uykuda durdurulmalı. Spotify/Music için idle 4 sn AppleScript polling kaldırılıp push `DistributedNotificationCenter` olaylarına güvenilmeli.
  2. `currentTrack` özeti (title/artist/album/app/artwork hash) değişmeden `NowPlayingInfo`, `dominantAccentColor()` ve `isFavorited` hesaplanmamalı; `dominantAccentColor()` hesabı yalnızca yeni kapak geldiğinde arka plan kuyruğunda yapılıp sonucu önbelleğe alınmalı.
  3. Tüm paylaşılan durum (`youtubeDurationCache`, `lastActiveApp`, `lastKnownYouTubeURL`/`Title`, `currentTrack` snapshot) serial `stateQueue` veya `OSAllocatedUnfairLock` / Actor ile korunmalı; `youtubeDurationCache` maks 50 kayıtla sınırlandırılmalı ve `duration == 0` canlı yayınlar negatif/0 olarak işaretlenip 4 sn'de bir tekrar HTML çekilmesi önlenmeli.
  4. `generateYouTubeArtwork` CoreGraphics `CGContext` ile yeniden yazılmalı; `DispatchSemaphore` yerine `async/await` kullanılmalı; `deinit`'te MediaRemote kaydı silinip callback'ler boşaltılmalı.
  5. `NowPlayingViewModel.tickTimer` (`tolerance: 0.2`) yalnızca `isPlaying && hasTrack && isVisible` iken çalışmalı (`currentTrack == nil` olunca iptal edilmeli); `LyricsService` çekmece açıldığında (lazy) tetiklenmeli, statik regex'ler `static let` olmalı ve negatif cache'e 60 sn TTL eklenmeli. `MediaFavoritesManager` regex'leri `static let` yapılmalı ve `UserDefaults` yazımı arka plan seri kuyruğuna alınmalıdır.
- **Riskler / Dikkat Edilecekler:** Bazı tarayıcı/MediaRemote player'ları `elapsedTime` güncellemesini push etmeyebilir; bu nedenle çalarken `NowPlayingViewModel` kendi zamanlayıcısı veya sadece aktif oynatma varken daha gevşek sync kullanabilir.
- **Doğrulama Kriteri:** Müzik durmuşken (Spotify arka planda açık) 5 dakika boyunca 0 AppleScript çalıştırılmalı; TSan (Thread Sanitizer) açıkken parça değiştirme/hızlı ileri sarma testinde 0 data race raporu çıkmalıdır.

---

### - [x] `F1.7` `DownloadObserver` `Dictionary` Data Race ve 0,5 sn'lik 50 ms SQLite Kilit Fırtınası

- **Önem Derecesi & Kategori:** Yüksek–Kritik · Data Race (`EXC_BAD_ACCESS`) / Disk & SQLite Stalls
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Observers/DownloadObserver.swift:38-47, 63-98, 157-177, 220-231, 238-347, 394-403, 417-482, 500-512`
- **Mevcut Sorun & Kök Neden:**
  - `speedTracker`, `knownTotalBytes` ve `fileStartDates` sözlükleri `downloadScanQueue` üzerinde okunup mutasyona uğrarken (`:73-98, 220-222, 313, 417, 434, 464, 482`), son indirme bittiğinde `updatePollingState(hasActiveDownloads: false)` bunları **`DispatchQueue.main` üzerinde** `.removeAll()` ile temizler (`:227 -> :231 -> :508-511`). Aynı anda VNODE veya Spotlight taraması çalışırsa Swift `Dictionary` bellek bozulması (`EXC_BAD_ACCESS`) oluşur.
  - Bilinmeyen boyutlu indirmelerde (`total_bytes <= 0`, ör. Firefox `.part` veya bazı `.crdownload` dosyaları) `knownTotalBytes[path]` `0` kalır; bu yüzden **her 0,5 sn'lik poll tick'inde** `queryChromiumTotalBytes` (`:277-325`) diskteki 9 tarayıcı `Application Support` dizinini önbelleksiz yeniden tarar (`:238-275`) ve her Chromium `History` SQLite veritabanını `sqlite3_busy_timeout(db, 50)` ile açarak saniyede iki kez 50 ms'ye kadar kilit bekler. Safari bilinmeyen boyutlu indirmeleri de her 0,5 sn'de `~/Library/Safari/Downloads.plist` dosyasını baştan deserialize eder (`:327-347, 395`).
  - VNODE izleyicisi (`:169-177`), `NSMetadataQuery` (`:157`) ve 0,5 sn timer (`:500`) birleşim (coalescing) olmadan paralel `contentsOfDirectory` taramaları kuyruklar; büyük zip açılırken yüzlerce tarama birikir. `observedPeakBytes` (`:38`) ölü durumdur; `deinit` (`:63-67`) `NotificationCenter` kaldırmaz ve `NSMetadataQuery`'yi main olmayan thread'den durdurabilir.
- **Uygulanacak Teknik Çözüm:**
  1. `speedTracker`, `knownTotalBytes` ve `fileStartDates` temizleme/okuma/yazma işlemlerinin tamamını yalnızca `downloadScanQueue` içine almak.
  2. Tarayıcı `History` DB yollarını önbelleğe alıp değişim/kilit varsa tekrar sorgulamayı üstel backoff (ör. 2 sn -> 5 sn -> 15 sn) ile kısıtlamak; Firefox `.part` gibi Chromium DB'sinde asla bulunmayacak uzantılar için Chromium SQLite sorgusunu tamamen atlamak; Safari `Downloads.plist` okumasını dosya `mtime` kontrolü ile kapılamak.
  3. `downloadScanQueue` üzerinde `isScanPending` / debounce bayrağı ile art arda gelen VNODE/Spotlight taramalarını tekilleştirmek.
  4. Ölü `observedPeakBytes` alanını silmek, `deinit`'te `NotificationCenter.default.removeObserver(self)` eklemek ve `NSMetadataQuery.stop()` çağrısını `@MainActor` / `.main` üzerinde güvenceye almak.
- **Riskler / Dikkat Edilecekler:** `Downloads.plist` dosya modifikasyon zamanı (mtime) kontrolü nanosaniye hassasiyetinde `NSDate` karşılaştırması yapmalıdır ki hızlı ardışık güncellemeler kaçırılmasın.
- **Doğrulama Kriteri:** İndirme sırasında TSan altında 0 race hatası; Firefox veya bilinmeyen boyutlu indirme sürerken Chromium SQLite açma çağrılarının saniyede 2 yerine en fazla 15 sn'de 1 veya 0'a düşmesi.

---

### - [x] `F1.8` `VisionOCRService` Çökme Riski, Merkezi Seri `NSAppleScript` Yürütücüsü ve `SpotifyAPIService` Güvenliği

- **Önem Derecesi & Kategori:** Kritik · Çökme Riski / Thread-Safety / Güvenlik
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/Screenshot/ScreenshotAlertView.swift:229-231, 491-528` · `DynamicNotch/Observers/ScreenshotObserver.swift:671`
  - `DynamicNotch/Features/NowPlaying/SpotifyAPIService.swift:18, 61-63, 104-105, 144-148, 202-240, 379-428, 523, 537-597, 735, 756-801`
  - `NSAppleScript` kullanan tüm yerler: `MediaObserver.swift:545, 1453, 2120, 2219, 2261`, `ControlCenterManager.swift:762-776`, `NotchWindowController.swift:563-576`, `NotesService.swift:61-88`, `RemindersService.swift:179-233`
- **Mevcut Sorun & Kök Neden:**
  - **`VisionOCRService` Çökmesi (`ScreenshotAlertView.swift:491-528`):** `withCheckedContinuation` bloğu içinde hem `VNRecognizeTextRequest` completion handler'ı (`:507, 513`) hem de `catch` bloğu (`:524`) `continuation.resume(...)` çağırır. Vision completion callback'i hatayla çağırıp ardından `perform` fırlatırsa `resume` iki kez çalışır -> **fatal `SWIFT TASK CONTINUATION MISUSE` çökmesi**. Ayrıca `VNImageRequestHandler.perform` Swift cooperative thread pool üzerinde çalışır, gereksiz TIFF->CIImage dönüştürmesi yapar ve `:230`'da tam çözünürlüklü `item.fileURL` yerine 512px küçük resim (`item.thumbnail`) üzerinden OCR okur (`ScreenshotObserver.swift:671`).
  - **Eşzamanlı `NSAppleScript` İhlali:** Apple'ın OSA/AppleScript motoru thread-safe değildir. Buna karşın `SpotifyAPIService` (`:550` `@MainActor` üzerinde ve `:791` `.userInteractive` global kuyrukta), `MediaObserver`, `ControlCenterManager` (`:766`), `NotchWindowController` (`:570`), `NotesService` (`:81`) ve `RemindersService` (`:216`) farklı kuyruklardan eşzamanlı `NSAppleScript` çalıştırmaktadır.
  - **`SpotifyAPIService` Güvenlik ve Concurrency Hataları:**
    1. OAuth `spotify_access_token` ve `spotify_refresh_token` değerlerini Keychain yerine düz metin `UserDefaults.standard` içinde saklar (`:104-105, 144, 148`).
    2. `refreshAccessTokenIfNeeded()` (`:379-428`) single-flight korumasından yoksundur; eşzamanlı 401 istekleri çift token refresh isteği atar.
    3. `toggleFavorite` (`:756-771`) hem masaüstü `⌥⇧B` kısayolunu hem Web API `PUT/DELETE` çağrısını atarak çift toggle/desync riski yaratır.
    4. `webAuthSession` (`:63, 202-214`) tamamlandığında `nil` yapılmaz; `presentationAnchor` (`:234`) `DispatchQueue.main.sync` kullanır ve yetim `NSWindow()` üretir (`:231, 239`); `likedTracksCache` (`:61`) sınırsızdır; `cleanTrackID` (`:523`) her çağrıda `NSRegularExpression` derler.
- **Uygulanacak Teknik Çözüm:**
  1. `VisionOCRService`: Tek atomik/kilitli `hasResumed` bayrağı veya `VNRecognizeTextRequest` senkron sonuç okuması ile çift `resume` ihtimalini tamamen kaldırmak; işi `DispatchQueue.global(qos: .userInitiated)` üzerinde çalıştırmak; TIFF yerine `cgImage(forProposedRect:...)` ve tam çözünürlüklü `item.fileURL` (`CGImageSource`) kullanmak.
  2. Tüm projedeki 6 çağrı noktasını yönlendiren tek bir seri **`AppleScriptExecutor`** (dedicated serial `DispatchQueue` + opsiyonel re-entrancy koruması) oluşturmak; `@MainActor` üzerindeki bloklayıcı AppleScript'leri (`SpotifyAPIService.resolveTrackID`, `MediaObserver.openActiveMediaApp`) bu seri kuyruğa asenkron taşımak.
  3. `SpotifyAPIService` token'larını `Security.framework` (`SecItemAdd`/`SecItemCopyMatching`) Keychain'e taşımak (tek seferlik migration ile); token yenileme için tek paylaşılan `Task<String?, Never>` (single-flight) eklemek; Web API bağlıysa ekstra `⌥⇧B` simülasyonunu kapatmak; `webAuthSession = nil` temizlemek, `likedTracksCache`'i maks 500 elemanla sınırlamak, `cleanTrackID` regex'ini `static let` yapmak ve `presentationAnchor` içindeki `main.sync`/sahte `NSWindow` kalıbını düzeltmek.
- **Riskler / Dikkat Edilecekler:** Keychain geçişi mevcut kullanıcıların oturumunu düşürmemek için ilk açılışta `UserDefaults`'taki eski token'ı okuyup Keychain'e taşıyıp `UserDefaults`'tan silen tek seferlik migration içermelidir.
- **Doğrulama Kriteri:** Hata veren bozuk görselde `VisionOCRService` çökmeden `nil` dönmeli; TSan ile aynı anda Dark Mode + Not + Spotify çalıştırıldığında OSA çakışması olmamalı; `defaults read com.nutreon.dynamicnotch` çıktısında Spotify token'ı görülmemelidir.

---

### - [x] `F1.9` `CalendarManager`, `ExternalDriveManager`, `FocusObserver`, `LockScreenObserver`, `AudioDeviceManager`, `VolumeObserver` ve `BatteryObserver`

- **Önem Derecesi & Kategori:** Orta–Yüksek · Main-Thread Stalls / Concurrency / Gereksiz Polling
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/Calendar/CalendarManager.swift:55, 58, 134-139, 157-165, 194-297, 359, 403-413`
  - `DynamicNotch/Features/ExternalDrive/ExternalDriveManager.swift:32-116, 167-169, 206-227`
  - `DynamicNotch/Observers/FocusObserver.swift:40, 89-101, 123-217` & `DynamicNotch/Features/ControlCenter/ControlCenterManager.swift:462, 469`
  - `DynamicNotch/Observers/LockScreenObserver.swift:23-89, 108, 124-153`
  - `DynamicNotch/Features/AudioRoute/AudioDeviceManager.swift:40-151, 176, 203, 354, 367, 554-650`
  - `DynamicNotch/Observers/VolumeObserver.swift:122, 129, 135-139`
  - `DynamicNotch/Observers/BatteryObserver.swift:47-96`
- **Mevcut Sorun & Kök Neden:**
  - **`CalendarManager`:** `nonisolated(unsafe) eventStore` (`:55`) eşzamanlı `.global(.userInitiated)` kuyruktan çağrılır (`EKEventStore` thread-safe değildir). iCloud sync burst'lerinde `.EKEventStoreChanged` debouncing olmadan (`:134-139`) paralel sorgular başlatır. Kalıcı 15 sn'lik `.main` timer (`:157-165`) saatte 240 kez main thread'i uyandırır; `alertedEventKeys` (`:58, 359`) sınırsız büyür.
  - **`ExternalDriveManager`:** `@MainActor refreshMountedDrives()` (`:32-116`) ağ sürücülerinde (SMB/NFS/FUSE) veya uyuyan harici disklerde **2–30+ sn ana thread donmasına** yol açabilen `resourceValues` çağrısını `.main`'de yapar. `eject()` erken dönüşte (`:168`) `completion` çağırmadığı için `ejectAll()` içindeki `DispatchGroup` sızar (`:216-226`).
  - **`FocusObserver`:** Tam Disk Erişimi olmadığında `Assertions.json` okuması `.main`'de başarısız olup `com.apple.controlcenter` uygulamasına **15–30 senkron `AXUIElement` IPC** atar (`:146-206`). Ayrıca `ControlCenterManager.toggleFocusInPlace` (`:462, 469`) `false` dönüşünü yok saydığı için `FocusObserver` (`:126`) başarısız toggle sonrası UI'ı yanlış çevirebilir.
  - **`LockScreenObserver`:** Halihazırda 8 push observer (4 `DistributedNotificationCenter` + 4 `NSWorkspace`) dinlemesine rağmen her 4 sn'de `.main` üzerinde `CGSessionCopyCurrentDictionary` timer'ı çalıştırır (saatte 900 boşta uyanma, ekran kilitliyken dahi).
  - **`AudioDeviceManager` & `VolumeObserver`:** 3 CoreAudio dinleyicisi debounce olmadan `@MainActor`'da tüm cihazları **iki kez** tarar (`:72-90, 113-129`) ve switch sonrası kendi dinleyicisini tetikleyip çift çalışır. `VolumeObserver` (`:122, 129`) zaten dinlediği cihaz adını her ses tick'inde yeniden sorgular.
  - **`BatteryObserver`:** Main RunLoop'ta senkron `IOPSCopyPowerSourcesInfo()` sonrası gereksiz `DispatchQueue.main.async` atar (`:96`), kaynağı `.defaultMode`'a ekler ve `deinit` içinde `CFRunLoopSourceInvalidate` çağırmaz.
- **Uygulanacak Teknik Çözüm:**
  1. `CalendarManager`: `EKEventStore` erişimini tek seri `DispatchQueue`'da izole etmek; `.EKEventStoreChanged`'e 300 ms debounce eklemek; 15 sn timer yerine sıradaki toplantı sınırına (`leadTime` veya başlangıç/bitiş) tek seferlik (one-shot) timer kurmak; `alertedEventKeys` için geçmiş günleri budamak.
  2. `ExternalDriveManager`: Disk taramasını arka plan kuyruğuna taşımak, erken dönüşte `completion(false)` çağırmayı garantilemek.
  3. `FocusObserver`: Dosya ve AX IPC okumalarını arka plan seri kuyruğa taşıyıp Darwin/Distributed bildirimlerini 150 ms debounce ile birleştirmek; `toggleDoNotDisturbSilently()` dönüş değerine saygı duymak.
  4. `LockScreenObserver`: 4,0 sn'lik yedek polling timer'ı kaldırmak (veya yalnızca belirsiz durumlarda tek seferlik doğrulama çalıştırmak).
  5. `AudioDeviceManager` & `VolumeObserver`: CoreAudio olaylarını 100 ms debounce ile birleştirmek, `deviceIDs` taramasını tek geçişe (single pass) indirmek, `VolumeObserver` cihaz adı sorgusunu önbellekten almak.
  6. `BatteryObserver`: RunLoop kaynağını `.commonModes`'a ekleyip gereksiz `main.async`'i kaldırmak ve `deinit`'te invalidate etmek.
- **Riskler / Dikkat Edilecekler:** Uyku dönüşünde `LockScreenObserver` için `screensDidWakeNotification` anında tek seferlik `CGSessionCopyCurrentDictionary` doğrulaması korumak olası bildirim atlamalarını önler.
- **Doğrulama Kriteri:** Ağ diski (SMB) takılıyken UI donmamalı; Takvim etkinliği yokken `CalendarManager` ve `LockScreenObserver` timer wakeup'ı 0 olmalı; ses çıkış değişiminde `refreshDevices()` yalnızca 1 kez çalışmalıdır.

---

### - [x] `F1.10` Kritik Çökme, ABI Güvenliği ve Mantık Hataları Toplu Düzeltmesi

- **Önem Derecesi & Kategori:** Yüksek–Kritik · ABI UB / Race / Mantık Hatası
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/ControlCenter/ControlCenterManager.swift:715-723, 788-791, 860, 874-1061`
  - `DynamicNotch/Core/Window/NotchSizeCalculator.swift:48, 173` · `DynamicNotch/Features/SatelliteOrb/SatelliteOrbWindowController.swift:17` · `DynamicNotch/Features/SatelliteOrb/SatelliteOrbContainerView.swift:14`
  - `DynamicNotch/Observers/ClipboardObserver.swift:176-183, 449, 457, 512, 539`
  - `DynamicNotch/Features/Shelf/ShelfView.swift:35-37, 145, 233-244`
  - `DynamicNotch/Features/Clipboard/ClipboardHotKeyManager.swift:117`
  - `DynamicNotch/Features/Timer/TimerSetupView.swift:448-453, 488-522` · `DynamicNotch/Features/Timer/Services/TimerSoundPlayer.swift:41-46`
- **Mevcut Sorun & Kök Neden:**
  1. **Swift Struct ABI UB (`ControlCenterManager.swift:715-723, 788-791`):** Native Swift `struct CBBlueLightStatusData`, `UnsafeMutableRawPointer` olarak ObjC `-[CBBlueLightClient getBlueLightStatus:]` metoduna geçilir. Swift struct bellek dizilimi (layout/padding) garantisi olmadığı için rastgele okuma veya stack bozulması riski vardır.
  2. **`ShortcutsWidgetManager` Yarışları (`ControlCenterManager.swift:874-1061`):** (a) `cancelShortcut` `process.run()` öncesinde tetiklenirse `process.isRunning == false` görür, ardından global kuyrukta süreç yetim olarak başlar; (b) `runningShortcuts` execution ID yerine `name` ile tutulduğu için iptal+yeniden başlatma sonrası ilk çalıştırma bitince ikincinin aktif bayrağını siler; (c) `loadShortcutsIfNeeded(force: true)` paralel çalıştırılıp eski veriyi yeni verinin üstüne yazabilir; (d) `stderrPipe` bellekte birikip atılır, `stdoutPipe` tüm veriyi okuyup sonra 4 KB kırpar, zaman aşımı yoktur, `cancelledExecutionIDs` hiç temizlenmez.
  3. **`NSScreen.screens[0]` Çökme Riski (`NotchSizeCalculator.swift:48, 173`, `SatelliteOrbWindowController.swift:17`, `SatelliteOrbContainerView.swift:14`):** Kapak kapatma (clamshell) veya ekran yeniden yapılandırma anında `NSScreen.screens` boşalabilir; `[0]` doğrudan index-out-of-range crash üretir.
  4. **`ClipboardObserver.isInternalCopy` Kopya Yutma Bug'ı (`ClipboardObserver.swift:176-183, 512, 539`):** `copyBackToClipboard` hem `isInternalCopy = true` hem de `lastChangeCount = pasteboard.changeCount` yapar. `changeCount` eşleştiği için sonraki timer tick'leri `:176`'dan döner ve `isInternalCopy` sıfırlanmaz. Kullanıcının **bir sonraki gerçek harici kopyası** `:180-183`'e takılıp sessizce silinir. Ayrıca `:449, 457`'de dev metinleri iki kez satırlara böler.
  5. **`ShelfView` Kilitlenen Etkileşim & Sonsuz Animasyon (`ShelfView.swift:35-37, 145, 233-244`):** `.onDrag` içinde `beginControlInteraction()` çağrılır ama `endControlInteraction()` **hiç çağrılmaz** (çentik kapanma koruması takılı kalır). `.repeatForever(autoreverses: true)` (`:145`) `isHighlighted == false` olduğunda durmaz; `.onDisappear`'da scroll zone sıfırlanmaz.
  6. **Carbon `'DNCH'` Hijack Mayını (`ClipboardHotKeyManager.swift:117`):** Sadece `signature == 0x444E4348` kontrolü yapar, `hotKeyID.id == 2` kontrolü eksiktir. Aynı imzalı `QuickNote` (7), `QuickReminder` (8) ve `Scribble` (10) yalnızca `AppDelegate` kayıt sırası tesadüfüyle ezilmez.
  7. **`TimerSetupView` & `TimerSoundPlayer` (`TimerSetupView.swift:488-522`, `TimerSoundPlayer.swift:41-46`):** `ScrollWheelCatcherView.hitTest` sınır kontrolü yapmadan her zaman `self` döner ve `mouse*` olaylarını hem `super` hem `nextResponder`'a çift iletir. `AVAudioPlayer(contentsOf:)` `@MainActor`'da senkron yüklenir ve `numberOfLoops = -1` müdahale edilmezse sonsuza dek çalar.
- **Uygulanacak Teknik Çözüm:**
  1. `CBBlueLightStatusData` için sabit boyutlu güvenli `UInt8` byte tamponu veya `@frozen` C-uyumlu köprü yapısı kullanmak.
  2. `ShortcutsWidgetManager`: İptal kontrolünü `process.run()` hemen öncesi kilitlemek, `runningShortcuts`'ı `[String: Set<UUID>]` yapmak, `loadShortcuts` için jenerasyon sayacı eklemek, `stderr`'i `FileHandle.nullDevice` yapmak, 4 KB okuma limiti + timeout eklemek ve `cancelledExecutionIDs`'yi tamamlama anında silmek.
  3. Tüm `NSScreen.screens[0]` kullanımlarını `NSScreen.screens.first` + güvenli fallback boyutla değiştirmek.
  4. `ClipboardObserver`: `isInternalCopy` bayrağını kaldırıp yalnızca beklenen `expectedInternalChangeCount` değerini saklamak; ilk satır çıkarımını `components(separatedBy:)` yerine `enumerateLines` ilk iterasyonunda duracak şekilde yazmak.
  5. `ShelfView`: Sürükleme bitişi/zaman aşımı ve `.onDisappear` içinde `endControlInteraction()` + `setHoveringInteractiveScrollZone(false)` garantilemek; `.animation(isHighlighted ? .easeInOut(...).repeatForever(...) : .default, value: isHighlighted)` kullanmak.
  6. `ClipboardHotKeyManager.swift:117`'ye acilen `&& hotKeyID.id == 2` eklemek (Faz 4'te tümü tekilleştirilecek).
  7. `ScrollWheelCatcherView.hitTest` içinde `bounds.contains(convert(point, from: superview))` kontrolü yapmak, çift `nextResponder` çağrısını kaldırmak; `TimerSoundPlayer` alarmına üst süre limiti (ör. 60 sn) ve arka plan hazırlık eklemek.
- **Riskler / Dikkat Edilecekler:** `ClipboardObserver` içinde `pasteboard.setData(...)` `changeCount`'ı atomik olarak 1 artırır; ancak yine de `expectedInternalChangeCount = pasteboard.changeCount` hemen yazım sonrası okunup bir sonraki tick'te eşleşip tüketilmelidir.
- **Doğrulama Kriteri:** Pano geçmişinden bir öğe kopyalandıktan hemen sonra başka bir uygulamadan yapılan ilk harici kopya yakalanmalı; Shortcut çalıştırılıp 50 ms içinde iptal edilip tekrar başlatıldığında state temiz kalmalı; `⌥⇧N`/`⌥⇧R`/`⌥⇧W` kayıt sırasından bağımsız çalışmalıdır.

---

## 3. Faz 2 — SwiftUI Rendering, GPU/Metal ve Global Mouse/Event Akıcılığı

Bu faz, çentik ve Control Center arayüzünde 120 FPS akıcılığı korurken görünmeyen animasyonları durdurmayı, `@Published` invalidation fırtınalarını kesmeyi ve global fare/klavye olay izleme maliyetini minimuma indirmeyi hedefler.

### - [x] `F2.1` `NotchContainerView` Gizli Katmanların Unmount Edilmesi ve Tüm `TimelineView` Döngülerinin Gating'i

- **Önem Derecesi & Kategori:** Kritik · SwiftUI / GPU / Enerji
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/UI/Components/NotchContainer.swift:725-756, 1056, 1059, 1253, 1296, 1313, 1401`
  - `DynamicNotch/Core/Notch/NotchContentRouter.swift:14-20, 26, 1970, 1980, 2502, 2547, 2558`
  - `DynamicNotch/Core/Notch/NotchViewModel.swift:1787-1790, 1910-1912, 1969-1973, 2057, 2074`
  - `DynamicNotch/UI/Components/ProgressBarView.swift:29-53` · `DynamicNotch/Features/Downloads/DownloadProgressView.swift:104-108, 159-164, 278-282`
  - `DynamicNotch/Features/NowPlaying/AudioVisualizerView.swift:62-80` · `DynamicNotch/Features/NowPlaying/NowPlayingView.swift:35-39, 70-75, 197-202, 336`
  - `DynamicNotch/Features/Timer/TimerLiveActivityView.swift:94-111` · `DynamicNotch/Features/SatelliteOrb/SatelliteOrbView.swift:63-70` · `DynamicNotch/Features/SatelliteOrb/SatelliteOrbViewModel.swift:61-67`
  - `DynamicNotch/Features/Network/NetworkAlertView.swift:121, 155-157` · `DynamicNotch/Features/Network/NoInternetAlertView.swift:54-61`
  - `DynamicNotch/Features/ControlCenter/ControlModuleTileView.swift:1177, 1333, 2622, 2909, 3037, 3350, 3372`
- **Mevcut Sorun & Kök Neden:**
  - `NotchContainerView` (`:725-756`), **hem** `CompactNotchWingsView`'i **hem** `NotchContentRouter`'ı aynı anda mount eder ve aktif olmayanı yalnızca `.opacity(0.0)` + `.allowsHitTesting(false)` ile gizler. Ayrıca `NotchViewModel` compact modda bile `displayedContent = content` ve `state = .expanded(content)` set eder (`:1910-1912, 1969-1973, 2074`). Sonuç:
    1. **Now Playing (Compact modda):** Compact kanatta **30 FPS** `AudioVisualizerView` çalışırken aynı anda görünmez (`opacity(0)`) `NowPlayingView` içinde **45 FPS** ikinci gölgeli `AudioVisualizerView` + `.blur(radius: 10)` + 1 Hz `NowPlayingViewModel` yenilenmeleri ve tekrar eden `sync(with:)` çağrıları çalışır.
    2. **Belirsiz İndirmeler (`totalBytes <= 0`):** `ProgressBarView.swift:29-53` içindeki `TimelineView(.animation(minimumInterval: 1.0 / 60.0))` `paused:` parametresi almadığından `opacity(0)` altında bile **60 FPS** `Canvas` süpürgesi çizer. (Ayrıca `DownloadProgressView.formatBytes` `:159-164` her çağrıda yeni `ByteCountFormatter` üretir.)
    3. **Zamanlayıcılar:** `NotchContainer.swift:1059` (1 Hz, hiç duraklamıyor), `:1313` (2 Hz, expanded modda görünmezken çalışıyor), `TimerLiveActivityView.swift:94` (**4 Hz**, compact modda görünmezken ve süresi dolmuşken bile çalışıyor) ve `SatelliteOrbView.swift:63` (**4 Hz**, ekran kilitliyken `orbContent` temizlenmediği için `SatelliteOrbViewModel.swift:61-67` görünmez halde çalışmaya devam ediyor).
    4. **Ekran Kaydı / Kısayol / VPN:** `NotchContainer` ve `NotchContentRouter` ikisi birden `.repeatForever` dot/ring + `TimelineView` (ve `VPNUptimeView`) çalıştırır. `NetworkAlertView.swift:121` `Timer.publish(...).autoconnect()` nesnesini `View` struct üzerinde `let` olarak tuttuğu için her parent redraw'da yeni timer üretir.
    5. **Control Center (`ControlModuleTileView`):** `AudioVisualizerView` (`:1177, 1333`) CC edit/drag/resize modunda ve arkasında tam-grid `.blur(radius: 4.0)` açıkken dahi 30–45 FPS çalışır; `TimerTileContent` (`:2622`) 1 sn `TimelineView`'ı tüm karo gövdesi etrafına sarar; `CalendarTileContent` (`:2909`) günde 1 değişen tarih için her 60 sn uyanır (büyük boyutlar `:3037` ise gece yarısı güncellenmez); `KeepAwakeTileContent` `w2h1` (`:3372`) kalan dakikayı güncellemez.
- **Uygulanacak Teknik Çözüm:**
  1. `NotchContainerView`'da `NotchContentRouter` bileşenini **yalnızca** `viewModel.isExpanded` (ve kapanma animasyonu penceresi, ör. `displayedContent != nil && shouldMountExpandedContent`) true iken mount etmek; `CompactNotchWingsView`'i de yalnız compact kanatlar görünürken mount etmek.
  2. `ProgressBarView`'a `isPaused: Bool` ekleyip görünmez/duraklamış durumlarda `TimelineView(..., paused: isPaused)` vermek; `DownloadProgressView` içindeki `ByteCountFormatter`'ı `static let` yapmak.
  3. `AudioVisualizerView`: `@Environment(\.isNotchContentVisible)` veya `isPaused` geçirerek görünmezken, CC düzenleme/sürükleme/popup-blur altındayken duraklatmak; `Capsule` üzerindeki pahalı `.shadow(...)` blur'ını kaldırmak.
  4. Tüm geri sayım (`TimerLiveActivityView`, `SatelliteOrbView`, `NotchContainer` kanatları) ve `VPNUptimeView` sayaçlarını **4 Hz yerine 1 Hz `.periodic`** (veya native SwiftUI `Text(timerInterval:)`) ile değiştirmek; `isPaused || isExpired || isScreenLocked` durumunda duraklatmak; `SatelliteOrbViewModel` kilit ekranında `orbContent = nil` yapmalıdır. `NoInternetAlertView.swift:54-61` `.onDisappear`'da `isPulsing = false` sıfırlamalıdır.
  5. `ControlModuleTileView`'da `TimerTileContent` `TimelineView`'ını yalnızca sayısal `Text` bileşenine daraltmak; `CalendarTileContent`'i 60 sn `TimelineView` yerine `NSCalendarDayChanged` bildirimine geçirmek (`w2h2`/`w3h2`/`w4h2` dahil) ve `KeepAwakeTileContent` `w2h1` için 30 sn `TimelineView` eklemek.
- **Riskler / Dikkat Edilecekler:** Açılma/kapanma spring animasyonu sırasında içeriğin aniden kaybolmaması için `NotchContentRouter` unmount işlemi `collapseAnimation` süresi (ör. ~0,35–0,42 sn) tamamlandıktan sonra yapılmalıdır (`cleanupWorkItem`).
- **Doğrulama Kriteri:** Compact müzik oynatılırken Instruments *SwiftUI* / *Time Profiler* incelemesinde `NowPlayingView.body` ve ikinci 45 FPS `AudioVisualizerView` 0 kez çalışmalı; boşta/kilitli uydu orb ve görünmez indirme çubuğu 0 FPS üretmelidir.

---

### - [x] `F2.2` `NotchViewModel` ve `ControlCenterManager` `@Published` Fırtınası ve 60–120 Hz Slider Optimizasyonu

- **Önem Derecesi & Kategori:** Kritik · SwiftUI State / Etkileşim Akıcılığı
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Notch/NotchViewModel.swift:31-80, 1195-1234, 1941-1986, 2335-2410, 3141-3174, 3224-3228`
  - `DynamicNotch/Core/Notch/NotchContentRouter.swift:1109, 1563-1568`
  - `DynamicNotch/Features/ControlCenter/ControlCenterManager.swift:43, 58-85, 131-154, 367-378, 793-812, 851`
  - `DynamicNotch/Features/ControlCenter/ControlModuleTileView.swift:699, 800-803, 855, 894-897, 1546, 1888, 2842, 4628`
  - `DynamicNotch/Features/ControlCenter/ControlCenterGridView.swift:936, 1369-1372, 1418, 1451-1454`
  - `DynamicNotch/Observers/VolumeObserver.swift:300-330` · `DynamicNotch/Observers/KeyboardBrightnessObserver.swift:144-168`
  - `DynamicNotch/Features/NowPlaying/NowPlayingView.swift:117, 126, 269, 281` · `DynamicNotch/Features/NowPlaying/SynchronizedLyricsView.swift:54-59, 80, 133, 164`
- **Mevcut Sorun & Kök Neden:**
  - `NotchViewModel` üzerindeki **36 `@Published` özelliğin 6 tanesi** (`isHovered`, `isExplicitUtilitySession`, `isInteractingWithControl`, `isHoveringSlider`, `isAdjustingControlCenterSlider`, `isHoveringInteractiveScrollZone`) doğrudan UI çiziminde hiç okunmayan koordinasyon bayraklarıdır. Yine de her slider/scroll-alanı hover değişiminde `NotchContainerView`, `CompactNotchWingsView`, `NotchContentRouter` ve `SquareActionMenuView` (`QuickActionMenuGeometryEngine.calculate()` dahil) baştan aşağı diff'lenir.
  - HUD ve slider sürüklemelerinde (`setVolumeFromHUD`, `setBrightnessFromHUD`, `setKeyboardBrightnessFromHUD`) her karede 4 ayrı `@Published` sırayla mutasyona uğrar. `processLiveActivity` (`:1195-1234`) eşitlik kontrolü yapmadan her arka plan indirme/medya tick'inde `withAnimation(.spring(...))` tetikler.
  - Control Center'da her slider piksel hareketinde `markControlCenterSliderInteraction(module:)` (`NotchViewModel.swift:3169-3174`), **kod tabanında hiçbir yerde okunmayan** `@Published activeSliderModule` (`ControlCenterManager.swift:82`) dahil 3 özelliği eşitlik kontrolsüz yazar -> **60–120 Hz tüm çentik + tüm grid invalidation fırtınası**.
  - 4 yaprak CC bileşeni (`ConnectivityClusterTileContent` `:1546`, `ConnectivityOrbButton` `:1888`, `CalendarTileContent` `:2842`, `StandardSymbolTileScaffold` `:4628`) sırf `useBlackIconBackgrounds` okumak için `@ObservedObject ControlCenterManager.shared` dinler.
  - `ControlCenterManager.isMenuTracking` (`:85, 131-154`) hiçbir SwiftUI view tarafından okunmadığı halde `@Published`'dır ve `NSMenu.didEndTrackingNotification` Control Center kapalıyken dahi her menü kapanışında `objectWillChange` yayınlar. `exitEditMode`, `refreshNightShiftStatus` ve `useBlackIconBackgrounds.didSet` eşitlik kontrolsüz tekrar yazar; `ShortcutsWidgetManager.entries` (`:851`) hiç okunmaz.
  - Ayrıca `VolumeObserver.setVolume` (`:300-330`) ve `KeyboardBrightnessObserver.setBrightness` (`:144-168`) slider sürüklenirken her tick'te `@MainActor`'da senkron CoreAudio / CoreBrightness IPC yapar; `NowPlayingView` scrubber sürüklemesinde `beginControlInteraction()`/`endControlInteraction()` çift çağrılır; `SynchronizedLyricsView` her 1 sn `liveElapsedTime` tick'inde tüm satır dizisini `enumerated()` ile yeniden kurar ve `manualScrollDebounce` `.onDisappear`'da iptal edilmez.
- **Uygulanacak Teknik Çözüm:**
  1. `NotchViewModel`'deki 6 dahili etkileşim/koordinasyon bayrağından `@Published` niteliğini kaldırmak (UI sadece gerçek görsel durum değişikliklerinden haberdar olmalı); `processLiveActivity` ve HUD ayarlayıcılarına `guard oldValue != newValue` eşiği koymak.
  2. `ControlCenterManager`'dan okunmayan `activeSliderModule` ve `ShortcutsWidgetManager.entries` alanlarını silmek; `isMenuTracking`'i normal property yapıp yalnız CC açıkken takip etmek; `exitEditMode`, `refreshNightShiftStatus`, `toggleNightShift` ve `useBlackIconBackgrounds.didSet` içine eşitlik kontrolleri koymak; çift `refreshSquareMenuBounds` çağrısını tekilleştirmek.
  3. 4 CC yaprak view'ındaki `@ObservedObject ControlCenterManager.shared` aboneliklerini kaldırıp `useBlackIconBackgrounds: Bool` değer parametresi geçirmek.
  4. `VolumeObserver.setVolume` ve `KeyboardBrightnessObserver.setBrightness` IPC'lerini arka plan seri kuyruğuna alıp ~16 ms coalescing uygulamak; `NowPlayingView` çift interaction çağrılarını düzeltmek; `SynchronizedLyricsView`'da zaman çizelgesi ilerlemesini yalnızca aktif satır indeksini yayınlayan hafif bir yapıya ayırıp `manualScrollDebounce`'u `.onDisappear`'da iptal etmek.
- **Riskler / Dikkat Edilecekler:** `isHovered` veya `isInteractingWithControl` gibi bir alan dolaylı olarak herhangi bir view'daki görsel stile (ör. hover vurgu rengi) bağlıysa önce tüm referansları taranarak UI-only lokal `@State`'e taşınmalıdır.
- **Doğrulama Kriteri:** Instruments *SwiftUI View Body* profilinde Control Center veya Now Playing slider sürüklenirken `NotchContainerView.body` ve ilgisiz karoların `body` değerlendirme sayısı 0–1 (sadece başlangıç/bitiş) olmalıdır.

---

### - [x] `F2.3` `NotchWindowController` Global `.mouseMoved` Sıcak Yolu, Çoklu Ekran ve `missionControlMonitorTimer`

- **Önem Derecesi & Kategori:** Kritik · Main-Thread Latency / Enerji / Çoklu Ekran
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Window/NotchWindowController.swift:56-79, 279-324, 477-717, 1050-1069, 1120-1272, 1355-1443, 1615-1799, 1803-1880, 2166-2192`
  - `DynamicNotch/Utilities/ScreenHelper.swift:37-39` · `DynamicNotch/Core/Window/NotchPositionCalculator.swift:59-127`
  - `DynamicNotch/Core/Notch/NotchViewModel.swift:468-549, 3667-3688`
- **Mevcut Sorun & Kök Neden:**
  - `globalMouseMonitor` (`:1121`), `localMouseMonitor` (`:1129`) ve `NotchHostingView` `NSTrackingArea` (`.mouseMoved`, `:56-79, 1060-1069`) hepsi `handleTrackedMouseEvent` çağırır -> imleç pencere üstündeyken her hareket olayı **iki kez** işlenir. Scroll wheel olaylarında da (`:1050` ve `:1186`) `findScrollView(at:in:)` alt görünüm ağacı taraması çift çalışır.
  - İmleç sistemdeki başka bir uygulamada ekranın en altında hareket ederken bile her `.mouseMoved` karesinde (60–120+ Hz):
    1. `isMissionControlActive()` iki kez çağrılır (`:1203` ve `:1616`; her 250 ms'de SkyLight IPC + `CGWindowListCopyWindowInfo` fallback).
    2. `ScreenHelper.screen(containing:)` (`ScreenHelper.swift:37-39`) `NSScreen.screens` tarar.
    3. Boşta (`!isInteractive`, `:1632`) `MouseLoc.y` erken dönüşünden (`:1639`) **önce** önbelleksiz `UserDefaults.standard.object(forKey: "notchEnabled")` okunur (`NotchViewModel.swift:468-470`).
    4. Compact LiveActivity aktifken (`isInteractive == true`, `:1667-1783`) **Y-ekseni erken çıkışı yoktur**; imleç ekranın en altındayken bile her piksel hareketinde 10–12× `NSLock` kilitleme (`NotchPositionCalculator.swift:59-127`) ve çoklu `NSScreen` frame/safeArea sorgusu yapılır.
  - `setMenuBarDodging(false)` (`NotchViewModel.swift:3667-3688`): `isMenuBarDodging == true` iken her `.mouseMoved` olayında eski Combine timer'ı iptal edip yeniden `Just(()).delay(...)` tahsis eder (imleç hareket ettiği sürece çentik gizli takılır ve 60–120 Hz nesne üretir). Ayrıca `:1756`'daki `screen.frame.midX + screen.frame.origin.x` formülü `origin.x`'i iki kez topladığı için ikincil monitörlerde dodge alanını kaydırır.
  - `missionControlMonitorTimer` (`:2166-2192`) uygulama açık olduğu sürece boşta bile her **0,45 sn**'de `RunLoop.main` üzerinde SkyLight IPC çalıştırır. `expandedWatchdogTimer` (`:1803-1880`) `tolerance` olmadan 0,28 sn'de çalışır ve etkileşimli kartlar açıkken boşa uyanır (`:1821`).
  - `SkyLightSpaceBridge` (`:477-717`) `DispatchQueue.main.sync` (`:717`) ve `.userInteractive` kuyrukta `usleep` busy-wait döngüleri kullanır.
- **Uygulanacak Teknik Çözüm:**
  1. `NotchHostingView` üzerinden gelen gereksiz `.mouseMoved` ve çift `onScrollWheel` yönlendirmesini kaldırıp tek noktadan olay işlemek.
  2. `handleTrackedMouseEvent` girişine hızlı Y-ekseni ve ekran sınırı kestirmesi eklemek: `isExpanded == false && isMouseInside == false` iken imleç ekranın üst şeridi dışındaysa (`mouseLoc.y < activeScreenMaxY - bandHeight`) ve aynı ekrandaysa hiçbir `UserDefaults`, `NSLock`, `SkyLight` veya `NotchPositionCalculator` çağrısı yapmadan **mikrosaniyede return** etmek.
  3. `NotchViewModel` içindeki tüm `UserDefaults` bayraklarını (`isNotchEnabled`, `show*`, `widthMultiplier`, `animationStyle`) bellek içi önbelleğe almak (`UserDefaults.didChangeNotification` ile yenilemek); `ScreenHelper` içinde ekran dikdörtgenlerini `didChangeScreenParametersNotification`'a kadar önbelleğe alıp tek monitörlü durumda doğrudan kontrol etmek. `NotchPositionCalculator`'da kilitsiz `@MainActor` veya atomik okuma kullanmak ve `:1756`'daki çift `origin.x` hatasını düzeltmek.
  4. `setMenuBarDodging(false)` debounce timer'ını yalnız geçiş anında kurmak (her fare hareketinde iptal edip yeniden yaratmamak).
  5. Kalıcı 0,45 sn `missionControlMonitorTimer`'ı kaldırmak (`DistributedNotificationCenter` + `activeSpaceDidChangeNotification` zaten dinleniyor; kısa süreli takip yalnız Mission Control aktifken çalışsın). `expandedWatchdogTimer`'a `.tolerance = 0.08` eklemek ve etkileşimli kartlarda başlatmamak. `SkyLightSpaceBridge` ekran görüntüsü alımını asenkron yapmak.
- **Riskler / Dikkat Edilecekler:** Çoklu monitör geçişinde hızlı imleç hareketini kaçırmamak için Y-band erken çıkışı ekran değişimi kontrolünden (`cachedTargetFrame.contains(mouseLoc)`) sonra yapılmalıdır.
- **Doğrulama Kriteri:** İmleç ekranın alt yarısında 10 sn hızlıca gezdirildiğinde Instruments *Time Profiler*'da `NotchWindowController` CPU payı <%0,2 ve 0 Combine tahsisi olmalı; boşta `missionControlMonitorTimer` uyanması 0 olmalıdır.

---

### - [x] `F2.4` `ClipboardHotKeyManager` 13-Maskeli Global `NSEvent` Monitörünün Daraltılması

- **Önem Derecesi & Kategori:** Kritik · Sistem Geneli Event IPC / Enerji
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/Clipboard/ClipboardHotKeyManager.swift:150-179, 297-412`
- **Mevcut Sorun & Kök Neden:**
  - `ClipboardHotKeyManager` Cmd-basılı-tutma kısayolu için kalıcı olarak hem `addGlobalMonitorForEvents` hem `addLocalMonitorForEvents` ile **13 farklı olay maskesi** dinler: `.scrollWheel`, `.leftMouseDragged`, `.rightMouseDragged`, `.otherMouseDragged`, `.magnify`, `.swipe`, `.rotate`, `.keyDown`, `.flagsChanged`, `.systemDefined` vb. Diğer tüm macOS uygulamalarındaki her 60–120 Hz trackpad kaydırması ve sürüklemesi WindowServer IPC üzerinden DynamicNotch main RunLoop'unu uyandırır.
  - Herhangi bir günlük `Cmd+C`/`Cmd+V`/`Cmd+Tab` kullanımında dahi 0,06 sn (16,6 Hz, tolerance=0) watchdog timer başlar ve her tick'te `NSPasteboard.general.changeCount` IPC'si, `frontmostApplication` IPC'si ve **7 adet `CGEventSource.secondsSinceLastEventType`** çağrısı yapar (`:335-412`).
- **Uygulanacak Teknik Çözüm:**
  1. Kalıcı global/local monitörü yalnızca `[.flagsChanged]` maskesine daraltmak (sistemdeki kaydırma/sürükleme olaylarını uyandırmayı tamamen durdurur).
  2. Sadece saf Command basılıyken geçici bir iptal (cancel) monitörü ve 16,6 Hz polling timer yerine tek seferlik gecikmeli `DispatchWorkItem` (ör. hedef bekleme süresi kadar) kurmak; tuş bırakıldığında veya başka bir tuşa/fareye basıldığında `DispatchWorkItem` ve geçici monitörü anında sökmek.
- **Riskler / Dikkat Edilecekler:** Command basılı tutarken kullanıcı fare tıklarsa veya `Cmd+C` yaparsa geçici iptal dinleyicisinin olayı yakalayıp pano açılmasını iptal etmesi doğrulanmalıdır.
- **Doğrulama Kriteri:** Safari veya Finder'da trackpad ile kaydırma yapılırken DynamicNotch `ClipboardHotKeyManager` callback'leri 0 kez tetiklenmelidir.

---

### - [x] `F2.5` GPU / Metal Offscreen Render Pass ve Control Center Grid/Catalog Performansı

- **Önem Derecesi & Kategori:** Yüksek · GPU / SwiftUI Diffing / Compile Time
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/ControlCenter/ControlCenterGlassStyle.swift:108-126, 135-229, 252-321`
  - `DynamicNotch/UI/Components/NotchContainer.swift:662-772, 895, 913`
  - `DynamicNotch/Features/ControlCenter/ControlCenterGridView.swift:23-25, 69, 371-531, 541, 1006, 1066-1078, 1196, 1518-1907, 1951-2257`
  - `DynamicNotch/Features/ControlCenter/ControlModuleTileView.swift:476, 825, 1100, 1104-1114, 3763, 3837`
  - `DynamicNotch/Features/ControlCenter/ControlCenterCatalogSheet.swift:36-54, 251-288, 1078-1100, 1176-1197, 1243-1262`
  - `DynamicNotch/UI/Components/ProgressBarView.swift:180-381` · `DynamicNotch/Core/Notch/NotchContentRouter.swift:2444` · `DynamicNotch/UI/Components/MarqueeText.swift:42`
- **Mevcut Sorun & Kök Neden:**
  - **Karo başına Metal texture (`.drawingGroup`):** `ControlCenterGlassLensSurface` (`ControlCenterGlassStyle.swift:108-126`) yalnızca 2 basit şekil için `.drawingGroup(opaque: false)` çağırır -> ekranda 10–25+ ayrı offscreen Metal texture ayırır ve hover/jiggle/resize sırasında hepsini yeniden rasterize eder. Üstelik `LiquidGlassSliderScaffold` (`:476`) ve `MediaTileContent` (`:1100`) dışına `.clipShape(tileShape)` koyduğu için çizilen hover/drag gölgesini kesip atar.
  - **Dışarıdan kırpılan `.shadow()` (`NotchContainer.swift:662-772`):** Arka plan `DynamicIslandShape`/`NotchShape` içindeki `.shadow(radius: 12/16)` dış `ZStack`'teki `.clipShape(AnyShape(...))` tarafından tamamen kesilir (boşa offscreen blur). Ayrıca `AnyShape` ve `AnyShapeStyle` tip silme (type erasure) sıcak animasyon yolunda ek maliyet yaratır.
  - **Control Center Grid O(N²) diffing ve tam panel blur:** `dragState`/`resizeState` ebeveyn `ControlCenterGridView` üzerinde `@State` olarak tutulur; her sürükleme karesinde tüm karolar yeniden değerlendirilir, `previewItems?.first(where:)` O(N²) arama yapar, karo başına 10 yeni closure + `AnyView(tileContextMenu)` üretilir (`:399-531`). Popup açıldığında tüm grid `.blur(radius: 4.0)` ile bulanıklaştırılır (`:69`) ve içindeki 30–45 FPS `AudioVisualizerView` çalışmaya devam ettiği için tam panel GPU blur her karede tekrarlanır. `GeometryReader` `ForEach` içinde kullanılır (`:1066-1078`). Sağ tık menüsü `maxColumns = 12` kullanırken tutamaç `occupiedColumnCount` kullanır (`:541` vs `:521`). Dinamik kaybolan Reset/"Otomatik" butonları ile badge'lerde `.onDisappear` cursor/hover temizliği eksiktir.
  - **Tam çözünürlük blur & Katalog sheet:** `MediaTileContent.ambientArtworkGlow` (`:1104-1114`) ham `NSImage`'a `.blur(radius: 26)` uygular; `BrightnessSliderTileContent` (`:825`) ve popup'ı her body çiziminde `NSScreen.main?.localizedName` sorgular; `DownloadsTileContent` (`:3763, 3837`) ve `LiquidGlassTrackBar` (`ProgressBarView.swift:381`) animasyonlu kaplar içinde `GeometryReader` kullanır. `ControlCenterCatalogSheet` her aramada `matchingModules`'ü 5×, `placedCount`'ı 25× hesaplar; kategori bölümlerinde eager `VStack`, Shortcuts şeridinde ise tüm kısayolları hemen çizen eager `HStack` kullanır (`:1243-1262`).
  - **Kimlik sıfırlamaları:** `CameraPreviewLayerView(...).id(cameraManager.sessionRunID)` (`NotchContentRouter.swift:2444`) `AVCaptureVideoPreviewLayer`'ı sıfırdan yıkar; `MarqueeText` (`:42`) `.id(animationEpoch)` kullanır.
- **Uygulanacak Teknik Çözüm:**
  1. `ControlCenterGlassLensSurface` üzerindeki `.drawingGroup(opaque: false)` modifier'ını kaldırmak (native CoreAnimation çok daha hızlı ve az VRAM kullanır).
  2. `NotchContainer`'daki `.shadow()` efektini `.clipShape(...)` **dışına** taşımak (ve `opacity == 0` iken kapatmak); `AnyShape`/`AnyShapeStyle` yerine somut tipler veya ortak `InsettableShape` kullanımıyla static dispatch sağlamak.
  3. `ControlCenterGridView`: `previewItems` aramasını `[UUID: ControlCenterItem]` dictionary'sine çevirmek, karoları `Equatable` alt view'lara ayırıp `AnyView` ve satır içi closure'ları azaltmak, `dragState` offset'ini yalnız sürüklenen karoya uygulamak, 1×1 slider `GeometryReader` (`:1066`) yerine koordinat hesabını matematiksel vermek, `maxColumns` tutarsızlığını düzeltmek ve popup/badge/reset butonlarına `.onDisappear` cursor/hover temizliği eklemek.
  4. `MediaTileContent` ambient glow için 64×64 küçültülmüş/ön-bulanıklaştırılmış görsel kullanmak; `DownloadsTileContent` progress bar'ını `Canvas`/`ProgressBarView` ile değiştirmek; `ControlCenterCatalogSheet`'te `matchingModules`/`placedCount`'ı `body` başına 1 kez hesaplayıp `LazyVStack` ve `LazyHStack` (`shortcutsSelectionStrip`) kullanmak.
  5. `CameraPreviewLayerView`'da layer'ı yıkmadan sadece `captureSession` referansını güncellemek.
- **Riskler / Dikkat Edilecekler:** `.drawingGroup` kaldırıldıktan sonra Control Center edit modu jiggle animasyonunda kenar anti-aliasing kalitesi görsel olarak kontrol edilmelidir.
- **Doğrulama Kriteri:** Control Center açıkken Instruments *Metal System Trace* / *Core Animation* üzerinde GPU bellek ve kare süresi (frame time <8,3 ms @120Hz) belirgin düşmeli; çok sayıda Shortcuts olan sistemde Katalog açılışı anlık olmalıdır.

---

### - [x] `F2.6` Özellik Bazlı Main-Thread ve Etkileşim Darboğazları

- **Önem Derecesi & Kategori:** Orta–Kritik · Main-Thread Stalls / Sızıntı / UI Hitches
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/Screenshot/ScreenshotAlertView.swift:365-390, 482-486`
  - `DynamicNotch/Features/Clipboard/ClipboardView.swift:54, 407-408, 987, 1022-1023, 1407, 1462, 1486, 1610-1747`
  - `DynamicNotch/Features/Scribble/ScribbleRecognitionEngine.swift:109, 196-374, 389-460, 488-489, 993-1020, 1150, 1199-1430` · `DynamicNotch/Features/Scribble/ScribbleCanvasView.swift:115-121, 230-232, 269-292, 435-554`
  - `DynamicNotch/Features/AirPods/AirPodsNotchAlertView.swift:52-95, 149-175`
  - `DynamicNotch/Features/QuickNote/QuickNoteComposerView.swift:124-126, 231-233, 300-306` · `DynamicNotch/Features/QuickReminder/QuickReminderComposerView.swift:165-167, 298-300, 410-416` · `DynamicNotch/Features/QuickReminder/RemindersService.swift:62, 135-233`
  - `DynamicNotch/Features/Shelf/ShelfItem.swift:70` · `DynamicNotch/Features/Shelf/ShelfManager.swift:38-60, 133-144` · `DynamicNotch/Features/Shelf/ShelfView.swift:170`
  - `DynamicNotch/Features/Onboarding/InteractiveShortcutTrainerView.swift:423, 544-555, 590-631` · `DynamicNotch/Features/Onboarding/WelcomeAnimatedTextView.swift:55-98`
  - `DynamicNotch/UI/Settings/SettingsWindowController.swift:14, 21, 24` · `DynamicNotch/UI/Settings/SettingsView.swift:36, 247`
- **Mevcut Sorun & Kök Neden:**
  1. **`ScreenshotAlertView`:** `AirDropIconView.officialSidebarIcon` (`:366-374`) `body` içinde önbelleksiz hesaplanır; karttaki 7 kontrolün her hover değişiminde diskten `SidebarAirDrop.icns` okunup decode edilir. `NSViewAccessor.updateNSView` (`:482-486`) her SwiftUI güncellemesinde `DispatchQueue.main.async` tetikler.
  2. **`ClipboardView`:** Sürükleme başlatırken (`:1610-1747`) main thread'de tam çözünürlüklü `NSImage(contentsOf:)` yükler ve görsel öğelerde TIFF->PNG kodlamasını **iki kez peş peşe** senkron yapar. Ayrıca `HStack` (`:987`) lazy değildir, 30 sn `TimelineView` tüm view'ı sarar (`:54`), `isLikelyCode(fullText)` karo başına 2 kez (`:1407, 1462`) tüm metni tarar.
  3. **`ScribbleRecognitionEngine` & `ScribbleCanvasView`:** Vuruş bitiminde 3 sınıflandırıcı main thread'de çalışır (ilk vuruşta O(N²) `insert(at:)` ile ~72 Catmull-Rom şablonunu main thread'de üretir) ve 120 ms sonra `recognize()` aynı 3 sınıflandırıcıyı main thread'de **ikinci kez** çalıştırır! Ardından iptal edilmeyen (uncancelled) paralel `.userInteractive` görevler **2× 4000×4000 bitmap (16 MB'lık 2 görsel)** üzerinde **4× `.accurate` Vision OCR** çalıştırır. `supportedRecognitionLanguages()` her seferinde sorgulanır, sözlükler her çağrıda yeniden tahsis edilir. `ScribbleCanvasView` `.onDisappear`'da `recognitionTimer`'ı iptal etmez; `ScribbleInkNSView` nokta inceltmesi (thinning) yapmadan her 120 Hz olayda tüm geçmiş vuruşları çift kat (glow+core) yeniden çizer ve pencere kapanırsa `endControlInteraction()` çağırmaz.
  4. **`AirPodsNotchAlertView`:** Video (`officialVideoURL != nil`) oynatılırken bile 3 aşamalı 3D phase timer dizisini (`:149-175`) çalıştırır ve her phase güncellemesinde `Bundle.main.url` / `FileManager.fileExists` çağrısını tekrarlar (`:63-95`).
  5. **QuickNote / QuickReminder:** İki composer da `.onDisappear`'da `setHoveringInteractiveScrollZone(false)` sıfırlamaz; `updateNSView` closure'ları (`onCommit`/`onCancel`) güncellemez; `RemindersService` `EKEventStore`'a seri erişmez ve AppleScript `date "..."` biçiminde Türkçe (`tr_TR`) gibi yerel ayarlarda kırılan ISO dizge + her çağrıda yeni `DateFormatter()` kullanır.
  6. **Shelf:** `ShelfItem.systemIconName` (`:70`) `body` içinde `FileManager.fileExists` yapar; `ShelfManager.add(urls:)` döngüde main thread'de `resourceValues` okur ve dosya başına ayrı `withAnimation` yayınlar, üst sınır yoktur; `ShelfView` `LazyHStack` yerine `HStack` kullanır.
  7. **Onboarding:** `InteractiveShortcutTrainerView` tekrar `.onAppear` olursa `NSEvent` monitörlerini sızdırır (`:590-604`), `isAllCompleted` sonrasında global monitörü sökmeyip `main.async` atmaya devam eder ve 0,75 sn otomatik geçişi manuel tıklamada iptal etmez. `WelcomeAnimatedTextView` (`:55-98`) hızlı kapat/aç yapıldığında çifte sonsuz animasyon döngüsü çatallayabilir.
  8. **Settings Window:** `SettingsWindowController` (`:14, 21, 24`) pencere yüksekliğini `470` verip `sizingOptions = []` yaptığı için `635` yüksekliğindeki `SettingsView` kırpılır; `isReleasedWhenClosed = false` olduğu için bir kez açılınca `SpotifyAPIService.shared` aboneliği kalıcı kalır.
- **Uygulanacak Teknik Çözüm:**
  1. `AirDropIconView.officialSidebarIcon`'ı `static let` olarak önbelleğe almak; `NSViewAccessor`'da yalnız referans değiştiğinde güncelleme yapmak.
  2. `ClipboardView` sürüklemesinde lazy `NSItemProvider` dosya/veri sağlayıcısı (`registerFileRepresentation` / `registerDataRepresentation`) kullanıp çift PNG kodlamasını ve senkron disk okumasını kaldırmak; `LazyHStack`'e geçmek; 30 sn `TimelineView`'ı sadece tarih etiketine indirmek; `isLikelyCode` sonucunu `ClipboardItem` oluşturulurken bir kez (ilk 2 KB prefix üzerinde) hesaplamak.
  3. `ScribbleRecognitionEngine`: şablonları arka planda ve O(N) array ekleme ile kurmak; `recognize()` içindeki çift main-thread sınıflandırmasını kaldırmak; iptal destekli (`DispatchWorkItem` / `Task`) seri Vision kuyruğu kurup eski işi iptal etmek; bitmap boyutunu (ör. maks 1600–2000 px) ve `.accurate` pass sayısını 1–2'ye düşürmek; `supportedRecognitionLanguages` ve kelime sözlüklerini `static let` yapmak. `ScribbleCanvasView` `.onDisappear`'da timer + interaction temizliği, `ScribbleInkNSView`'da `>= 2pt` mesafe filtresi ve tamamlanmış vuruşlar için cached bitmap layer eklemek.
  4. `AirPodsNotchAlertView`: `officialVideoURL` varsa 3D animasyon sekansını başlatmamak ve URL'i `@State` veya statik cache'ten okumak.
  5. `QuickNote`/`QuickReminder`: `.onDisappear`'da `setHoveringInteractiveScrollZone(false)` ve `updateNSView`'da `coordinator`/`callback` güncellemesi eklemek; `RemindersService`'i seri `EKEventStore` kuyruğu + paylaşılan `DateFormatter` (veya EventKit önceliği / AppleScript property ataması) ile düzeltmek.
  6. `Shelf`: ikon çözümlemesini ekleme sırasında arka planda yapıp `ShelfItem`'a kaydetmek, toplu drop'ları tek `items.insert(contentsOf:)` ile yayınlamak, maks kapasite koymak ve `LazyHStack` kullanmak.
  7. `InteractiveShortcutTrainerView` & `WelcomeAnimatedTextView`: mevcut monitörleri `setupMonitors()` başında temizleyip `isAllCompleted` anında sökmek, iptal edilebilir `DispatchWorkItem` kullanmak.
  8. `SettingsWindowController`: pencere yüksekliğini `SettingsView` içeriğine uyumlu hale getirmek (`635` veya `ScrollView` + uygun `minSize`) ve kapandığında controller'ı serbest bırakmak (veya `SettingsView`'ı yalnız açıkken mount etmek).
- **Riskler / Dikkat Edilecekler:** `ClipboardView` drag `NSItemProvider` lazy callback'i arka plan thread'inde çalışacağı için tam çözünürlük veri diskten veya thread-safe snapshot'tan okunmalıdır.
- **Doğrulama Kriteri:** Screenshot kartında hızlı hover yaparken 0 disk okuması; Clipboard'dan büyük görsel sürüklerken main thread hitch'i <4 ms; Scribble ile hızlı kelime yazarken paralel Vision işi sayısı maks 1 olmalıdır.

---

## 4. Faz 3 — Yaşam Döngüsü, Bellek (RAM/VRAM), Açılış Hızı ve Paket/Build Optimizasyonu

Bu faz, kullanılmayan özelliklerin sıfır kaynak tüketmesini sağlamayı, RAM ve VRAM ayak izini dramatik biçimde düşürmeyi, açılış süresini iyileştirmeyi ve `.app` paketini küçültmeyi kapsar.

### - [x] `F3.1` Merkezi Observer Yaşam Döngüsü (`start` / `stop` / `pause`)

- **Önem Derecesi & Kategori:** Yüksek · Enerji / Mimari Kontrol
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Notch/NotchViewModel.swift:82-95, 468-529, 805-1075, 1611-1660`
  - `DynamicNotch/UI/Settings/SettingsView.swift:41-71`
- **Mevcut Sorun & Kök Neden:**
  - `NotchViewModel` içindeki 14 sistem gözlemcisi + `ExternalDriveManager`, `CalendarManager`, `HotspotManager`, `AudioDeviceManager` açılışta koşulsuz başlar.
  - Ayarlar'dan "DynamicNotch Aktif" (`notchEnabled`) veya `showNowPlaying`, `showScreenshots`, `showClipboard`, `showTimer`, `showDownloads`, `showCalendarEvents`, `showHotspotBattery`, `showBrightness`, `showKeyboardBrightness` gibi toggle'lar kapatıldığında **hiçbir timer, FSEventStream, NSMetadataQuery veya subprocess durmaz**; veriler sadece Combine `.sink` içinde atılır (`NotchViewModel.swift:805-1075`).
  - Benzer şekilde ekran kilitlendiğinde (`handleScreenLockChanged`, `:1611`) veya ekran uyuduğunda tüm gözlemciler duraklatılmaz.
- **Uygulanacak Teknik Çözüm:**
  1. Tüm observer ve yönetici sınıflar için ortak `ObserverLifecycleManaging` (`start()`, `stop()`, `setPaused(_:)`) protokolü tanımlamak ve her birinin idempotent biçimde kaynaklarını açıp kapatmasını sağlamak.
  2. `NotchViewModel` üzerinden `UserDefaults` toggle değişimlerini (`notchEnabled` + özellik bazlı `show*` anahtarları) dinleyip kapalı özelliklerin observer'larını gerçek anlamda `stop()` etmek; `notchEnabled == false` olduğunda `LockScreenObserver` hariç tüm observer'ları durdurmak.
  3. Ekran kilitlendiğinde (`isScreenLocked == true`) veya `screensDidSleepNotification` geldiğinde `MediaObserver`, `ClipboardObserver`, `ScreenshotObserver`, `CalendarManager`, `HotspotManager`, `ScreenRecordingObserver`, `DownloadObserver` gibi arka plan işlerini duraklatıp kilit/uyku dönüşünde devam ettirmek (kilit ekranında gösterilmesi istenen aktif timer/medya tercihine göre kontrollü istisna tanınabilir).
- **Riskler / Dikkat Edilecekler:** Bir özellik Ayarlar'dan sonradan tekrar açıldığında mevcut başlangıç durumunun (ör. mevcut bağlı cihazlar, takılı diskler, çalan müzik) `start()` içinde bir kez senkronize edilmesi gerekir.
- **Doğrulama Kriteri:** Tüm özellikler veya "DynamicNotch Aktif" kapatıldığında uygulamanın CPU kullanımı %0,0'a, timer uyanması ~0/sn'ye inmelidir.

---

### - [x] `F3.2` Aşamalı (Staged) Açılış ve Temiz Kapanış

- **Önem Derecesi & Kategori:** Orta–Yüksek · Launch Latency / Shutdown Hygiene
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/App/AppDelegate.swift:38-198`
  - `DynamicNotch/Core/Notch/NotchViewModel.swift:82-96, 553-562, 742-1075`
  - `DynamicNotch/Observers/MediaObserver.swift:188`
  - `DynamicNotch/Observers/ScreenshotObserver.swift:92-111, 209-311`
  - `DynamicNotch/Features/ControlCenter/ControlCenterManager.swift:778`
- **Mevcut Sorun & Kök Neden:**
  - `applicationDidFinishLaunching` ilk frame çizilmeden önce `NotchViewModel()` üzerinden 14 observer + 4 singleton'ı (`VolumeHUDViewModel`, `ExternalDriveManager`, `CalendarManager`, `HotspotManager`) senkron başlatır: `dlopen` çağrıları, CoreAudio/CoreWLAN/EventKit/Location sorguları ve `MediaObserver.init()` (`:188`) anında `fetchCurrentInfo()` yapar — ardından `AppDelegate.swift:191-193` 0,6 sn sonra **ikinci kez** `fetchCurrentInfo()` çağırır.
  - `ScreenshotObserver.init()` (`:92-111, 209-311`) `@MainActor` üzerinde Masaüstü, İndirilenler, Belgeler, Resimler klasörlerini tarayıp binlerce dosyanın `resourceValues` bilgisini ana thread'de okur (açılış donması).
  - `AppearanceControlManager.setupBlueLightClientIfNeeded()` (`ControlCenterManager.swift:778`) `dlopen` işlemini `@MainActor`'da yapar.
  - `AppDelegate.applicationWillTerminate` (`:196-198`) boştur; aktif alt süreçler (`shortcuts`, `log stream` vb.) ve geçici dosyalar kapanışta temizlenmez.
- **Uygulanacak Teknik Çözüm:**
  1. Açılışta sadece kritik pencere kurulumu ve yüksek öncelikli HUD dinleyicilerini (Volume, Battery, LockScreen) hemen başlatmak; ikincil servisleri (Calendar, Hotspot, ExternalDrive, Screenshot, Download, Clipboard, Media ilk tarama) ilk RunLoop turundan sonra `DispatchQueue.main.async` veya kademeli arka plan görevleriyle (`Task` / `.utility`) başlatmak.
  2. `MediaObserver.init()` içindeki duplicate `fetchCurrentInfo()` çağrısını kaldırıp yalnız `AppDelegate`'teki tek gecikmeli tetiklemeyi bırakmak.
  3. `ScreenshotObserver.resolveWatchedFolders()` ve mevcut dosya indekslemesini `processingQueue` arka plan kuyruğuna taşımak; `AppearanceControlManager` `dlopen` yüklemesini arka planda veya ihtiyaç anında yapmak.
  4. `AppDelegate.applicationWillTerminate` içinde `notchViewModel.shutdown()` çağırarak çalışan tüm alt süreçleri (`ClockTimerMonitor`, `ShortcutsWidgetManager`), timer'ları ve geçici dizinleri temizlemek.
- **Riskler / Dikkat Edilecekler:** Onboarding ekranı açıkken ertelenen servislerin pencere odağını bozmaması sağlanmalıdır.
- **Doğrulama Kriteri:** `ScreenshotObserver` için 5.000 dosya içeren `~/Downloads` klasörü varken dahi açılışta main thread bloklanması <16 ms olmalı; uygulama kapatılırken tüm alt süreçler temiz sonlanmalıdır.

---

### - [x] `F3.3` Birleşik `NSPasteboard` Yöneticisi ve Düşük RAM Görsel Mimarisi

- **Önem Derecesi & Kategori:** Yüksek · RAM (150–400+ MB Tasarruf) / Disk & Thread Safety
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Observers/ClipboardObserver.swift:156-162, 231-236, 305-315, 336, 386, 404-416, 519-526`
  - `DynamicNotch/Observers/ScreenshotObserver.swift:50, 54-61, 314-367, 389-525, 635-637, 671, 684-728, 780-870, 897-918, 1009-1079`
  - `DynamicNotch/Observers/MediaObserver.swift:68-69, 108-111`
- **Mevcut Sorun & Kök Neden:**
  - **Çift Pano Polling & Okuma:** Hem `ClipboardObserver` hem `ScreenshotObserver` `.main` üzerinde 500 ms'de bir `NSPasteboard.general.changeCount` tarar (4 Hz main thread uyanması) ve pano ekran görüntüsünde ikisi birden çok MB'lık ham PNG/TIFF verisini `.main`'de okuyup tam çözünürlüklü `NSImage` decode eder.
  - **Yüksek RAM Tüketimi:** `ClipboardObserver` (`:404-416`) 720px thumbnail üretmesine rağmen `rawContent` içinde **8 adet tam çözünürlüklü decode edilmiş `NSImage`** saklar (8 Retina ekran görüntüsü ≈ **150–400 MB RAM**). `MediaObserver.artworkCache` (`:108-111`) downsampling olmadan 25 tam çözünürlüklü kapak saklar (~40–200 MB RAM) ve `lastMRArtworkData`/`lastMRArtworkImage` boşta bırakılmaz. `ScreenshotObserver.loadAndPublish` (`:870`) 40–80 MB'lık tam Retina bitmap açar.
  - **Gereksiz `ScreenshotObserver` Tarama Yükü ve Yarışlar:** `FSEventStream` ve `screencaptureui` gözlemine ek olarak 1,0 sn `stat()` poller'ı (`:481-525`) ve tüm ev dizinini (`NSMetadataQueryUserHomeScope`, `:684-728`) tarayan bir Spotlight sorgusu çalıştırır; her FSEvent'te 2 seviye özyinelemeli tarama yapar (`:420-426`). `markHandled` `async(flags: .barrier)` kullandığı için `fsQueue` ve `processingQueue` arasında TOCTOU çift bildirim yarışı vardır; `_handledPaths` hiç budanmaz; `monitoredFolders` vb. alanlar senkronizasyonsuzdur.
  - **Thread-Safe Olmayan `NSImage.lockFocus()`:** `ClipboardObserver` (`:305-315`), `ScreenshotObserver` (`:897-918`) ve `MediaObserver` arka plan kuyruklarında deprecated ve thread-safe olmayan `lockFocus()`/`unlockFocus()` ile `NSWorkspace.shared.icon(forFile:)` çağırır.
- **Uygulanacak Teknik Çözüm:**
  1. Tek bir `PasteboardMonitorService` kurup `ClipboardObserver` ve `ScreenshotObserver` olaylarını ortak bir `changeCount` dinleyicisinden beslemek; büyük pano `Data` okumalarını main'de `types` kontrolü sonrası arka plan kuyruğuna atmak (veya yalnız ihtiyaç duyulan tip verisini almak).
  2. `ClipboardItem` içinde ham decode edilmiş `NSImage` yerine **sıkıştırılmış `Data` (veya `$TMPDIR` altında disk cache dosyası)** + ekranda gösterim için küçük thumbnail tutmak; geri kopyalamada TIFF->PNG dönüşümünü arka planda veya doğrudan sıkıştırılmış veriden yapmak -> RAM kullanımında **%85–95 düşüş**.
  3. Tüm thumbnail üretimlerini (`ClipboardObserver`, `ScreenshotObserver`, `MediaObserver`) `CGImageSourceCreateThumbnailAtIndex` + `CGContext` ile yeniden yazıp `lockFocus()` kullanımlarını tamamen silmek; `NSWorkspace.shared.icon(forFile:)` çağrısını `@MainActor`'a almak.
  4. `MediaObserver.artworkCache` için max 256×256 px downsample uygulamak ve müzik kapandığında `lastMRArtworkData`/`lastMRArtworkImage` temizlemek.
  5. `ScreenshotObserver`: 1,0 sn klasör poller'ını ve ev dizini geneli `NSMetadataQuery`'yi kaldırıp `FSEventStream` + `screencaptureui` kapama tetikleyicisine odaklanmak; tüm paylaşılan set/sözlük erişimlerini tek seri kuyrukta veya senkron `barrier` içinde kilitleyip `_handledPaths` için maks 500 kayıt (LRU/FIFO) sınırı koymak.
- **Riskler / Dikkat Edilecekler:** `ClipboardObserver` panodan TIFF kopyalandığında PNG'ye çevirmek yerine `NSPasteboard` içine doğrudan diskteki/bellekteki sıkıştırılmış PNG `Data` koymak çok hızlıdır ve diğer uygulamalarla uyumludur.
- **Doğrulama Kriteri:** Pano geçmişine 8 adet 5K Retina ekran görüntüsü alındıktan sonra Activity Monitor bellek kullanımı 300+ MB yerine <60 MB bandında kalmalıdır.

---

### - [x] `F3.4` Pencere VRAM, Video, Observer ve Temp Dosya Sızıntılarının Kapatılması

- **Önem Derecesi & Kategori:** Yüksek · VRAM / Bellek / FD / Disk Sızıntısı
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Window/NotchWindowController.swift:992-1005, 2037-2055, 2128` · `DynamicNotch/Core/Notch/NotchPositionCalculator.swift:254-261`
  - `DynamicNotch/Core/Notch/NotchViewModel.swift:796-803, 2083-2132, 3530-3550`
  - `DynamicNotch/Features/AirPods/AirPodsVideoPlayerView.swift:11-84`
  - `DynamicNotch/Features/Clipboard/ClipboardView.swift:1722-1746` · `DynamicNotch/Observers/ScreenshotObserver.swift:657-666, 686-700, 751`
  - `DynamicNotch/Core/Notch/NotchContentRouter.swift:2133-2138` · `DynamicNotch/Features/Calendar/CalendarManager.swift:58, 359` · `DynamicNotch/Observers/TimerObserver.swift:43` · `DynamicNotch/Features/NowPlaying/SpotifyAPIService.swift:61`
- **Mevcut Sorun & Kök Neden:**
  - **Kalıcı 24–36 MB VRAM:** `NotchWindowController` `1160×660 pt` (**2320×1320 px @2x ≈ 12,2 MB/buffer**, çift/üçlü tamponlama ile **24–36 MB IOSurface VRAM**) pencereyi `hideToIdle()` (`:2037-2055`) anında yalnızca `opacity(0.0)` yapar ve **`window.orderOut(nil)` çağırmaz**; WindowServer pencere katmanını boşta da kalıcı tutar.
  - **`AirPodsVideoPlayerView` Video Sızıntısı (`:11-84`):** `dismantleNSView` ve `viewDidMoveToWindow()` yoktur; `playerLooper?.disableLooping()`, `player?.removeAllItems()` ve `playerLayer?.player = nil` çağrılmaz. Ayrıca `AVAsset(url:)` + `AVPlayerLooper` main thread'de senkron hazırlanır.
  - **Kalıcı Temp Dosyaları:** `` `$TMPDIR/DynamicNotchClipboard` `` (`ClipboardView.swift:1722-1746`), `Screenshot_Clipboard_*.png` (`ScreenshotObserver.swift:657-666`) ve OCR geçici PNG'leri (`NotchViewModel.swift:3530-3550`) hiç silinmez ve zamanla disk doldurur.
  - **Observer & Döngü Sızıntıları:**
    - `NotchWindowController.deinit` (`:992-1005`) `NSWorkspace.shared.notificationCenter.removeObserver(self)` çağırmaz (`:2128` sızar). Ayrıca `NotchViewModel` (`:796-803`) ile aynı `activeSpaceDidChangeNotification`'ı çift dinler.
    - `ScreenshotObserver.setupSpotlightQuery()` (`:686-700, 751`) block-tabanlı `addObserver` token'larını atar; `removeObserver(self)` onları silmediği için `query` sızar.
    - `CameraCaptureManager.sessionRuntimeError` (`NotchContentRouter.swift:2133-2138`) backoff/limit olmadan `startSession()` döngüsüne girebilir.
    - `NotchViewModel`'de `deinit` yoktur; `CalendarManager.alertedEventKeys`, `TimerObserver.dismissedTimerIDs` ve `SpotifyAPIService.likedTracksCache` süresiz büyür.
- **Uygulanacak Teknik Çözüm:**
  1. `NotchWindowController.hideToIdle()` sonunda kapanış animasyonu bittikten sonra `window.orderOut(nil)` çağırmak; içerik gösterileceğinde `orderFrontRegardless()` ve `pinWindowAcrossDesktops()` çağırmak (ve kilit ekranında gösterim gerekiyorsa yalnız görünürken aktif tutmak).
  2. `AirPodsVideoPlayerView`: `static func dismantleNSView` ile `disableLooping()`, `pause()`, `removeAllItems()`, `playerLayer?.player = nil` temizliği uygulamak; asset hazırlığını asenkron (`AVURLAsset` `loadValuesAsynchronously` / `load(.isPlayable)`) yapmak.
  3. Merkezi `TempFileJanitor` ile açılışta/kapanışta 24 saatten eski veya silinen pano öğelerine ait `` `$TMPDIR/DynamicNotchClipboard` ``, `Screenshot_Clipboard_*.png` ve OCR temp dosyalarını otomatik temizlemek (OCR temp dosyasını okuma biter bitmez `defer { try? FileManager.default.removeItem(...) }` ile silmek).
  4. `NotchWindowController.deinit`'e `NSWorkspace.shared.notificationCenter.removeObserver(self)` ekleyip çift `activeSpaceDidChangeNotification` aboneliğini tekilleştirmek; `ScreenshotObserver` block observer token'larını diziye saklayıp `stopWatching()` içinde tek tek kaldırmak; `CameraCaptureManager` hata yeniden denemesini maks 3 deneme + üstel backoff ile sınırlandırmak; `NotchViewModel`'e `deinit` eklemek ve sözlük/setlere üst limit koymak.
- **Riskler / Dikkat Edilecekler:** `window.orderOut(nil)` sonrası yeniden gösterimde `SkyLightSpaceBridge.attachToLockScreenSpace` ve görünürlük zamanlamasının ilk animasyon karesinde flicker yapmaması test edilmelidir (`orderFrontRegardless()` animasyon başlamadan hemen önce çağrılmalıdır).
- **Doğrulama Kriteri:** Boşta WindowServer bellek kullanımında pencere katmanı görünmemeli; AirPods kartı 10 kez açılıp kapandıktan sonra VideoToolbox/AVPlayer nesne sayısı Instruments *Leaks*/*Allocations*'da artmamalı; temp dizininde eski dosya kalmamalıdır.

---

### - [x] `F3.5` Uygulama Paketi (`.app`) ve Medya Boyutu Küçültme

- **Önem Derecesi & Kategori:** Orta–Yüksek · Paket Boyutu (~%40–50 Küçülme)
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Resources/Media/AirPods_Pro_1_Official.mov` (5.025.805 byte / 4,8 MB)
  - `DynamicNotch/Resources/Media/AirPods_Pro_2_Official.mov` (5.025.805 byte / 4,8 MB)
  - `DynamicNotch/Features/AirPods/AirPodsNotchAlertView.swift:67-69`
  - `DynamicNotch/Resources/AppIcon.icns` (1,9 MB) · `DynamicNotch/Resources/Assets.xcassets` (1,9 MB) · `DynamicNotch/Resources/whatsapp_icon.svg`
  - `DynamicNotch.xcodeproj/project.pbxproj:47-48, 209-210, 237, 812-822, 931-932`
- **Mevcut Sorun & Kök Neden:**
  - `AirPods_Pro_1_Official.mov` ve `AirPods_Pro_2_Official.mov` dosyalarının SHA-256 özeti **birebir aynıdır** (`14bdaac4f53cf3db1107acfc3d0a82f31e6d4c9a7de82f4c8a80bdbe216e3171`). Aynı 4,8 MB'lık dosya uygulama paketine **iki kez** kopyalanarak **9,6 MB** (21,2 MB paketin %45'i) yer kaplamaktadır. Ayrıca video çentik kartındaki küçük görüntü alanı için gereksiz derecede yüksek çözünürlük/bitrate içermektedir.
  - `DynamicNotch/Resources/AppIcon.icns` (1,9 MB) paketlenirken aynı boyutlu `Assets.xcassets` (1,9 MB, içinde `AppIcon.appiconset` + `SpotifyLogo.imageset`) ve `whatsapp_icon.svg` projede karmaşık/tutarsız kaynak yapısı oluşturmaktadır (`DynamicNotch.app/Contents/Resources` içinde `Assets.car` yok, sadece `AppIcon.icns` var).
- **Uygulanacak Teknik Çözüm:**
  1. Kopya `.mov` dosyalarından birini kaldırıp tek bir `AirPods_Pro_Official.mov` kullanmak (Pro 1 ve Pro 2 aynı videoyu kullanacaksa tek kaynak; ileride farklılaşacaksa ayrı asset).
  2. Mevcut `.mov` videosunu alfa kanalı korunarak çentik kartının gerçek render çözünürlüğüne (ör. 320–480 px genişlik, HEVC with Alpha veya optimize QuickTime) yeniden kodlayarak **~4,8 MB -> ~0,6–1,2 MB** bandına indirmek (**toplam ~8,5–9 MB tasarruf**).
  3. Tekil `Assets.xcassets` kullanımını netleştirip çift `AppIcon` kaynak kopyasını ve kullanılmayan kaynakları temizlemek.
- **Riskler / Dikkat Edilecekler:** Video yeniden kodlanırken alfa kanalı (saydam arka plan) ve `AirPodsVideoPlayerView` uyumu mutlaka doğrulanmalıdır (`ffmpeg`/`avconvert` ile HEVC-with-alpha veya Apple ProRes 4444/HEVC alfa profili).
- **Doğrulama Kriteri:** `DynamicNotch.app` boyutu ~21,2 MB'tan **~11–12 MB** seviyesine (DMG ~14,9 MB'tan **~7–8 MB** seviyesine) düşmeli; AirPods bağlanma animasyonu şeffaf arka planla pürüzsüz oynamalıdır.

---

### - [x] `F3.6` Release Build Ayarları, Logging ve `project.yml` Senkronizasyonu

- **Önem Derecesi & Kategori:** Orta · Binary Boyutu / Güvenlik / Build Hijyeni
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch.xcodeproj/project.pbxproj` (Release ayarları)
  - `project.yml` · `DynamicNotch/Info.plist` · `DynamicNotch/DynamicNotch.entitlements`
  - Tüm `print`/`NSLog` noktaları (49 adet, özellikle `ScreenshotObserver.swift`, `SpotifyAPIService.swift`, `MediaObserver.swift`, `NotchContentRouter.swift`)
- **Mevcut Sorun & Kök Neden:**
  - Release build ayarlarında `COPY_PHASE_STRIP = NO`, `STRIP_INSTALLED_PRODUCT` ve `DEAD_CODE_STRIPPING` ayarları aktif değil; tek mimari (`arm64`) çalıştırılabilir dosya `9,7 MB` boyutundadır.
  - Kod tabanında **49 adet `#if DEBUG` dışı `print` / `NSLog`** çağrısı Release sürümünde de çalışmaktadır (`SpotifyAPIService` URL/token callback logları, `ScreenshotObserver` 20+ emoji konsol logu, `MediaObserver` parça adları vb.). Bu hem CPU/logd I/O maliyeti yaratır hem de gizlilik/güvenlik riski doğurur.
  - `project.yml` ile `DynamicNotch/Info.plist` ve `DynamicNotch/DynamicNotch.entitlements` senkron değildir: `project.yml` içinde `CFBundleURLTypes` (`dynamicnotch://` Spotify OAuth callback), Desktop/Documents/Downloads/Calendars/Reminders/Camera kullanım açıklamaları ve `calendars`/`location` entitlement anahtarları eksiktir. Yanlışlıkla `xcodegen generate` çalıştırılırsa uygulama izinleri ve Spotify OAuth kırılır.
- **Uygulanacak Teknik Çözüm:**
  1. Xcode Release ayarlarında `DEAD_CODE_STRIPPING = YES`, `STRIP_INSTALLED_PRODUCT = YES` ve `COPY_PHASE_STRIP = YES` (dSYM ayrı tutulmaya devam ederek) etkinleştirmek.
  2. Tüm 49 `print`/`NSLog` satırını ya `#if DEBUG` içine almak ya da `os.Logger` (hassas veriler için `privacy: .private`) sistemine geçirmek.
  3. `project.yml` dosyasını mevcut `Info.plist` ve `DynamicNotch.entitlements` ile tam senkron hale getirmek (`CFBundleURLTypes`, tüm `NS*UsageDescription` anahtarları ve entitlement'lar).
- **Riskler / Dikkat Edilecekler:** `STRIP_INSTALLED_PRODUCT` açıldığında crash raporları için `DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym"` korunmalıdır.
- **Doğrulama Kriteri:** Release `DynamicNotch` binary boyutunun küçüldüğü doğrulanmalı; Release derlemede Console.app'te hassas `print`/`NSLog` akışı olmamalı; `project.yml` -> `xcodegen` kuru testinde izin/URL scheme kaybı olmamalıdır.

---

## 5. Faz 4 — Mimari Temizlik, Kod Tekrarı Giderme ve Modülerleştirme

İlk 3 fazdaki tüm performans ve kararlılık düzeltmeleri oturduktan sonra kod tabanını sürdürülebilir, hızlı derlenen ve test edilebilir bir yapıya kavuşturmak için uygulanacaktır.

### - [x] `F4.1` Merkezi `GlobalHotKeyCenter` (10 Carbon HotKey Manager Tekilleştirmesi)

- **Önem Derecesi & Kategori:** Orta · Mimari / Kod Tekrarı (~1.313 Satır) / Dispatch Verimliliği
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/App/AppDelegate.swift:25-34, 71-186`
  - 10 yönetici dosyası: `ClipboardHotKeyManager.swift`, `TimerHotKeyManager.swift`, `HideHotKeyManager.swift`, `KeyboardBrightnessHotKeyManager.swift`, `ExternalDriveHotKeyManager.swift`, `CalendarHotKeyManager.swift`, `HotspotHotKeyManager.swift`, `QuickNoteHotKeyManager.swift`, `QuickReminderHotKeyManager.swift`, `ScribbleHotKeyManager.swift`
- **Mevcut Sorun & Kök Neden:**
  - 10 ayrı `*HotKeyManager.swift` singleton'ı toplam **~1.313 satır** neredeyse birebir kopya Carbon `RegisterEventHotKey` / `InstallEventHandler` şablon kodu barındırır.
  - Her biri `GetApplicationEventTarget()` üzerine ayrı bir `InstallEventHandler` ekler; tek bir kısayol basıldığında Carbon olay zinciri 10 ayrı handler'ı ve 10 `GetEventParameter` çağrısını sırayla dolaşır. Ayrıca 4'ü aynı `'DNCH'` (`0x444E4348`) imzasını paylaşır.
- **Uygulanacak Teknik Çözüm:**
  1. Tek bir `GlobalHotKeyCenter` sınıfı oluşturup uygulama boyunca **yalnızca 1 kez** `InstallEventHandler(GetApplicationEventTarget(), ...)` kaydetmek ve olayları tek `[UInt32: () -> Void]` tablosundan benzersiz ID'lerle (1..N) dağıtmak.
  2. `ClipboardHotKeyManager` içindeki ek Cmd-hold `NSEvent` mantığını yalnız ilgili özelliğe özgü hafif bir eklenti olarak tutmak, diğer 9 dosyayı dekoratif enum/konfigürasyon listesine indirgemek.
- **Riskler / Dikkat Edilecekler:** `KeyboardBrightnessHotKeyManager` birden fazla key-code (F5/F6, Ctrl+Opt+Arrow + Shift hassas adımları) kaydettiği için `GlobalHotKeyCenter` çoklu ID kaydını ve toplu `unregister` desteğini desteklemelidir.
- **Doğrulama Kriteri:** Tüm global kısayollar (`⌥⇧V`, `⌥⇧T`, `⌥⇧H`, `⌥⇧E`, `⌥⇧C`, `⌥⇧P`, `⌥⇧N`, `⌥⇧R`, `⌥⇧W`, `⌥F5/F6`, `⌃⌥↑/↓`) eksiksiz çalışmalı ve `InstallEventHandler` çağrı sayısı 10'dan 1'e düşmelidir.

---

### - [x] `F4.2` ~2.200+ Satır Ölü / Kullanılmayan Kod Temizliği

- **Önem Derecesi & Kategori:** Orta · Bakım Kolaylığı / Derleme Hızı
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Notch/NotchContentRouter.swift:308-1038, 1612-1923, 2057-2091` (~1.077 satır eski radial/action view & `MuteAlertView`)
  - `DynamicNotch/Features/AirPods/AirPodsCardWindowController.swift` + `AirPodsCardView.swift` + `AirPodsCardViewModel.swift` (~708 satır — `AirPodsModel`/`AirPodsBattery`/`AirPodsAnimationPhase`/`AirPodsSpring` tipleri önce `AirPodsModels.swift`'e taşınmalı)
  - `DynamicNotch/Features/Clipboard/ClipboardView.swift:96-127, 179-204, 265-315, 415-464, 492-511, 722-747, 793-818, 918-953, 1027-1067, 1288-1350` (~400 satır yorumlanmış Liquid Glass kodu)
  - `DynamicNotch/Features/ControlCenter/ControlCenterManager.swift:173-218` (ölü v1 migrasyon kodu `buildMigratedLayoutFromV1` & key'ler)
  - `DynamicNotch/Core/Window/NotchSizeCalculator.swift:172-183` (`standbyExpandedSize`) · `DynamicNotch/UI/Components/NotchContainer.swift` (~80 satır yorumlu `useControlCenterGlassShell = false` kodu)
  - Kullanılmayan dosyalar: `BatteryViewModel.swift`, `BluetoothViewModel.swift`, `DownloadViewModel.swift`, `NetworkViewModel.swift`, `NotchWindowModel.swift`, `TransitionManager.swift`, `BadgeIconView.swift`, `DragDropMonitor.swift`, `SatelliteOrbWindowController.swift`, `SatelliteOrbViewModel.swift`, `InactiveClockTimerController.swift`, `InactiveClockTimerMonitor.swift` + `NotchPositionCalculator.swift:304-333` (`orbCanvasFrame`/`orbHitRect`)
- **Mevcut Sorun & Kök Neden:**
  - Kod tabanının yaklaşık %5'ini oluşturan ~2.200+ satır eski/yorumlanmış/hiç çağrılmayan kod hem Swift tip denetleyicisini yavaşlatmakta hem de geliştiricilerin yanlış dosyaları düzenlemesine yol açmaktadır (ör. `SatelliteOrbWindowController` ile `NotchContainer` içi uydu orb karıştırılması veya `AirPodsCardView` ile `AirPodsNotchAlertView`).
- **Uygulanacak Teknik Çözüm:**
  1. Yukarıdaki tüm dosyaları/blokları (önce aktif kullanılan `AirPodsModel` vb. veri modellerini ayırarak) kontrollü şekilde projeden ve `project.pbxproj` / `project.yml` referanslarından kaldırmak.
  2. `InactiveClockTimer*` gibi yalnız protokol uyumu veya preview için duranlar varsa derleme kontrolü sonrası silmek ya da aktif preview/test hedefine almak.
- **Riskler / Dikkat Edilecekler:** Silme öncesi her sembol için `grep` ile dinamik/`#if DEBUG` referans kontrolü yapılmalı; `AirPodsCardViewModel.swift` içindeki aktif `AirPodsModel`, `AirPodsBattery`, `AirPodsAnimationPhase`, `AirPodsSpring` tipleri silinmeden ayrı dosyaya çıkarılmalıdır.
- **Doğrulama Kriteri:** Temizlik sonrası clean `xcodebuild` (Debug & Release) hatasız tamamlanmalı ve tüm aktif özellikler/simülasyonlar çalışmalıdır.

---

### - [x] `F4.3` Core God-Object Ayrıştırması (`NotchViewModel`, `NotchWindowController`, `NotchContainer`, `NotchSizeCalculator`)

- **Önem Derecesi & Kategori:** Orta · Mimari / Compile-Time & Test Edilebilirlik
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Notch/NotchViewModel.swift` (4.057 satır)
  - `DynamicNotch/Core/Window/NotchWindowController.swift` (2.279 satır; `SkyLightSpaceBridge` L111–910)
  - `DynamicNotch/UI/Components/NotchContainer.swift` (1.494 satır; 6 adet `switch displayedContent` L76–374)
  - `DynamicNotch/Core/Window/NotchSizeCalculator.swift` (746 satır)
- **Mevcut Sorun & Kök Neden:**
  - `NotchViewModel` (4.057 satır) gözlemci sahipliği, öncelik kuyruğu, pencere animasyon koreografisi, çoklu ekran/Mission Control durumu, 15+ ayar bayrağı, OCR `Process` çalıştırma ve 25+ simülasyon metodunu tek sınıfta toplar.
  - `NotchWindowController.swift` içine 780 satırlık `SkyLightSpaceBridge` gömülüdür. `NotchContainer.swift` aynı `switch viewModel.displayedContent` bloğunu 6 kez tekrarlar (topEarRadius, bottomCornerRadius, capsuleCornerRadius, topPadding, bottomPadding, shadow/border). `NotchSizeCalculator` her çağrıda yeni `NSFont.systemFont(...)` üretir ve `QuickActionMenuGeometryEngine` kodunu içinde taşır.
- **Uygulanacak Teknik Çözüm:**
  1. `NotchViewModel`'i sorumluluklara ayırmak: `NotchPresentationStore` (boyut/durum), `LiveActivityCoordinator`, `AlertPriorityQueue`, `NotchSettingsStore` ve `#if DEBUG NotchSimulationController`.
  2. `SkyLightSpaceBridge`'i `Core/Window/SkyLightSpaceBridge.swift` dosyasına çıkarmak.
  3. `NotchContainer.swift` içindeki 6 ayrı `switch` bloğunu tek bir `ContentPresentationSpec` veri tablosu/struct'ında toplamak.
  4. `NotchSizeCalculator` içinde `NSFont` örneklerini `static let` olarak önbelleğe almak ve `QuickActionMenuGeometryEngine`'i ayrı dosyaya taşımak.
- **Riskler / Dikkat Edilecekler:** Modülerleştirme sırasında SwiftUI view'ların hangi store'u gözlemlediği netleştirilmeli ki Faz 2'de kazanılan gereksiz redraw engeli korunabilsin.
- **Doğrulama Kriteri:** Her Core dosyasının <600–800 satır bandına inmesi, artımlı (incremental) derleme sürelerinin kısalması.

---

### - [x] `F4.4` Control Center (12.588 Satır) Modülerleştirme

- **Önem Derecesi & Kategori:** Orta · Mimari / Swift Tip Denetleyici Hızı / Kod Tekrarı
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Features/ControlCenter/ControlModuleTileView.swift` (4.795 satır)
  - `DynamicNotch/Features/ControlCenter/ControlCenterCatalogSheet.swift` (2.858 satır; `CatalogProportionalPreviewTile` L1555–2858)
  - `DynamicNotch/Features/ControlCenter/ControlCenterGridView.swift` (2.467 satır)
  - `DynamicNotch/Features/ControlCenter/ControlCenterManager.swift` (1.104 satır)
- **Mevcut Sorun & Kök Neden:**
  - `ControlModuleTileView.swift` (4.795 satır) içinde 36+ `private struct` ve 22 dallı dev `standardTileBody` (`L100-394`, 5 katmanlı `_ConditionalContent` generic ağacı) barındırır; Swift tip denetleyicisini ciddi yavaşlatır.
  - `ControlCenterGridView` içinde 45 satırlık 5-katmanlı Liquid Glass popup kabuğu **3 kez**, kapatma butonu **3 kez**, context-menu blokları **2 kez** kopyalanmıştır; `SpacesTileContent` (`L4185-4519`) ortak header ve bar bileşenlerini tekrar yazar; slider icon/observer sarmalayıcıları **3 kez** tekrarlanmıştır; `CatalogProportionalPreviewTile` (1.303 satır) canlı karoların statik taklitlerini 14×4 switch ile kopyalar.
  - `ControlCenterManager.swift` 4 bağımsız `ObservableObject` sınıfını tek dosyada tutar.
- **Uygulanacak Teknik Çözüm:**
  1. `ControlModuleTileView.swift`'i modül gruplarına bölmek (`Tiles/MediaTileView.swift`, `SliderTilesView.swift`, `ConnectivityTileView.swift`, `CalendarTileView.swift`, `SpacesTileView.swift`, `ShortcutsTileView.swift` vb.).
  2. Ortak `ControlCenterPopupShell`, `PopupCloseButton` ve `SliderControlWrapper` bileşenlerini çıkararak 3× kopya kodları silmek; `SpacesTileContent` içinde `AppleTileCardHeader` / `AppleHorizontalBarShell` kullanmak.
  3. `CatalogProportionalPreviewTile` bileşenini ayrı dosyaya çıkarmak ve mümkün olan önizlemeleri veri-güdümlü ortak renderer ile çizmek.
  4. `ControlCenterManager.swift` içindeki `KeepAwakeManager`, `AppearanceControlManager` ve `ShortcutsWidgetManager`'ı kendi dosyalarına ayırmak.
- **Riskler / Dikkat Edilecekler:** `private struct` görünümler ayrı dosyalara taşınırken erişim belirleyicileri `internal` (veya `@MainActor` uyumlu) yapılmalıdır.
- **Doğrulama Kriteri:** Control Center üzerinde bir dosya düzenlendiğinde Xcode derleme süresi düşmeli ve tüm ızgara/katalog/düzenleme modları eksiksiz çalışmalıdır.

---

### - [x] `F4.5` `NotchContentRouter.swift` (2.769 Satır), `MediaObserver.swift` (2.265 Satır) ve Composer Tekrarları

- **Önem Derecesi & Kategori:** Orta · Mimari / Kod Tekrarı
- **İlgili Dosyalar & Satırlar:**
  - `DynamicNotch/Core/Notch/NotchContentRouter.swift` (2.769 satır; `CameraCaptureManager` L2095–2473)
  - `DynamicNotch/Observers/MediaObserver.swift` (2.265 satır)
  - `DynamicNotch/Features/QuickNote/QuickNoteComposerView.swift` & `DynamicNotch/Features/QuickReminder/QuickReminderComposerView.swift` (~140 satır `KeyInterceptingTextView` tekrarı)
- **Mevcut Sorun & Kök Neden:**
  - `NotchContentRouter.swift` yalnız 304 satırlık yönlendirici olmasına karşın içine tüm `CameraCaptureManager` AVFoundation motorunu ve onlarca bağımsız kart görünümünü gömmüştür.
  - `MediaObserver.swift` (2.265 satır) MediaRemote C-köprüsü, AppleScript Spotify/Music sorguları, tarayıcı YouTube tespiti/HTML scraping ve kapak önbelleğini tek dosyada karıştırır.
  - `QuickNoteComposerView` ve `QuickReminderComposerView` neredeyse aynı `NSScrollView`/`NSTextView` sarmalayıcısını (`KeyInterceptingTextView` vs `KeyInterceptingReminderTextView`) birebir kopyalar.
- **Uygulanacak Teknik Çözüm:**
  1. `CameraCaptureManager` ve `CameraMirrorView`'i `DynamicNotch/Features/CameraMirror/` altına taşımak; router içindeki satır içi kartları kendi feature klasörlerine ayırmak.
  2. `MediaObserver`'ı `MediaRemoteEngine`, `AppleScriptMediaBridge`, `YouTubeBrowserDetector` ve `ArtworkThumbnailCache` alt bileşenlerine ayırmak.
  3. Ortak `NotchKeyInterceptingTextEditor` bileşenini `UI/Components/` altında tekilleştirmek.
- **Riskler / Dikkat Edilecekler:** `MediaObserver` alt bileşenlerine ayrılırken Faz 1'de kurulan seri durum/AppleScript koruma sınırları bozulmamalıdır.
- **Doğrulama Kriteri:** `NotchContentRouter` <400 satır saf yönlendiriciye dönüşmeli; Hızlı Not ve Anımsatıcı metin alanlarında `Enter`/`Esc`/Shift+Enter davranışı birebir korunmalıdır.

---

## 6. Ölçüm, Kıyaslama (Benchmark) ve Doğrulama Protokolü

Her faz tamamlandığında iyileşmelerin somut rakamlarla doğrulanması için aşağıdaki ölçüm protokolü uygulanmalıdır:

| Metrik | Araç / Komut | Mevcut Taban (Baseline) | Hedef (Faz 1–3 Sonrası) |
|---|---|---|---|
| **Boşta Timer Wakeup** | Instruments *System Trace* / `powermetrics --samplers tasks` (60 sn boşta) | ~27,6 wakeup/sn (~99.000+/saat) | **< 1,0 wakeup/sn** |
| **Boşta Subprocess** | `pgrep -fl "ipconfig\|networksetup\|lsof\|log stream"` + `execsnoop` | 7/24 `log stream` + 2.400/saat ağ komutu | **0 sürekli alt süreç, 0 boşta ağ komutu** |
| **Boşta / Oynatmada CPU & Enerji** | Activity Monitor *Energy Impact* (5 dk ortalama) | Yüksek (20 Hz `.userInteractive` + 30–60 FPS gizli `TimelineView`) | Boşta **<%0,2 CPU**, oynatmada yalnız görünür bileşen yükü |
| **Thread Safety (Race)** | Xcode Scheme -> Diagnostics -> **Thread Sanitizer (TSan)** | `MediaObserver`, `DownloadObserver`, `KeyboardBrightness`, `Calendar` yarışları | **0 TSan uyarısı** |
| **RAM & VRAM Ayak İzi** | Activity Monitor *Memory* + `leaks DynamicNotch` + Instruments *Allocations* | 150–400+ MB (8 pano görseli + 25 kapak) + 24–36 MB kalıcı pencere VRAM | **< 60–90 MB** toplam RAM, boşta **0 pencere VRAM**, 0 leak |
| **Uygulama & Binary Boyutu** | `du -sh DynamicNotch.app` & `ls -lh DynamicNotch.app/Contents/MacOS/DynamicNotch` | **21,2 MB** `.app` (`9,7 MB` binary + `9,6 MB` `.mov`) | **~11–12 MB** `.app` (strip + tek optimize `.mov`) |
| **Release Derleme Doğrulaması** | `xcodebuild -project DynamicNotch.xcodeproj -scheme DynamicNotch -configuration Release clean build` | Hatasız ancak strip kapalı & dev dosya compile yükü | Hatasız, daha hızlı clean & incremental build |

### Faz Sonrası Hızlı Terminal Kontrolleri

```bash
# 1. Boşta çalışan yetim / sürekli alt süreç kontrolü (0 sonuç beklenir)
pgrep -fl "ipconfig|networksetup|lsof|log stream"

# 2. Geçici dosya sızıntısı kontrolü
ls -la "${TMPDIR}DynamicNotchClipboard" 2>/dev/null || true
find "${TMPDIR}" -maxdepth 1 -name "Screenshot_Clipboard_*" -o -name "dynamicnotch_*"

# 3. Uygulama ve binary boyut kontrolü
du -sh ./DynamicNotch.app
ls -lh ./DynamicNotch.app/Contents/MacOS/DynamicNotch ./DynamicNotch.app/Contents/Resources/

# 4. Bellek sızıntısı (leaks) hızlı kontrolü (Debug/Release çalışırken)
leaks DynamicNotch
```
