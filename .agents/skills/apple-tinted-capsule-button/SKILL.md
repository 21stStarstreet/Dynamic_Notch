---
name: apple-tinted-capsule-button
description: >-
  Authoritative SwiftUI design specification and engineering blueprint for Apple Dynamic Island
  borderless tinted capsule buttons (dark translucent semantic fill, vibrant system-colored label,
  concentric notch corner math, and strict text-to-edge optical padding & end-cap clearance rules).
  Use when designing, refactoring, or auditing action buttons inside DynamicNotch modals, onboarding
  screens, confirmation dialogs, or dark floating island panels.
---

# Apple Tinted Capsule Button — Çerçevesiz Renk Tonlu Kapsül Buton Kılavuzu

Bu yetenek (skill), **iOS Dynamic Island**, **Apple Watch** ve **macOS koyu çentik (Notch)** arayüzlerinde kullanılan **"Borderless Tinted Capsule" (Çerçevesiz, Renk Tonlu Tam Kapsül)** buton sisteminin mühendislik ve görsel orantı şartnamesidir.

Kullanıcı şunları istediğinde bu kılavuzu uygulayın:
- Bir diyalog, uyarı veya onboarding kartına Apple Dynamic Island tarzı hap (`Capsule`) butonlar eklemek,
- Mevcut çerçeveli/cam (`RoundedRectangle` + stroke) butonları çerçevesiz, renk tonlu (`Tinted Pill`) görünüme dönüştürmek,
- Çentik alt köşeleriyle **eş merkezli (concentric)** duran ikili onay/iptal (`Çıkış` / `Devam Et`, `Tamam` / `Ayarlar`) butonları tasarlamak,
- Buton içindeki yazının yanlara veya üst/alta fazla yapışmasını ya da aşırı boş kalmasını önleyecek kesin **yazı-kenar boşluğu (`padding`)** oranlarını uygulamak.

---

## 1. Tasarım Felsefesi

Klasik düğmeler düz parlak arka plan üzerine beyaz yazı veya belirgin dış çizgi (`stroke`) kullanır. **Apple Tinted Capsule** yaklaşımı bunun tersini yapar:

1. **Çerçevesiz Sadelik (Borderless):** Siyah (`#000000`) veya çok koyu zemin üzerinde dış kenar çizgisi (`stroke`) kullanılmaz. Sınır algısı yalnızca yarı saydam renkli dolgu ile sağlanır.
2. **Ters Kontrast Hiyerarşisi (Dark Tinted Fill + Vibrant Foreground):** Arka plan düşük opaklıklı koyu renk tonuyken (`%16 – %26`), ön plandaki yazı ve ikon aynı rengin yüksek kontrastlı, canlı sistem tonudur (`#0A84FF`, `#FF453A`, `#30D158`, `#FF9F0A`).
3. **Eş Merkezli Organik Bütünlük:** Butonun sol/sağ yarım daire kavisi (`Capsule`), kendisini çevreleyen çentik gövdesinin alt köşe kavisiyle aynı merkezden döner; böylece buton pencerenin içine "sonradan konmuş bir dikdörtgen" gibi değil, çentiğin doğal uzantısı gibi yerleşir.

---

## 2. Yazı – Kenar Boşluğu (Padding) ve Optik Orantı Kuralları

Tam kapsül (`Capsule(style: .continuous)`) şeklindeki bir butonda en sık yapılan hata, yatay ve dikey boşlukları rastgele verip **yazıyı kapsülün uç kavislerine çarptırmak** veya **metni ince bir şerit içine hapsetmektir**. Aşağıdaki kurallar zorunludur:

```text
          ╭──────────────────────────────────────────────╮  ▲
          │  <- End-Cap ->      ↑                        │  │
          │    Clearance     Top Pad                     │  │
          │  |<--- P_h --->|    ↓                        │  │
          │  (  R = H/2  )   Continue                    │  H (Yükseklik)
          │  |           |      ↑                        │  │
          │                Bottom Pad                    │  │
          │                     ↓                        │  │
          ╰──────────────────────────────────────────────╯  ▼
          ◄────────────── R_cap ──►◄──── Düz Bölge ────►◄── R_cap ──►
```

