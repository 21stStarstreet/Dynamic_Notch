# DynamicNotch — Apple Borderless Tinted Capsule Fazlı Dönüşüm Planı (`button_upgrade.md`)

Bu belge, projedeki tüm uygun butonların **[apple-tinted-capsule-button Skill](.agents/skills/apple-tinted-capsule-button/SKILL.md)** şartnamesine göre **Faz 1 – Faz 4** halinde dönüştürülmesi için ayrıntılı uygulama planıdır.

> **Kapsam Kuralı:** Bu doküman yalnızca teknik planlama/takip amacı taşır. Uygulamaya geçildiğinde her faz bağımsız derlenip doğrulanacaktır.

---

## 0. Değişmez Tasarım Kuralları (Skill Özeti)

Her fazdaki her buton değişikliği, [SKILL.md](.agents/skills/apple-tinted-capsule-button/SKILL.md) içinde tanımlanan aşağıdaki 5 zorunlu şarta uymalıdır:

1. **Çerçevesiz Sadelik (Zero Stroke & No Outer Shadow):**
   - Siyah çentik yüzeyi üzerinde buton kenarlığı (`0pt` stroke) ve dış neon gölge kullanılmaz. Sınır algısı yalnızca yarı saydam renkli dolgu ile verilir.
2. **Ters Kontrast Renk Mekaniği (`Borderless Tinted Fill`):**
   - Arka plan her zaman koyu/yarı saydam ton, metin ve ikon ise canlı sistem rengidir:
     - **`.primary`:** `#0A84FF` (`0.04, 0.52, 1.00`) — Rest `0.24` / Hover `0.33` / Pressed `0.40`
     - **`.destructive`:** `#FF453A` (`1.00, 0.27, 0.23`) — Rest `0.22` / Hover `0.31` / Pressed `0.38`
     - **`.success`:** `#30D158` (`0.19, 0.82, 0.35`) — Rest `0.21` / Hover `0.30` / Pressed `0.36`
     - **`.warning`:** `#FF9F0A` (`1.00, 0.62, 0.04`) — Rest `0.22` / Hover `0.30` / Pressed `0.36`
     - **`.neutral`:** `.white` dolgu (`0.12 / 0.19 / 0.25`) + `.white.opacity(0.92)` yazı
     - **`.custom(Color)` *(Faz 1.0 ile eklenecek)*:** Marka/özellik renginde (Spotify yeşili, Notes amberi, Kestirme moru) aynı koyu dolgu (`0.23 / 0.32 / 0.38`) + canlı sistem ön planı
3. **Yazı – Kenar Boşluğu ve Uç-Kavis Koruma Kuralı (`End-Cap Clearance`):**
   - Kapsülün iki ucunda `R_cap = H / 2` yarıçaplı yarım daire bulunur. Yazı ve ikon hiçbir zaman kavisli alana temas etmemelidir:
     $$P_h \ge \max(H \times 0.52,\; 18\text{ pt}) \quad (\text{ikon varsa } +2\text{ pt})$$
   - **Dikey Oran:** $H \approx 2.6\times\text{–}2.9\times \text{fontSize}$:
     - **`.hero`:** `H = 42–44 pt`, `fontSize = 14–15 pt .semibold`, $P_h \ge 22\text{ pt}$
     - **`.standard`:** `H = 36 pt`, `fontSize = 13 pt .semibold`, $P_h \ge 20\text{ pt}$
     - **`.compact`:** `H = 32 pt`, `fontSize = 12 pt .semibold`, $P_h \ge 18\text{ pt}$
     - **`.mini` *(sıkışık satır içi araç çubukları için ek ölçek)*:** `H = 26–28 pt`, `fontSize = 11 pt .semibold`, $P_h \ge 14\text{–}15\text{ pt}$
   - **Tek Satır & Oran Koruması:** `.lineLimit(1)`, `.minimumScaleFactor(0.88)`, ikonda `spacing: 5–6 pt` & `iconSize = fontSize - 1.5`, kısa kelimelerde `width ≥ 2.8 × H`, ikili butonlarda `.frame(maxWidth: .infinity)`.
   - **Gestalt Boşluk Hiyerarşisi:** İki buton arası boşluk ($G = 10\text{–}12\text{ pt}$) < pencere yan/alt iç boşluğu ($M = 14\text{–}16\text{ pt}$).
4. **Eş Merkezli (Concentric) Çentik Matematiği:**
   $$R_{\text{outer}} = \left(\frac{H}{2}\right) + M$$
   - Fiziksel Çentik modunda yatay dış padding `topEarRadius + M`, Floating Island modunda tüm kenarlarda eşit `M` korunur ([NotchPresentationSpec.swift](DynamicNotch/UI/Components/NotchPresentationSpec.swift) ve [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift)).
5. **Mikro-Etkileşim & Haptik:**
   - Hover geçişi `.easeOut(duration: 0.16)`, basma `scaleEffect(0.965)` (`0.94` daireselde) + `.spring(response: 0.22, dampingFraction: 0.78)` ve tıklamada `NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)`.

---

## Tamamlanan Pilot (Referans)

- **[AppleTintedCapsuleButton.swift](DynamicNotch/UI/Components/AppleTintedCapsuleButton.swift)** — Ortak `AppleTintedCapsuleButton`, `AppleTintedIconCircleButton`, `AppleTintedCapsuleRole`, `AppleTintedCapsuleSize` bileşenleri.
- **[DesktopSpacesSwitcherView.swift](DynamicNotch/Features/Spaces/DesktopSpacesSwitcherView.swift)** — Geri butonu (`28pt` daire), erişilebilirlik hapı (`.warning / .compact`), ekran sekmeleri (`28pt`, `15pt` yatay padding), masaüstü kart satırları (sıfır stroke, eş merkezli `28×28` rozet) ve **`Mission Control'ü Aç`** butonu (`.primary / .hero` `44pt`, `24pt` yatay padding) canlı uygulanmış durumdadır.