### 2.1. Yatay Uç-Kavis Boşluğu (End-Cap Clearance Rule)
Bir `Capsule`'ün her iki ucunda yarıçapı `R_cap = H / 2` olan birer yarım daire kavis bulunur.
- Yazının başlangıç ve bitiş harfleri **hiçbir zaman** dikey yüksekliğin azalmaya başladığı yarım daire kavisinin içine girmemelidir; metin daima kapsülün üstten ve alttan tam yüksekliğini koruyan **düz orta bölgesinde** başlamalıdır.
- Bu nedenle minimum yatay iç boşluk formülü:
  $$P_h \ge \max(H \times 0.52,\; 18\text{ pt})$$
- İkili tam genişlikli (`maxWidth: .infinity`) butonlarda bile kısa metin ortalanırken (`Continue`, `Exit`, `Tamam`), metin genişliği + `2 × P_h` değeri hiçbir zaman buton genişliğini aşmamalıdır. Çok uzun etiketlerde (`Ağ Ayarları`, `Anımsatıcı Ekle`) metin ile kavisli kenar arasında **mutlaka en az `P_h` kadar yatay güvenlik payı** bırakılmalıdır.

### 2.2. Dikey Nefes Alanı Oranı (Height-to-Font Ratio)
Metin kapsül içinde boğulmadan "dolgun Apple hapı" hissini vermesi için buton yüksekliği `H`, yazı boyutunun **`2.6×` ila `2.9×`** katı olmalıdır (her iki tarafta metin kapak yüksekliğinin en az `0.85×` – `1.0×` katı kadar dikey nefes alanı bırakır):

| Ölçek Sınıfı | Kullanım Yeri | Yükseklik (`H`) | Yazı Boyutu & Ağırlık | Dikey İç Boşluk (Üst/Alt Optik) | Min. Yatay İç Boşluk (`P_h`) | Min. Kapsül Eni |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Hero** | Onboarding, büyük onay/karşılama kartları | `42 – 44 pt` | `15 – 16 pt` `.semibold` | `~12 – 13 pt` | `22 pt` | `124 pt` |
| **Standart** | Sistem diyalogları (`İnternet Yok`, `Hotspot`, vb.) | `36 – 38 pt` | `13 – 13.5 pt` `.semibold` | `~10 – 11 pt` | `20 pt` | `108 pt` |
| **Kompakt** | Alt aksiyon çubukları, dar çentik kartları | `32 pt` | `12 pt` `.semibold` | `~9 – 10 pt` | `18 pt` | `96 pt` |

> **Önemli Not (Dikey Optik Denge):** Büyük harf + küçük harf karışımında (`Continue`, `Exit`, `Tamam`) SwiftUI metin kutusu alt uzantılar (*descender*) için altta ~1pt ekstra yer ayırır; özel dikey kaydırma yapmaya genellikle gerek yoktur, ancak tamamı büyük harf (*ALL CAPS*) kesinlikle kullanılmaz — daima **Title Case / Sentence Case** tercih edilir.

### 2.3. İçerik, İkon ve Tek-Satır Koruma Kuralları
- **Yalın Etiket Önceliği:** Hero/diyalog kapsüllerinde 1–2 kelimelik net fiiller (`Exit`, `Continue`, `Tamam`, `Kapat`, `Ayarlar`) ikonsuz kullanıldığında en temiz Apple hissini verir.
- **İkon Kullanılacaksa:** İkon ile yazı arası boşluk **`5 – 6 pt`** sabit tutulur; ikon boyutu metin boyutundan **`1 – 1.5 pt` küçük** ve aynı `weight`te (`.semibold`) seçilir. İkon eklendiğinde `P_h` değeri **`+2 pt`** artırılır (çünkü sol uçtaki kavis ikona yaklaşır).
- **Kırılma ve Taşma Yasakları:**
  - `.lineLimit(1)` zorunludur; kapsül buton içinde metin asla 2 satıra düşmez.
  - Uzun çevirilerde (ör. Türkçe etiketlerde) son çare olarak `.minimumScaleFactor(0.88)` eklenir, ellipsis (`...`) olmaması için buton genişliği ya da konteyner genişliği `2 × P_h + textWidth` koşulunu sağlamalıdır.
- **En / Boy Oranı Alt Sınırı:** Kısa kelimelerde (ör. `"Tamam"`, `"OK"`, `"Exit"`) butonun kareleşmesini önlemek için `width ≥ 2.8 × H` sağlanır; eşleşen çift butonlarda her iki buton da `.frame(maxWidth: .infinity)` ile birebir eşit genişlikte verilir.

### 2.4. Dış Boşluk ve Grup Hiyerarşisi (Gestalt Proximity)
Butonun kendi iç boşlukları kadar, yanındaki buton ve çevresindeki çerçeveyle kurduğu boşluk ilişkisi de tasarımın kalitesini belirler:
- **İkili Buton Arası Boşluk (`G`):** `10 – 12 pt` (her zaman dış duvar boşluğu `M`'den küçüktür ki iki buton görsel bir grup oluştursun).
- **Üst İçerik → Buton Dock Boşluğu:** İçerik/başlıktan belirgin şekilde ayrılması için `14 – 20 pt`.
- **Buton → Çentik Dış Kenarları (`M`):** `14 – 16 pt` (alt ve yan duvarlarda eşit olmalıdır).

---

## 3. Eş Merkezli (Concentric) Çentik Geometrisi

Görseldeki kusursuz uyumun matematiksel karşılığı eş merkezli köşe yarıçapıdır:

$$R_{\text{outer}} = \left(\frac{H}{2}\right) + M$$

Burada:
- `H / 2` = Kapsül butonun köşe yarıçapı (ör. `42 pt` yükseklik için `21 pt`, `36 pt` için `18 pt`),
- `M` = Butonun alt ve yan kenarlardan çentik dış duvarına uzaklığı (`14 – 16 pt`).

### Referans Eşleşme Tablosu
| Buton Yüksekliği (`H`) | Kapsül Yarıçapı (`H/2`) | Çevre İç Boşluğu (`M`) | Çentik / Ada Dış Köşe Yarıçapı (`bottomCornerRadius`) | Sonuç |
| :---: | :---: | :---: | :---: | :--- |
| `44 pt` | `22 pt` | `16 pt` | `38 pt` *(Onboarding / Büyük Kart)* | Tam eş merkezli |
| `40 pt` | `20 pt` | `14 pt` | `34 pt` *(Büyük Diyalog)* | Tam eş merkezli |
| `36 pt` | `18 pt` | `14 pt` | `32 pt` *(Orta Diyalog)* | Tam eş merkezli |
| `32 pt` | `16 pt` | `14 pt` | `30 pt` *(veya 24–28pt kartlarda optik geçiş)* | Tam eş merkezli |

> **Physical Notch Notu:** Fiziksel çentikli Mac'lerde sol/sağ üst kulak yarıçapı (`topEarRadius`) dik duvar ofseti eklediğinden yatay padding `topEarRadius + M`, alt ve Floating Island kenarları ise doğrudan `M` olarak verilir (`NotchPresentationSpec.swift` desenine uygun).

---

## 4. Renk Mekaniği (`Borderless Tinted Fill`)

Saf siyah (`#000000`) veya ultra koyu yarı saydam yüzey üzerinde **dolgu her zaman düşük opaklıklı koyu tondur**, metin ise **doygun canlı sistem rengidir**.

### Anlamsal Renk Tokenları
| Rol (`AppleTintedCapsuleRole`) | Örnek Etiketler | Metin & İkon Rengi | Rest Dolgu | Hover Dolgu | Pressed Dolgu | Kontur (Stroke) |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: |
| **`.primary`** | `Continue`, `Devam Et`, `Ağ Ayarları` | `Color(red: 0.04, green: 0.52, blue: 1.0)` *(`#0A84FF`)* | `0.24` | `0.33` | `0.40` | Yok (`0pt`) |
| **`.destructive`** | `Exit`, `Kapat`, `Sil`, `Durdur` | `Color(red: 1.0, green: 0.27, blue: 0.23)` *(`#FF453A`)* | `0.22` | `0.31` | `0.38` | Yok (`0pt`) |
| **`.success`** | `Bağlan`, `Onayla`, `Tamamla` | `Color(red: 0.19, green: 0.82, blue: 0.35)` *(`#30D158`)* | `0.21` | `0.30` | `0.36` | Yok (`0pt`) |
| **`.warning`** | `Yeniden Dene`, `Beklet` | `Color(red: 1.0, green: 0.62, blue: 0.04)` *(`#FF9F0A`)* | `0.22` | `0.30` | `0.36` | Yok (`0pt`) |
| **`.neutral`** | `Tamam`, `Vazgeç`, `Yenile` | `Color.white.opacity(0.92)` | `Color.white` (`0.12`) | `Color.white` (`0.19`) | `Color.white` (`0.25`) | Yok (`0pt`) |

### Renk Kuralları
1. **Dış Çizgi Yasaktır (Varsayılan):** Bu buton stilinin imza özelliği kenarlıksız olmasıdır. Yalnızca Accessibility (Yüksek Kontrast) gerekir veya arka plan saf siyah değil de açık gri bir alt kartsa `0.5pt` çok belirsiz (`0.08`) bir ton ayrımı eklenebilir; çentik siyahında ise **sıfır stroke** bırakılır.
2. **Dengeli Çift Ağırlık:** İkili diyaloglarda (ör. `Exit` solda `.destructive`, `Continue` sağda `.primary`) iki kapsül de aynı görsel ağırlığa sahip renk dolgusunu paylaşır; klasik Apple sol=ikincil / sağ=birincil dizilimi korunur.

---

## 5. Etkileşim ve Mikro-Animasyonlar

1. **Hover Tepkisi:** Dolgu opaklığı `animation(.easeOut(duration: 0.16), value: isHovered)` ile yumuşakça yükselir; metin rengi sabit kalır veya neutral rolde `0.92 -> 1.0` olur.
2. **Basma (Press) Mekaniği:** Özel `ButtonStyle` içindeki `configuration.isPressed` ile:
   - `scaleEffect(configuration.isPressed ? 0.965 : 1.0)`
   - `.animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)`
3. **Dokunsal Geri Bildirim (macOS):** Tıklama anında aksiyondan önce:
   ```swift
   NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
   ```
   (Yıkıcı veya kritik onaylar dışındaki standart dokunuşlarda `.alignment`.)

---

## 6. Hazır SwiftUI Bileşen Şablonu

DynamicNotch veya yeni macOS/SwiftUI pencerelerinde doğrudan kullanabileceğiniz, tüm padding, end-cap clearance ve renk mekaniği kurallarını içinde barındıran referans bileşen:

```swift
import SwiftUI
import AppKit

enum AppleTintedCapsuleRole {
    case primary
    case destructive
    case success
    case warning
    case neutral

    var tintColor: Color {
        switch self {
        case .primary:     return Color(red: 0.04, green: 0.52, blue: 1.00) // Apple Blue #0A84FF
        case .destructive: return Color(red: 1.00, green: 0.27, blue: 0.23) // Apple Red  #FF453A
        case .success:     return Color(red: 0.19, green: 0.82, blue: 0.35) // Apple Green #30D158
        case .warning:     return Color(red: 1.00, green: 0.62, blue: 0.04) // Apple Amber #FF9F0A
        case .neutral:     return .white
        }
    }

    var foregroundColor: Color {
        switch self {
        case .neutral: return Color.white.opacity(0.92)
        default:       return tintColor
        }
    }

    func backgroundOpacity(isHovered: Bool, isPressed: Bool) -> Double {
        if self == .neutral {
            if isPressed { return 0.25 }
            if isHovered { return 0.19 }
            return 0.12
        }
        if isPressed { return 0.38 }
        if isHovered { return 0.32 }
        return 0.23
    }
}

enum AppleTintedCapsuleSize {
    case hero      // 42pt (Onboarding, büyük diyaloglar)
    case standard  // 36pt (Sistem uyarıları: No Internet, Confirmation)
    case compact   // 32pt (Sıkışık aksiyon çubukları)

    var height: CGFloat {
        switch self {
        case .hero:     return 42
        case .standard: return 36
        case .compact:  return 32
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .hero:     return 15
        case .standard: return 13
        case .compact:  return 12
        }
    }

    /// Yazının sağ/sol kapsül uç kavislerine temas etmesini önleyen minimum yatay padding.
    var horizontalPadding: CGFloat {
        switch self {
        case .hero:     return 22
        case .standard: return 20
        case .compact:  return 18
        }
    }

    var iconSize: CGFloat {
        fontSize - 1.5
    }
}

struct AppleTintedCapsuleButton: View {
    let title: String
    var systemImage: String? = nil
    let role: AppleTintedCapsuleRole
    var size: AppleTintedCapsuleSize = .standard
    var fillsWidth: Bool = true
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            action()
        } label: {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: size.iconSize, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: size.fontSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
            }
            .foregroundStyle(role.foregroundColor)
            // End-cap clearance: metin + ikon her zaman uç kavislerin dışında kalır
            .padding(.horizontal, systemImage == nil ? size.horizontalPadding : size.horizontalPadding + 2)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: size.height)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(
            TintedCapsulePressStyle(
                role: role,
                isHovered: isHovered
            )
        )
        .onHover { isHovered = $0 }
    }
}

private struct TintedCapsulePressStyle: ButtonStyle {
    let role: AppleTintedCapsuleRole
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Capsule(style: .continuous)
                    .fill(
                        role.tintColor.opacity(
                            role.backgroundOpacity(
                                isHovered: isHovered,
                                isPressed: configuration.isPressed
                            )
                        )
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .animation(.easeOut(duration: 0.16), value: isHovered)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
```

### İkili Onay / İptal Kullanım Örneği
```swift
HStack(spacing: 12) {
    AppleTintedCapsuleButton(title: "Exit", role: .destructive, size: .hero) {
        onExit()
    }
    AppleTintedCapsuleButton(title: "Continue", role: .primary, size: .hero) {
        onContinue()
    }
}
```

---

## 7. Doğrulama Kontrol Listesi (Checklist)

Bir görünümde bu tasarımı uyguladıktan sonra şu 7 maddeyi mutlaka kontrol edin:

1. **Çerçeve Kontrolü:** Buton etrafında beyaz/renkli bir `stroke` veya sert dış gölge olmadığını doğrulayın.
2. **Uç-Kavis Boşluğu (End-Cap Clearance):** Uzun etiketli veya ikonlu butonlarda harflerin kapsülün sol/sağ yarım daire eğriliğine temas etmediğini (`horizontalPadding ≥ H * 0.52`) kontrol edin.
3. **Dikey Oran:** Buton yüksekliğinin yazı boyutunun yaklaşık `2.6× – 2.9×` katı olduğunu, yazının kapsül içinde sıkışmadığını doğrulayın.
4. **Eşit Genişlik & Tek Satır:** Yan yana duran çift butonların eşit genişlikte olduğunu (`.frame(maxWidth: .infinity)`), `lineLimit(1)` ile tek satırda kaldığını ve `...` ile kesilmediğini doğrulayın.
5. **Eş Merkezli Dış Köşe:** Dış pencerenin `bottomCornerRadius` değeriyle kapsül yarıçapı + dış boşluk (`H/2 + M`) toplamının uyumlu olup olmadığını kontrol edin.
6. **Grup vs. Kenar Boşluğu:** İki buton arasındaki `HStack` boşluğunun (`10–12pt`), butonların pencere kenarına uzaklığından (`14–16pt`) daha dar olduğunu doğrulayın.
7. **Derleme Kontrolü:** Değişiklik sonrası `xcodebuild` ile sıfır hata ve sıfır Swift uyarısı alındığını doğrulayın.