---

## Faz 1 — Ortak Bileşen Genişletmesi, Diyaloglar, İzin Kartları ve Onboarding (`Durum: Tamamlandı`)

**Hedef:** Kullanıcıyla doğrudan karar/onay diyaloğu kuran ana kartları ("Exit / Continue" görsel diline en yakın grup) eksiksiz geçirmek ve `AppleTintedCapsuleButton`'u tüm fazlara yetecek esnekliğe kavuşturmak.

### Adım 1.0 — Ortak Bileşenin Genişletilmesi ([AppleTintedCapsuleButton.swift](DynamicNotch/UI/Components/AppleTintedCapsuleButton.swift))
- `AppleTintedCapsuleRole` içine **`case custom(Color)`** ekle (Spotify yeşili, Apple Notes amberi, Kestirmeler moru ve takvim toplantı platformu renkleri için).
- `AppleTintedCapsuleSize` içine satır içi dar alanlar ve HUD çıktıları için **`case mini`** (`height: 28`, `fontSize: 11`, `horizontalPadding: 15` → `15pt > H/2 = 14pt` end-cap clearance) ekle.
- `AppleTintedCapsuleButton` parametrelerini genişlet:
  - `trailingSystemImage: String? = nil` (`Sürdür ->`, `İzinlere Geç ->`, `Başla ✓` için).
  - `isLoading: Bool = false` (`ProgressView` gösterimi — `QuickNote`, `QuickReminder` için).
  - `isDisabled: Bool = false` (devre dışı iken tıklama kapalı, arka plan soluk nötr `0.06`, ön plan `.white.opacity(0.28)`).
  - Dönen yenileme ikonu (`HotspotCardView`) veya özel sol görünüm için opsiyonel generic `LeadingContent` / `@ViewBuilder` desteği ya da `AppleTintedCapsuleStyle` yapılandırması.

### Adım 1.1 — Onboarding Kartları ([OnboardingNotchView.swift](DynamicNotch/Features/Onboarding/OnboardingNotchView.swift#L108-L187) & [OnboardingStep.swift](DynamicNotch/Features/Onboarding/OnboardingStep.swift#L54-L119))
- **Mevcut:** `bottomActionBar` içindeki ikincil (`Geç`, `Atla`, `Ayarları Aç`, `Telegram'a Katıl`) ve birincil (`Sürdür`, `İzinlere Geç`, `Başla`) butonlar `28pt` yükseklik, `1pt` beyaz stroke, `14–16pt` padding ve birincilde parlak degrade + dış gölge (`shadow radius: 6`) kullanıyor.
- **Yapılacaklar:**
  1. `hoveredButton` state ve elle yazılmış `RoundedRectangle` + `stroke` + `shadow` bloklarını kaldır.
  2. İkincil buton: `fillsWidth: false`, `size: .compact` (`32pt`, `P_h = 18pt`), `.welcome` / `.shortcuts` için `.neutral` (veya `.welcome`'da `"Geç"` için isteğe bağlı `.neutral`), `.permissions` (`Ayarları Aç`) için `.neutral` / `.primary`.
  3. Birincil buton: `fillsWidth: false`, `size: .compact` (`32pt`, `P_h = 20pt`), `trailingSystemImage: step != .community ? "arrow.right" : "checkmark"`, `role: .custom(step.accentColor)` (koyu renk tonlu dolgu + canlı `step.accentColor` metin/ikon, `0pt` stroke).
  4. **Geometri:** Butonlar `28 -> 32pt` büyüdüğü için [OnboardingStep.swift](DynamicNotch/Features/Onboarding/OnboardingStep.swift#L110-L119) yüksekliğini `+4pt` (`182 -> 186pt`, `196 -> 200pt`) ve [NotchPresentationSpec.swift](DynamicNotch/UI/Components/NotchPresentationSpec.swift#L84) alt köşe yarıçapını `24pt -> 30pt` (`16 + 14`) olarak güncelle; sayfa noktalarının (`paginationDots`) iki buton arasında ortalanmış kalmasını sağla.

### Adım 1.2 — Kısayol Eğitmeni Tamamlama & Yön Okları ([InteractiveShortcutTrainerView.swift](DynamicNotch/Features/Onboarding/InteractiveShortcutTrainerView.swift#L314-L340), [L464-L525](DynamicNotch/Features/Onboarding/InteractiveShortcutTrainerView.swift#L464-L525))
- **Mevcut:** Kutlama ekranında **`Tüm kısayolları kopyala`** ve **`Geç`** butonları (`28pt`, `1pt` stroke, `Geç`'te dolu yeşil degrade + gölge, `13–16pt` padding); kart üzerinde `chevron.left` / `chevron.right` yön okları (`L314-L340`).
- **Yapılacaklar:**
  1. `Tüm kısayolları kopyala`: `AppleTintedCapsuleButton`, `size: .compact` (`32pt`), kopyalanınca `role: .success`, normalde `role: .neutral`, `systemImage: isCopied ? "checkmark" : "doc.on.doc"`, `fillsWidth: false`.
  2. `Geç`: `AppleTintedCapsuleButton(title: "Geç", trailingSystemImage: "arrow.right", role: .success, size: .compact, fillsWidth: false)` (`1pt` stroke ve gölge kaldırılır).
  3. Mini gezinme oklarını (`L314-L340`) daire dokunma alanı netleştirilmiş hafif `AppleTintedIconCircleButton(diameter: 24)` yapısına uyarla.

### Adım 1.3 — Spotify İzin Kartı ([AccessibilityPermissionAlertView.swift](DynamicNotch/Features/NowPlaying/AccessibilityPermissionAlertView.swift#L204-L281))
- **Mevcut:** **`İzin Ver`** (parlak Spotify yeşil degrade + siyah yazı + `0.8pt` stroke + gölge) ve **`Vazgeç`** (gri degrade + `0.8pt` stroke), ikisi de `32pt` yükseklik, sıfır ek yatay padding, ikincil buton sağda.
- **Yapılacaklar:**
  1. Apple HIG ve referans görseldeki ikili düğme düzenine uygun şekilde **sola `Vazgeç` (`.neutral` veya `.destructive`)**, **sağa `İzin Ver` (`.custom(spotifyGreen)`)** koy (veya kullanıcı solda onay isterse sırayı koruyup rolleri uygula — varsayılan HIG: sol ikincil, sağ birincil).
  2. Her iki buton `AppleTintedCapsuleButton(..., size: .standard)` (`36pt`, `fillsWidth: true`, `P_h = 20pt`, `0pt` stroke, gölgesiz); Spotify yeşilinde koyu yeşil dolgu + canlı `#1ED760` metin (`black` metin yerine).
  3. **Geometri:** [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L285-L287) (`276×184` floating / `276×180` notched) ve [NotchPresentationSpec.swift](DynamicNotch/UI/Components/NotchPresentationSpec.swift#L74) (`bottomCornerRadius: 26 -> 34pt` veya yan margin `22 -> 16pt` ile $18 + 16 = 34\text{ pt}$) eş merkezli hizalanır; uzun `"İzin Ver"` / `"Vazgeç"` metinleri `276pt` genişlikte `P_h = 20pt` ile taşmadan kalır (`(276 - 32 - 10) / 2 = 117pt > 2.8 × 36 = 100.8pt`).

### Adım 1.4 — İnternet Yok Diyaloğu ([NoInternetAlertView.swift](DynamicNotch/Features/Network/NoInternetAlertView.swift#L124-L182))
- **Mevcut:** `30pt` `RoundedRectangle(cornerRadius: 10)` + `0.5pt` stroke (**`Tamam`** nötr cam, **`Ağ Ayarları`** mavi dolu degrade).
- **Yapılacaklar:**
  1. `isHoveringOK` / `isHoveringSettings` state'lerini kaldır.
  2. `HStack(spacing: 10)` içinde:
     - Sol: `AppleTintedCapsuleButton(title: okText, role: .neutral, size: .standard)` (`Tamam` / `OK`)
     - Sağ: `AppleTintedCapsuleButton(title: settingsText, systemImage: "wifi", role: .primary, size: .standard)` (`Ağ Ayarları` / `Network Settings`)
  3. **Geometri Güncellemesi (yalnızca `.noInternet`):**
     - `NoInternetAlertView` toplam içerik yüksekliği: `40 + 12 + 36 = 88 pt` (veya `.compact` `32pt` seçilirse `40 + 10 + 32 = 82 pt`; tam eş merkezli kapsül için **`36pt` + `bottomCornerRadius = 32pt`** önerilir: $18 + 14 = 32\text{ pt}$!).
     - [NotchPresentationSpec.swift](DynamicNotch/UI/Components/NotchPresentationSpec.swift#L80): `.noInternet` `bottomCornerRadius: 24 -> 32pt`.
     - [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L257-L260) & [L573-L574](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L573-L574): `intrinsicSize` `(352, 112)` (`10 + 88 + 14`) ve `floatingSize` `(380, 116)` (`88 + 28`); `352pt` genişlikte her buton `(352 - 10)/2 = 171pt` olur — `"Ağ Ayarları"` ikonuyla birlikte `P_h = 22pt` kuralını rahatlıkla karşılar.

### Adım 1.5 — Kişisel Erişim Noktası Kartı ([HotspotCardView.swift](DynamicNotch/Features/Hotspot/HotspotCardView.swift#L133-L183))
- **Mevcut:** `30pt` `RoundedRectangle(cornerRadius: 10)` + `0.5pt` stroke (**`Yenile`** nötr, **`Ağ Ayarları`** yeşil stroke veya mavi dolu degrade).
- **Yapılacaklar:**
  1. `HStack(spacing: 10)` içinde iki eşit genişlikli `36pt` (`Capsule`) borderless buton:
     - Sol **`Yenile`**: `.neutral` koyu dolgu + `.white.opacity(0.92)`, dönen `refreshIconView` (`.symbolEffect(.rotate.clockwise)`) korunur, `0pt` stroke, `P_h = 22pt`.
     - Sağ **`Ağ Ayarları`**: bağlıyken `.success` (`#30D158` koyu yeşil dolgu + canlı yeşil metin/ikon), değilken `.primary` (`#0A84FF` koyu mavi dolgu + canlı mavi metin/ikon), `0pt` stroke, `P_h = 22pt`.
  2. **Geometri Güncellemesi (yalnızca `.hotspot`):**
     - `HotspotCardView` yüksekliği: `22 + 10 + 56 + 12 + 36 = 136 pt`.
     - [NotchPresentationSpec.swift](DynamicNotch/UI/Components/NotchPresentationSpec.swift#L80): `.hotspot` `bottomCornerRadius: 24 -> 32pt` ($18 + 14 = 32\text{ pt}$).
     - [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L273-L277) & [L734-L737](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L734-L737): `intrinsicSize` `(rawWidth, 160)` (`10 + 136 + 14`) ve `floatingSize` `136 + 28 = 164pt`.

### Adım 1.6 — Takvim & Anımsatıcılar Kartı ([CalendarEventView.swift](DynamicNotch/Features/Calendar/CalendarEventView.swift#L382-L470), `CalendarActionButton` [L746-L795](DynamicNotch/Features/Calendar/CalendarEventView.swift#L746-L795))
- **Mevcut:** `CalendarActionButton`, alt dock'taki tüm butonları `30pt` `RoundedRectangle(cornerRadius: 10)` + `0.5pt` stroke ve aksanlı durumlarda parlak dolgu + beyaz yazı ile çiziyor.
- **Yapılacaklar:**
  1. `CalendarActionButton` gövdesini `AppleTintedCapsuleButton` (`.neutral` veya `.custom(accentColor)`, `size: .compact` `32pt` — çünkü alt şerit varken üst alanla dengeli kalmalı, `0pt` stroke) ile değiştir; `HStack(spacing: 10)`.
  2. `end-cap clearance` doğrulaması: En uzun etiketler (`"Anımsatıcılar'da Aç"`, `"Google Meet'a Katıl"`, `"Yeni Anımsatıcı"`) için minimum kart genişliğini (`NotchSizeCalculator.swift` `L717/L724`) `332pt -> 348pt` alt sınırına çek ki her buton en az `169pt` genişliğe sahip olsun ve `P_h = 18–20pt` ile taşma/kısaltma oluşmasın.
  3. **Geometri & Eş Merkezli Dikkat Notu:** `nextUpcoming == nil` iken alt kenarda aksiyon kapsülleri durduğu için [NotchPresentationSpec.swift](DynamicNotch/UI/Components/NotchPresentationSpec.swift#L102) alt köşe yarıçapı `24 -> 30pt` ($16 + 14 = 30\text{ pt}$), `nextUpcoming != nil` iken alt kenardaki tıklanabilir şeritle çakışmaması için yükseklikler (`142 / 180` -> `144 / 182`) kontrol edilir.

### Faz 1 Doğrulama Kapısı
- [SKILL.md](.agents/skills/apple-tinted-capsule-button/SKILL.md) 7 maddelik checklist kontrolü (sıfır stroke, end-cap clearance, $H/\text{font}$, eşit en, eş merkezli alt köşe).
- `Debug` ve `Release` `xcodebuild` sıfır Swift hatası ve sıfır Swift uyarısı ile geçmelidir.

---

## Faz 2 — Kompozitörler (Composer) ve Yardımcı Modal Aksiyonları (`Durum: Tamamlandı`)

**Hedef:** Metin/çizim kompozitörlerinin alt aksiyonlarını, seçim çiplerini ve izin uyarılarını aynı çerçevesiz kapsül sistemine geçirmek; devre dışı (`canSave == false`) ve klavye kısayol ipucu ergonomi dengesini bozmamak.

### Adım 2.1 — Hızlı Not Kompozitörü ([QuickNoteComposerView.swift](DynamicNotch/Features/QuickNote/QuickNoteComposerView.swift#L151-L226))
- **Mevcut:** **`Vazgeç`** (`11pt` padding) ve **`Kaydet`** (`13pt` padding, koyu yazı + parlak amber degrade + `1pt` üst ışık stroke + gölge).
- **Yapılacaklar:**
  1. `Vazgeç` → `AppleTintedCapsuleButton(title: isTurkish ? "Vazgeç" : "Cancel", role: .neutral, size: .mini, fillsWidth: false)` (`28pt`, `P_h = 15pt`, `0pt` stroke).
  2. `Kaydet` → `AppleTintedCapsuleButton(..., systemImage: "checkmark", role: .custom(notesAmberStart), size: .mini, fillsWidth: false, isLoading: isSaving, isDisabled: !canSave)` (`28pt`, `P_h = 17pt`, etkinken koyu amber dolgu + canlı altın-amber `#FAB247` yazı/tik, `0pt` stroke ve gölgesiz).
  3. Sol taraftaki `esc vazgeç` ipucuyla yan yana sıkışmamak için `NotchSizeCalculator` (`352pt` raw width) içinde metin sığma kontrolü yap (`Vazgeç` + `Kaydet` toplam eni + `esc vazgeç` < `352pt`).

### Adım 2.2 — Hızlı Anımsatıcı Kompozitörü ([QuickReminderComposerView.swift](DynamicNotch/Features/QuickReminder/QuickReminderComposerView.swift#L211-L346))
- **Mevcut:** **`esc vazgeç`** (`horizontal: 6` çok dar), **`Kaydet`** (`25pt` yükseklik, dolu mavi degrade + `0.75pt` stroke + gölge) ve **`quickChip`** (`Bugün`, `Yarın`, `Önemli` — `0.6–0.8pt` stroke, `horizontal: 7` dar padding).
- **Yapılacaklar:**
  1. `Kaydet` → `AppleTintedCapsuleButton(title: ..., systemImage: "checkmark", role: .primary, size: .mini, fillsWidth: false, isLoading: isSaving, isDisabled: !canSave)` (`28pt`, `0pt` stroke).
  2. `Vazgeç` → İç içe `esc` kutusu karmaşası yerine temiz `AppleTintedCapsuleButton(title: isTurkish ? "Vazgeç" : "Cancel", role: .neutral, size: .mini, fillsWidth: false)` (klavye `esc` kısayolu zaten `NotchKeyInterceptingTextEditor` üzerinden çalışmaya devam eder, tooltip ile belirtilir).
  3. `quickChip` (`Bugün`, `Yarın`, `Önemli`):
     - `ZStack` içindeki tüm `stroke` katmanlarını kaldır.
     - Seçili değilken: `.white.opacity(0.09)` dolgu + `.white.opacity(0.76)` metin; seçili iken: `accentColor.opacity(0.24)` koyu dolgu + canlı `accentColor` (`#0A84FF` veya `.destructive` `#FF453A`) metin/ikon.
     - Yüksekliği `26pt`, yatay padding'i `11–12pt` yap (`368pt` genişlik içinde 3 chip + 2 aksiyon butonunun tek satıra sığması doğrulanır; gerekirse [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L600) `368 -> 384pt` genişletilir).

### Adım 2.3 — El Yazısı Tuvali ([ScribbleCanvasView.swift](DynamicNotch/Features/Scribble/ScribbleCanvasView.swift#L147-L230) ve `candidateButton`)
- **Mevcut:** **`Temizle`**, **`Sil`**, **`Boşluk`** (`26pt`, `9pt` padding) ve **`Yaz: <aday>`** (`26pt`, `12pt` padding, opak `Color.blue` dolgu + beyaz yazı).
- **Yapılacaklar:**
  1. Alt araç butonlarını `size: .mini` (`28pt`) borderless tinted kapsüllere çevir: `Temizle` (`.neutral` veya strokes varken `.destructive`), `Sil` / `Boşluk` (`.neutral`, `P_h = 14pt`), `Yaz: ...` (`.primary`, `isDisabled: primaryText.isEmpty`, `P_h = 16pt`).
  2. Üstteki aday öneri haplarını (`candidateButton`) aynı çerçevesiz koyu tonlu kapsül stiline çek (en iyi aday `.primary` koyu mavi dolgu + `#0A84FF` metin, diğerleri `.neutral`).
  3. `ScribbleCanvasView` `350pt` genişliğinde 4 alt butonun tek satıra rahat sığması için metin genişliklerini doğrula (`Temizle`, `Sil`, `Boşluk`, `Yaz: ...`).

### Adım 2.4 — Kamera Aynası İzin Kartı ([CameraMirrorView.swift](DynamicNotch/Features/CameraMirror/CameraMirrorView.swift#L165-L178))
- **Mevcut:** **`Ayarları Aç`** butonu `0.5pt` stroke + `horizontal: 14, vertical: 5`.
- **Yapılacaklar:** Doğrudan `AppleTintedCapsuleButton(title: "Ayarları Aç", systemImage: "gearshape.fill", role: .primary, size: .standard, fillsWidth: false)` ile değiştir.

### Faz 2 Doğrulama Kapısı
- `QuickNote` / `QuickReminder` / `Scribble` klavye kısayolları (`⌘↵`, `esc`, `↵`), `isDisabled` & `isLoading` görünümleri, yan yana tek satır taşma testi ve Debug + Release `xcodebuild` (0 hata, 0 uyarı).

---

## Faz 3 — Canlı Etkinlik (Live Activity) ve Bildirim HUD Butonları (`Durum: Tamamlandı`)

**Hedef:** Çentiğin `52–56pt` kompakt HUD satırları ve sürükle-bırak/pano/sürücü kartlarındaki tüm aksiyon kapsüllerini sıkışıklıktan ve sert konturlardan kurtarmak.

- **Uygulanan Özet:**
  - [AppleTintedCapsuleButton.swift](DynamicNotch/UI/Components/AppleTintedCapsuleButton.swift): Satır içi dar HUD ve kart başlıkları için **`.micro`** (`24pt`, `fontSize: 10.5`, `horizontalPadding: 12.5`) ölçeği eklendi.
  - [ScreenRecordingViews.swift](DynamicNotch/Features/ScreenRecording/ScreenRecordingViews.swift): `Durdur` butonu `.destructive / .compact` (`32pt`) çerçevesiz koyu kırmızı kapsüle geçirildi; gölge ve opak dolgu kaldırıldı.
  - [ShortcutExecutionViews.swift](DynamicNotch/Features/Shortcuts/ShortcutExecutionViews.swift): Çalışırken `Durdur` (`.destructive / .compact`), tamamlama bildiriminde kapatma (`24pt` `AppleTintedIconCircleButton`), çıktı çubuğu (`30pt`, eş merkezli `15pt` yarıçap) içindeki `Aç` (`.custom(subtitleLavender) / .micro`) ve `Kopyala` / `Kopyalandı` (`.neutral` → `.success / .micro`) güncellendi.
  - [CalendarEventAlertView.swift](DynamicNotch/Features/Calendar/CalendarEventAlertView.swift): `Katıl` / `Aç` kapsülü `.custom(accentColor) / .compact` (`32pt`) çerçevesiz tonlu kapsüle geçirildi.
  - [ExternalDriveView.swift](DynamicNotch/Features/ExternalDrive/ExternalDriveView.swift): `Tümünü Çıkar` (`.destructive / .micro`) ve satır içi `Finder'da Aç` (`.neutral` `28pt` daire) / `Güvenle Çıkar` (`.destructive` `28pt` daire) aksiyonları güncellendi.
  - [ShelfView.swift](DynamicNotch/Features/Shelf/ShelfView.swift): Başlıktaki `Temizle` (`.destructive / .micro`) ve `chevron.up` (`24pt` `AppleTintedIconCircleButton`) güncellendi.
  - [ClipboardView.swift](DynamicNotch/Features/Clipboard/ClipboardView.swift): Başlıktaki `Temizle` / `Clear` butonu `.destructive / .mini` (`28pt`, `0pt` stroke) olarak `NotchCloseButton` ile hizalandı.
  - [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift): `.screenRecording`, `.shortcutRunning`, `.shortcutCompleted`, `.externalDrive` (header `24pt`) ve `.calendarAlert` genişlik tamponları yeni `end-cap clearance` değerlerine göre güncellendi.
  - **Doğrulama:** `Debug` ve `Release` `xcodebuild` sıfır Swift hatası ve sıfır Swift uyarısı ile geçti.

### Adım 3.1 — Ekran Kaydı Canlı Etkinliği ([ScreenRecordingViews.swift](DynamicNotch/Features/ScreenRecording/ScreenRecordingViews.swift#L90-L109))
- **Mevcut:** **`Durdur`** butonu opak kırmızı dolgu, kırmızı gölge, beyaz metin, dar `horizontal: 10, vertical: 5`.
- **Yapılacaklar:**
  - `AppleTintedCapsuleButton(title: "Durdur", systemImage: "stop.fill", role: .destructive, size: .compact, fillsWidth: false)` (`32pt`, `P_h = 20pt`, gölgesiz, `#FF453A` koyu dolgu + canlı kırmızı metin).
  - [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift) içindeki `.screenRecording` genişlik hesabının yeni `P_h = 20pt` ek genişliğini (`+20pt`) kapsadığını kontrol et.

### Adım 3.2 — Kestirme Çalışıyor & Tamamlandı HUD'ı ([ShortcutExecutionViews.swift](DynamicNotch/Features/Shortcuts/ShortcutExecutionViews.swift#L109-L132), [L217-L278](DynamicNotch/Features/Shortcuts/ShortcutExecutionViews.swift#L217-L278))
- **Mevcut:**
  - Çalışırken **`Durdur`** (`L109-L132`): koyu kırmızı zemin + canlı kırmızı yazı kullanıyor ama çevresinde `0.75pt` stroke ve `horizontal: 12` dar padding var.
  - Tamamlanan çıktı çubuğunda (`height: 28pt`) **`Aç`** (`L241-L259`) ve **`Kopyala` / `Kopyalandı`** (`L261-L278`) hapları `horizontal: 8`, opak mor/yeşil dolgu; sağ üst kapatma dairesi (`L217-L228`) ham `Circle`.
- **Yapılacaklar:**
  1. Çalışırken `Durdur` → `AppleTintedCapsuleButton(title: "Durdur", role: .destructive, size: .compact, fillsWidth: false)` (`0pt` stroke, `P_h = 18pt`).
  2. Sağ üst kapatma dairesi → `AppleTintedIconCircleButton(systemImage: "xmark", role: .neutral, diameter: 24, iconSize: 9, action: onDismiss)`.
  3. Çıktı çubuğundaki `Aç` & `Kopyala`: çubuk `28pt` yüksekliğinde olduğu için satır içi butonlar `22–24pt` kapsül olmalı; çerçevesiz koyu tonlu kapsüle çek (`.custom(shortcutPurpleStart)`, `.success` veya `.neutral`, `padding(.horizontal, 12)` ile end-cap clearance korunur).
  4. [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L610-L624) içindeki `shortcutRunning` ve `shortcutCompleted` genişlik tamponlarını (`+16pt`) güncelle.

### Adım 3.3 — Yaklaşan Takvim Etkinliği Bildirimi ([CalendarEventAlertView.swift](DynamicNotch/Features/Calendar/CalendarEventAlertView.swift#L60-L88))
- **Mevcut:** Sağdaki **`Katıl`** / **`Aç`** kapsülü opak aksan dolgu (`0.75–0.90`) + beyaz metin + `horizontal: 12, vertical: 6`.
- **Yapılacaklar:**
  - `AppleTintedCapsuleButton(title: event.hasConference ? "Katıl" : "Aç", systemImage: ..., role: .custom(event.conferencePlatform?.accentColor ?? .notchBlue), size: .compact, fillsWidth: false)`.
  - [NotchSizeCalculator.swift](DynamicNotch/Core/Window/NotchSizeCalculator.swift#L728-L731) `.calendarAlert` raw genişliğini (`titleW + 150 -> titleW + 170`) güncelleyerek sağ kapsülün başlığı sıkıştırmamasını sağla.

### Adım 3.4 — Harici Sürücüler Kartı ([ExternalDriveView.swift](DynamicNotch/Features/ExternalDrive/ExternalDriveView.swift#L33-L49), [L137-L184](DynamicNotch/Features/ExternalDrive/ExternalDriveView.swift#L137-L184))
- **Mevcut:** Başlıkta **`Tümünü Çıkar`** (`horizontal: 7, vertical: 3` dar kapsül); satırlarda `26×26` **`Finder'da Aç`** ve **`Güvenle Çıkar`** daireleri.
- **Yapılacaklar:**
  1. `Tümünü Çıkar` → `.destructive` (veya `.neutral`) çerçevesiz mini kapsül (`height: 24pt`, `padding(.horizontal, 12)`).
  2. `Finder'da Aç` → `AppleTintedIconCircleButton(systemImage: "folder.fill", role: .neutral, diameter: 28, iconSize: 11)`
  3. `Güvenle Çıkar` → `isEjecting` değilken `AppleTintedIconCircleButton(systemImage: "eject.fill", role: .destructive, diameter: 28, iconSize: 10.5)`.

### Adım 3.5 — Geçici Dosya Rafı ([ShelfView.swift](DynamicNotch/Features/Shelf/ShelfView.swift#L91-L128))
- **Mevcut:** Üst sağdaki **`Temizle`** (`horizontal: 7, vertical: 3`) ve **`chevron.up`** kapatma dairesi.
- **Yapılacaklar:**
  1. `Temizle` → çerçevesiz `.destructive` / `.neutral` kompakt başlık kapsülü (`height: 24pt`, `padding(.horizontal, 12)`).
  2. `chevron.up` → `AppleTintedIconCircleButton(systemImage: "chevron.up", role: .neutral, diameter: 24, iconSize: 9)`.

### Adım 3.6 — Pano Geçmişi Başlığı ([ClipboardView.swift](DynamicNotch/Features/Clipboard/ClipboardView.swift#L120-L153))
- **Mevcut:** Üst başlıktaki **`Temizle`** kapsülü (`height: 26pt`, `0.5pt` stroke, `horizontal: 9pt` — ikon + metin kavislere yakın).
- **Yapılacaklar:**
  - `0.5pt` stroke'u kaldırıp `.mini` (`28pt`) çerçevesiz `.destructive` (veya `.neutral` hover'da kırmızı) `AppleTintedCapsuleButton(title: isTurkish ? "Temizle" : "Clear", systemImage: "trash", role: .destructive, size: .mini, fillsWidth: false)` kullanımına geçir (`P_h = 17pt`).

### Faz 3 Doğrulama Kapısı
- Tüm `52–56pt` kompakt bildirimlerde kesilme (`clipping`) olmadığı, `end-cap clearance` (`P_h ≥ H * 0.52`) sağlandığı + Debug & Release `xcodebuild` temiz geçtiği doğrulanır.

---

## Faz 4 — Ortak Kapatma Daireleri, Ekran Görüntüsü Dock'u ve Kontrol Merkezi Araç Çubukları (`Durum: Tamamlandı`)

**Hedef:** Uygulama genelindeki dağınık dairesel buton implementasyonlarını tek çatıya toplamak ve Kontrol Merkezi düzenleme/katalog üst çubuklarını tutarlı çerçevesiz dile yaklaştırmak.

- **Uygulanan Özet (Seçenek A ile Tamamlandı):**
  - [AppleTintedCapsuleButton.swift](DynamicNotch/UI/Components/AppleTintedCapsuleButton.swift): Özel vektör ikonlar ve NSView sarmalayıcılar için **`AppleTintedCustomCircleButton`** eklendi.
  - [NotchCloseButton.swift](DynamicNotch/UI/Components/NotchCloseButton.swift): `0.5pt` stroke ve manuel `DragGesture` kaldırılarak `AppleTintedIconCircleButton(diameter: 28, iconSize: 10)` tabanına çekildi (`ClipboardView`, `CameraMirrorView`, `ScribbleCanvasView` tek noktadan güncellendi).
  - [QuickNoteSavedAlertView.swift](DynamicNotch/Features/QuickNote/QuickNoteSavedAlertView.swift) & [QuickReminderSavedAlertView.swift](DynamicNotch/Features/QuickReminder/QuickReminderSavedAlertView.swift): `24×24` kapatma butonları `AppleTintedIconCircleButton` oldu.
  - [ScreenshotAlertView.swift](DynamicNotch/Features/Screenshot/ScreenshotAlertView.swift): **Seçenek A** uygulandı — `Kopyala` (`.neutral`/`.success`), `OCR` (`.custom(ocrPurple)`/`#BF5AF2`), `AirDrop` (`.custom(appleBlue)`), `WhatsApp` (`.custom(whatsAppGreen)`) ve `Paylaş` (`.neutral`) `38pt` dairelerinden `1pt` beyaz stroke ve gölge kaldırıldı, koyu yarı saydam tonlu zemin + canlı renkli ikonlara geçildi; üst kapatma butonu `20pt` `AppleTintedIconCircleButton` yapıldı.
  - [ControlCenterGridCells.swift](DynamicNotch/Features/ControlCenter/ControlCenterGridCells.swift), [ControlCenterGridView.swift](DynamicNotch/Features/ControlCenter/ControlCenterGridView.swift), [ControlCenterCatalogSizePicker.swift](DynamicNotch/Features/ControlCenter/ControlCenterCatalogSizePicker.swift), [ControlCenterSliderPopupView.swift](DynamicNotch/Features/ControlCenter/ControlCenterSliderPopupView.swift) & [ControlCenterEditorPopupsView.swift](DynamicNotch/Features/ControlCenter/ControlCenterEditorPopupsView.swift): `ToolbarIconButton` (`0pt` stroke + `0.94` spring), edit modu üst çubuğu (`Denetim Ekle`, sıfırlama, dışa/içe aktarma, `Siyah İkon / Renkli İkon`, `.primary` `Bitti` `24pt`), `CatalogCircleBackButton`, `CatalogSizePillButton`, `CatalogConnectivityControlChip`, `CatalogShortcutChip`, `Sıfırla`, `Otomatik`, `Yenile` ve `Kestirmeler'i Aç` kapsülleri ve `ControlCenterPopupCircleButton` çerçevesiz koyu tonlu kapsül/daire standardına geçirildi.
  - **Doğrulama:** `Debug` ve `Release` `xcodebuild` sıfır Swift hatası ve sıfır Swift uyarısı ile geçti (`NO_SWIFT_DIAGNOSTICS`).

### Adım 4.1 — Ortak Kapatma Butonu ([NotchCloseButton.swift](DynamicNotch/UI/Components/NotchCloseButton.swift#L9-L58))
- **Mevcut:** `0.5pt` stroke + `DragGesture` basma ölçeklemesi içeriyor.
- **Yapılacaklar:** Gövdesini doğrudan `AppleTintedIconCircleButton(systemImage: "xmark", role: .neutral, diameter: 28, iconSize: 10, action: action)` + `.help(tooltip)` sarmalayıcısına indirge. Bu sayede [ClipboardView.swift](DynamicNotch/Features/Clipboard/ClipboardView.swift#L155), [CameraMirrorView.swift](DynamicNotch/Features/CameraMirror/CameraMirrorView.swift#L137) ve [ScribbleCanvasView.swift](DynamicNotch/Features/Scribble/ScribbleCanvasView.swift#L80) kapatma butonları tek noktadan güncellenir.

### Adım 4.2 — Not / Anımsatıcı Kaydedildi Bildirimleri
- **[QuickNoteSavedAlertView.swift](DynamicNotch/Features/QuickNote/QuickNoteSavedAlertView.swift#L72-L83)** (`24×24` `xmark` butonu)
- **[QuickReminderSavedAlertView.swift](DynamicNotch/Features/QuickReminder/QuickReminderSavedAlertView.swift#L74-L85)** (`24×24` `xmark` butonu)
- **Yapılacaklar:** Her iki manuel `Button { ZStack { Circle()... } }` bloğunu `AppleTintedIconCircleButton(systemImage: "xmark", role: .neutral, diameter: 24, iconSize: 9, action: onDismiss)` ile değiştir.

### Adım 4.3 — Ekran Görüntüsü Aksiyon Dock'u ([ScreenshotAlertView.swift](DynamicNotch/Features/Screenshot/ScreenshotAlertView.swift#L188-L325))
- **Mevcut:** `Kopyala`, `OCR`, `AirDrop`, `WhatsApp` dairesel butonları (`38×38`) opak parlak dolgu, `1pt` beyaz stroke ve renkli gölge kullanıyor.
- **Karar & Yapılacaklar:** AirDrop / WhatsApp resmi ikon kontrastını korumak için bu adımda iki seçenekten biri uygulanır *(uygulamadan önce tek onay alınır)*:
  - **Seçenek A (Tam Tinted Dönüşüm):** 4 butonun tümü `0pt` stroke + koyu yarı saydam ton (`0.23` rest / `0.32` hover) + canlı renkli ikonlara (`38pt` `AppleTintedIconCircleButton`) geçirilir; gölge kaldırılır.
  - **Seçenek B (Hibrit):** Sadece `1pt` beyaz stroke ve dış gölge kaldırılıp basma animasyonu `TintedCirclePressStyle` standardına çekilir.

### Adım 4.4 — Kontrol Merkezi Düzenleme, Katalog & Popup Araç Çubukları
- **[ControlCenterGridView.swift](DynamicNotch/Features/ControlCenter/ControlCenterGridView.swift#L176-L293):**
  - Edit modundaki **`+ Denetim Ekle`** (`.primary` / `.neutral`), **`Siyah İkon` / `Renkli İkon`** (`.neutral`), **`Bitti`** (`.primary` veya yüksek kontrastlı `.success`, şu an opak beyaz dolgu + `0.5pt` stroke) kapsüllerinden `0.5pt` stroke kaldırılır; yatay padding `10–11pt -> 14–16pt` artırılarak end-cap clearance sağlanır.
  - `ToolbarIconButton` dairelerinden `0.5pt` stroke kaldırılır (normal modda silik, edit modda belirgin nötr tinted daire).
- **[ControlCenterCatalogSizePicker.swift](DynamicNotch/Features/ControlCenter/ControlCenterCatalogSizePicker.swift#L210-L230), [L530-L625](DynamicNotch/Features/ControlCenter/ControlCenterCatalogSizePicker.swift#L530-L625):**
  - `CatalogCircleBackButton` (`26×26` geri dairesi) → `AppleTintedIconCircleButton` ile birleştir.
  - `Sıfırla` (`L210-L227`) & `CatalogShortcutChip` (`L530-L603`) → `0.5pt` stroke kaldırılıp çerçevesiz koyu tonlu kapsül haline getir (`padding(.horizontal, 11–12)`).
- **[ControlCenterEditorPopupsView.swift](DynamicNotch/Features/ControlCenter/ControlCenterEditorPopupsView.swift#L180-L205), [L408-L488](DynamicNotch/Features/ControlCenter/ControlCenterEditorPopupsView.swift#L408-L488):**
  - `Sıfırla` (`L181`), `Otomatik` (`L409`) → `.neutral` çerçevesiz mini kapsüller (`padding(.horizontal, 12)`).
  - Boş kestirme ekranındaki **`Yenile`** (`.neutral`) & **`Kestirmeler'i Aç`** (`.primary` — opak beyaz yerine koyu mavi + `#0A84FF`) → `AppleTintedCapsuleButton(..., size: .mini, fillsWidth: false)` (`L463-L485`).
  - `ControlCenterPopupCircleButton` (`L204, L433, L441`) → `AppleTintedIconCircleButton` ile birleştir.

### Faz 4 Doğrulama Kapısı
- Tüm kapatma butonları, edit modu araç çubuğu, katalog ve popup kapatma akışları test edilir; Debug ve Release `xcodebuild` sıfır Swift hatası ve sıfır Swift uyarısı ile geçmelidir.

---

## Bilinçli Olarak Kapsam Dışı Tutulanlar (Dokunulmayacak)

| Dosya / Alan | Neden Kapsam Dışı? |
| :--- | :--- |
| [TimerLiveActivityView.swift](DynamicNotch/Features/Timer/TimerLiveActivityView.swift) & [TimerSetupView.swift](DynamicNotch/Features/Timer/TimerSetupView.swift) | Zaten Apple'ın orijinal Dynamic Island Timer tasarımına uygun (`#4C2A11` / `#2E2E2F`, `0pt` stroke, `42–44pt` dairesel) butonlar kullanıyor. |
| `Features/ControlCenter/Tiles/*.swift` & `CatalogProportionalPreviewTile+Widgets.swift` | iOS 26 Control Center cam karo/slider ailesine aittir; diyalog kapsülü dilinden farklıdır. |
| [SettingsView.swift](DynamicNotch/UI/Settings/SettingsView.swift) | Standart macOS Ayarlar penceresidir; sistem kontrol stili korunmalıdır. |
| [MediaControlsView.swift](DynamicNotch/Features/NowPlaying/MediaControlsView.swift), [VolumeHUDView.swift](DynamicNotch/Features/VolumeHUD/VolumeHUDView.swift), [AudioRoutePickerView.swift](DynamicNotch/Features/AudioRoute/AudioRoutePickerView.swift) | Medya oynatıcı transport ikonları ve ses cihazı seçim listesi satırlarıdır. |
