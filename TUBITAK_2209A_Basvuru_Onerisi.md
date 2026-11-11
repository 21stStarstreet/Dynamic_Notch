# TÜBİTAK 2209-A ÜNİVERSİTE ÖĞRENCİLERİ ARAŞTIRMA PROJELERİ DESTEKLEME PROGRAMI
# ARAŞTIRMA ÖNERİSİ (BAŞVURU FORMU TASLAĞI)

> **Biçimsel Not:** Bu belge, TÜBİTAK Araştırma Destek Programları Başkanlığı (ARDEB / BİDEB 2209-A) Yönetim Bilgi Sistemi (TYBS) Araştırma Önerisi Formu esas alınarak hazırlanmıştır. Köşeli parantez (`[...]`) ile belirtilen kişisel, kurumsal ve saha ölçümüne dayalı alanlar başvuru/yürütme sürecinde proje ekibi tarafından doldurulmalıdır. Sistem mimarisi, modül sayıları, satır istatistikleri ve algoritma detayları mevcut **DynamicNotch v1.9.10** kaynak kod tabanından doğrudan doğrulanmıştır.

---

## BÖLÜM 1. GENEL BİLGİLER VE PROJE KÜNYESİ

| Bilgi Alanı | İçerik |
| :--- | :--- |
| **Proje Başlığı (TR)** | macOS İşletim Sistemleri İçin Fiziksel Çentik ve Yüzen Kapsül Adaptif Geometri Mimarisine Dayalı, Çoklu-Uydu Etkileşimli ve Yapay Zekâ Destekli Çevresel Bildirim/Üretkenlik Ekosistemi (*DynamicNotch*) Tasarımı, Gerçekleştirimi ve Bilişsel Yük Analizi |
| **Proje Başlığı (EN)** | Design, Implementation, and Cognitive Load Analysis of an Adaptive-Geometry macOS Peripheral Notification and Productivity Ecosystem (*DynamicNotch*) Featuring Multi-Satellite Orchestration and Hybrid Handwriting Recognition |
| **Proje Yürütücüsü** | `[Adı Soyadı — T.C. Kimlik / ORCID / E-posta / Lisans Programı ve Sınıf]` |
| **Proje Ortakları (Varsa)** | `[Ortak Öğrenci(ler) Adı Soyadı — Bölüm / Sınıf]` |
| **Akademik Danışman** | `[Unvanı, Adı Soyadı — Üniversite, Fakülte, Bölüm, ORCID]` |
| **Yürütücü Kuruluş** | `[Üniversite Adı / Mühendislik veya Fen Fakültesi / Bilgisayar-Yazılım Mühendisliği Bölümü]` |
| **Araştırma Türü / Alanı** | Uygulamalı Araştırma / Deneysel Geliştirme — Bilgisayar Bilimleri, İnsan-Bilgisayar Etkileşimi (HCI) ve Sistem Yazılımı |
| **Önerilen Proje Süresi** | 12 Ay (4 Çeyrek / 6 İş Paketi) |
| **Talep Edilen Destek** | `[TÜBİTAK 2209-A Güncel Üst Limiti Çerçevesinde — Sarf Malzeme / Hizmet Alımı / Test Katılımcı Teşviki veya Cihaz Gideri]` |
| **Anahtar Kelimeler** | İnsan-Bilgisayar Etkileşimi (HCI), Çevresel Ekranlar (*Peripheral Displays*), Bilişsel Yük (NASA-TLX), Sistem Kullanılabilirliği (SUS), Fitts Yasası, macOS Pencere Yönetimi, El Yazısı ve İşaret Tanıma (`$P`, Protractor, OCR) |

---

## BÖLÜM 2. ÖZET *(TÜBİTAK Sınırı: 25–450 Kelime)*

Modern taşınabilir bilgisayarların ekran üst çerçevelerinde yer alan fiziksel kamera çentiği, işletim sistemi düzeyinde yalnızca menü çubuğunu ikiye bölen pasif bir donanım engeli olarak bırakılmakta; buna karşın macOS işletim sistemindeki ses, ekran parlaklığı, klavye aydınlatması, indirme durumu, medya oynatma, pano yönetimi ve sistem uyarıları ekranın merkezini geçici olarak kapatan yüksek kesintili (*interruptive*) pencerelere veya dağınık menü çubuğu simgelerine dağıtılmaktadır. Bu mimari parçalanma, kullanıcıların aktif görev bağlamından kopmasına (*attention residue*) ve Fitts Yasası açısından gereksiz imleç hareket maliyetine yol açmaktadır. Ayrıca çentiksiz MacBook, iMac ve harici monitörlerde birleşik bir çevresel etkileşim yüzeyi bulunmamaktadır. Bu çalışmanın amacı, fiziksel çentiği ve ekran üst kenarını çok amaçlı, düşük kesintili ve 120 Hz ProMotion uyumlu etkileşimli bir merkeze dönüştüren *DynamicNotch* mimarisini geliştirmek, bu sistemin bilişsel yük ve görev tamamlama verimliliği üzerindeki etkisini ampirik olarak değerlendirmektir. Özgün değeri açısından önerilen sistem; (i) 120 Hz animasyonlarda AppKit yeniden yerleşim kilitlenmelerini ortadan kaldıran Sabit Tuval Penceresi (*Fixed-Canvas NSWindow*) ve kilit korumalı bellek içi geometri önbelleğini, (ii) fiziksel çentik (*NotchShape*) ve çentiksiz/harici ekranlar için yüzen kapsül (*DynamicIslandShape*) arasında otomatik geçiş yapan uyarlanabilir geometri motorunu, (iii) eşzamanlı birden fazla canlı etkinliği çakışmasız yöneten 3 yuvalı Uydu Küresi (*Satellite Orb*) ve öncelik kuyruğu orkestrasyonunu, (iv) harici kütüphane bağımlılığı olmadan saf Apple yerel çerçeveleri üzerinde çalışan 14 sistem gözlemcisini (*IOKit*, *CoreAudio*, *CoreWLAN*, *EventKit*, *FSEvents/VNODE*, *SkyLight*, *OAuth 2.0 PKCE*) ve (v) Geometrik Sınıflandırıcı, `$P` nokta bulutu, sıralı çoklu çizgi (`$1`/Protractor melezi) ile Vision OCR'ı birleştiren dört katmanlı *Scribble* el yazısı/sembol tanıma motorunu tek bir yerel yazılımda bütünleştirmektedir. Yöntem kapsamında ilk fazda modüler Swift/AppKit/SwiftUI çekirdeği geliştirilerek doğrulama testleri tamamlanacak; ikinci fazda ise Apple Silicon donanımı üzerinde performans telemetrisi (CPU, bellek, kare düşme oranı, enerji etkisi) ile $N \ge 24$ katılımcılı denek içi (*within-subjects*) deney tasarımı yürütülecektir. Kullanılabilirlik ve bilişsel yük verileri System Usability Scale (SUS), NASA-TLX ve görev tamamlama süresi ölçütleriyle toplanacak; veriler Shapiro-Wilk normallik sınaması sonrası eşleştirilmiş *t*-testi veya Wilcoxon işaretli sıralar testi ile analiz edilecektir. On iki aylık proje yönetim planı altı iş paketine ve alternatif B planlarını içeren ayrıntılı bir risk matrisine bölünmüştür. Projenin yaygın etkisi açısından ortaya çıkacak özgün pencereleme ve el yazısı tanıma algoritmalarının hakemli akademik yayınlara, ulusal öğrenci yarışmalarına ve yüksek verimlilik sunan açık erişimli bir sistem yazılımı ekosistemine katkı sağlaması hedeflenmektedir.

*(Doğrulanan Kelime Sayısı: 364 kelime — TÜBİTAK TYBS 25–450 kelime kısıtı ile tam uyumludur.)*

---

## BÖLÜM 3. ARAŞTIRMA ÖNERİSİNİN BİLİMSEL NİTELİĞİ, AMAÇ VE HEDEFLER

### 3.1. Problem Tanımı ve Bilimsel Motivasyon

Apple Silicon tabanlı MacBook Pro (14" ve 16") ve MacBook Air (13.6" ve 15.3") cihazlarının ekran üst merkezinde yer alan fiziksel kamera çentiği, ekran alanının yaklaşık `184–212 pt` genişliğinde ve `32–40 pt` yüksekliğinde sabit bir bölgesini işgal etmektedir. macOS işletim sistemi bu donanım geometrisini yalnızca menü çubuğu öğelerini sağa ve sola öteleyen pasif bir maske (`NSScreen.auxiliaryTopLeftArea` ve `auxiliaryTopRightArea`) olarak ele almaktadır. Öte yandan, modern masaüstü kullanıcılarının gün boyunca karşılaştığı sistem ve üretkenlik olayları (ses düzeyi, ekran ve klavye parlaklığı, pil ve Bluetooth bağlantı bildirimleri, indirme ilerlemesi, zamanlayıcılar, medya denetimleri, pano geçmişi, ekran görüntüsü paylaşımı ve OCR, hızlı not/anımsatıcı oluşturma, masaüstü uzay değiştirme ve toplantı bildirimleri) arasında bütüncül bir mekânsal düzen bulunmamaktadır:

1. **Merkezi Görüş Alanı İhlali (*Visual Occlusion*):** Geleneksel macOS ses ve parlaklık HUD göstergeleri ekranın tam alt-orta ekseninde konumlanarak metin düzenleme, kod yazma, video kurgu veya tam ekran sunum sırasında birincil odak alanını doğrudan kapatmaktadır.
2. **Yüksek Kesinti Maliyeti (*Attention Residue* ve *Task Switching Cost*):** Ayrı pencerelere (Notlar, Anımsatıcılar, Takvim, Saat, Finder, Ön İzleme) veya çok katmanlı sistem menülerine geçiş yapmak, kullanıcının aktif bilişsel bağlamını bozmakta ve ana göreve dönüş süresini uzatmaktadır (Iqbal & Horvitz, 2007).
3. **Çoklu Etkinlik Çatışması:** Müzik çalarken eşzamanlı olarak geri sayım sayacının işlemesi, dosya indirilmesi veya ekran kaydı alınması durumunda standart bildirim merkezleri olayları üst üste yığarak bağlamsal önceliklendirmeyi kaybetmektedir.
4. **Heterojen Ekran Uyumsuzluğu:** Fiziksel çentiği bulunmayan MacBook Air M1, iMac, Mac mini veya harici monitörlerde çentik odaklı eklentiler ya çalışmamakta ya da ekran üst kenarında yapay siyah kesikler oluşturarak görsel bütünlüğü bozmaktadır.
5. **Kısıtlı Hızlı Metin ve Sembol Girişi:** Matematiksel ve bilimsel sembollerin (`∞`, `≠`, `÷`, `π`, `✓`) veya tek hamleli kısa ifadelerin klavye düzeni değiştirmeden doğrudan odak penceresine yazılması için yerel, düşük gecikmeli bir el yazısı alanı bulunmamaktadır.

### 3.2. Literatür Özeti ve Güncel Durum (Boşluk Analizi)

İnsan-Bilgisayar Etkileşimi (HCI) yazınında **çevresel ekranlar (*peripheral displays*)**, kullanıcıların birincil görevi kesintiye uğramadan ikincil sistem durumlarını izlemesine olanak tanıyan arayüzler olarak tanımlanmıştır. Mankoff ve arkadaşları (2003), çevresel ekranların değerlendirilmesinde kullanışlılık, periferik farkındalık uyumu ve düşük dikkat maliyeti gibi temel sezgisel ilkeleri ortaya koymuş; Matthews ve arkadaşları (2004) ise çevresel bildirimlerin bildirim türüne göre farklı görsel soyutlama ve geçiş seviyeleriyle yönetilmesi gerektiğini göstermiştir.

Bildirimlerin ve sistem uyarılarının zamanlaması ve sunum biçimi üzerine yapılan temel deneysel çalışmalar, kesintilerin bilişsel bedelini açıkça ortaya koymaktadır. Cutrell, Czerwinski ve Horvitz (2001), görev ortasında gelen bildirimlerin çalışma belleğinde bilgi kaybına yol açtığını göstermiştir. McFarlane (2002), kesinti koordinasyonu için dört temel stratejiyi (*immediate, negotiated, mediated, scheduled*) deneysel olarak karşılaştırmış ve kullanıcı kontrollü (*negotiated*) veya önem derecesine göre aracılanmış (*mediated*) kesinti mekanizmalarının görev doğruluğunu anlamlı ölçüde koruduğunu kanıtlamıştır. Iqbal ve Horvitz (2007) ile Bailey ve Iqbal (2008), görev sınırlarında (*task boundaries*) veya düşük zihinsel iş yükü anlarında sunulan bildirimlerin toparlanma süresini (*resumption lag*) belirgin biçimde kısalttığını bulgulamıştır. Ayrıca Iqbal ve Bailey (2008), akıllı bildirim yönetiminin toplam bilişsel yükü düşürdüğünü deneysel olarak doğrulamıştır.

Mekânsal erişim verimliliği açısından değerlendirildiğinde **Fitts Yasası** (MacKenzie, 1992), hedef boyutu büyüdükçe ve imlecin kat ettiği mesafe azaldıkça işaretleme süresinin logaritmik olarak azaldığını ortaya koyar. Ekranın üst kenarı ve fiziksel çentik çevresi sonsuz dikey sınır (*infinite edge*) avantajına sahip olduğundan imleç durdurma maliyeti düşmektedir. Ayrıca radyal menülerde yönelimsel kas hafızası ve açısal bölümleme (*sector precision*), doğrusal listelere kıyasla uzmanlık gelişimini ve erişim hızını artırmaktadır (Kurtenbach & Buxton, 1993).

Hızlı el yazısı ve işaret tanıma alanında ise ağır derin öğrenme modelleri gerektirmeyen şablon tabanlı geometrik tanıyıcılar öne çıkmaktadır. Wobbrock ve arkadaşları (2007) tarafından geliştirilen **`$1` Tek-Vuruş Tanıyıcı**, örnekleme ve açısal hizalama ile yüksek doğruluk sağlarken; Li (2010) tarafından geliştirilen **Protractor** kapalı form optimal açısal eşleme ile hesaplama karmaşıklığını düşürmüştür. Çok vuruşlu karmaşık şekiller için Vatavu, Anthony ve Wobbrock (2012) tarafından önerilen **`$P` Nokta-Bulutu Tanıyıcı**, vuruş sırasından ve yönünden bağımsız eşleştirme kabiliyeti kazandırmıştır. Doğrusal sadeleştirme için klasik **Ramer-Douglas-Peucker** algoritması (Douglas & Peucker, 1973) gürültülü çizim noktalarını minimal köşe kümesine indirgeyerek yapısal öznitelik çıkarımını hızlandırmaktadır. Kullanılabilirlik ve öznel zihinsel yük ölçümlerinde ise **System Usability Scale — SUS** (Brooke, 1996; sıfat derecelendirme ölçeği için Bangor, Kortum & Miller, 2009) ve altı boyutlu **NASA-TLX** (Hart & Staveland, 1988) literatürde altın standart olarak kabul edilmektedir.

| Karşılaştırma Boyutu | Standart macOS HUD & Bildirim Merkezi | Tipik Üçüncü Parti Çentik Eklentileri | Önerilen DynamicNotch Mimarisi |
| :--- | :--- | :--- | :--- |
| **Çentik & Kapsül Çift-Kip Uyumu** | Yok (çentik yalnızca boş alan) | Genellikle yalnızca çentikli veya sabit piksel | Çentikli (`NotchShape`) ve Çentiksiz/Harici Ekran (`DynamicIslandShape`) otomatik adaptasyon |
| **Pencere ve Animasyon Kararlılığı** | Sistem kontrolünde | Dinamik `setFrame` kaynaklı AppKit Auto Layout titremesi | Sabit Tuval Penceresi (*Fixed-Canvas*) + `sizingOptions = []`, 120 Hz ProMotion |
| **Çoklu Eşzamanlı Canlı Etkinlik** | Dağınık menü bar ikonları | Tek aktif kart, diğerleri gizlenir | 3 Yuvalı (*Main + Sağ Uydu + Sol Uydu*) bağımsız Uydu Küresi (*Satellite Orb*) orkestrasyonu |
| **Alt Sistem Gözlem Kapsamı** | Ayrı uygulamalara dağılmış | Yalnızca medya + dosya rafı veya sınırlı HUD | 14 gözlemci: Medya/LRC, Ses/AirPods 3D, Parlaklık/Klavye ALS filtre, İndirme EMA, Ekran Kaydı `lsof`, Alıntı OCR, Takvim, Disk, Hotspot, Pano, Odak, Kilit |
| **Etkileşim ve Giriş Modalitesi** | Doğrusal menüler ve pencere değişimi | Tıklama/hover kartı | 8+1 Radyal Jiggle Hızlı Eylem Menüsü, Uzay Geçişi ve 4-Katmanlı *Scribble* El Yazısı/Sembol Motoru |
| **Dış Bağımlılık & Güvenlik Modeli** | İşletim sistemi yerleşik | Çoğunlukla Lottie/Sparkle vb. üçüncü parti paketler | 0 dış paket bağımlılığı; saf Apple çerçeveleri + RFC 7636 PKCE OAuth |

Literatürdeki bu çalışmalar incelendiğinde; çevresel ekran sezgileri (Mankoff vd., 2003), aracılanmış kesinti yönetimi (McFarlane, 2002), radyal işaretleme menüleri (Kurtenbach & Buxton, 1993) ve hafif el yazısı tanıma algoritmalarını (`$1`, `$P`, Protractor, Vision OCR) **tek bir donanım-uyumlu macOS pencereleme çekirdeğinde** birleştiren ve bunu 120 Hz telemetri ile SUS/NASA-TLX protokolleri üzerinden doğrulayan bütünleşik bir sistem araştırması bulunmamaktadır. Bu eksiklik projenin temel bilimsel boşluğunu oluşturmaktadır.

### 3.3. Özgün Değer

Projenin bilimsel ve teknolojik özgün değeri beş ana eksende somutlaşmaktadır:

1. **Sabit Tuval Penceresi (*Fixed-Canvas NSWindow*) ve Kilit Korumalı Bellek İçi Geometri Motoru:** AppKit pencere çerçevesini her animasyon karesinde `window.setFrame` ile yeniden boyutlandırmak yerine maksimum genişlik ve yükseklikte (`0.64 × ekran genişliği` ∈ `[620, 960] × 380 pt`) sabit bir katmanlı panel oluşturularak (`NSHostingView.sizingOptions = []`), tüm geometrik yay deformasyonlarının Metal destekli SwiftUI çizim hattında gerçekleşmesi sağlanmaktadır. Kullanıcı tercihleri `NSLock` korumalı bellek içi önbellekte tutulmakta, 120 Hz animasyon sırasında `UserDefaults` senkron IPC gecikmesi sıfırlanmaktadır.
2. **Çift-Kip Adaptif Süreklilik (Kübik *Squircle* Çentik ve Yüzen Kapsül):** Fiziksel çentik bulunan ekranlarda üst çerçeveyle birleşen içbükey kulaklı (`topEarRadius` ve `0.448` kübik kontrol katsayılı) `NotchShape`; çentiksiz veya harici ekranlarda ise `186×34 pt` taban boyutlu, sürekli eğrilikli (`DynamicIslandShape`) yüzen kapsül geometrisi otomatik veya kullanıcı tercihine göre hesaplanmaktadır.
3. **Aracılanmış Öncelik Kuyruğu ve 3 Yuvalı Uydu Küresi (*Satellite Orb*) Orkestrasyonu:** 9 kalıcı canlı etkinlik (*LiveActivity*) ve 30 anlık/etkileşimli uyarı (*Alert*) kategorisi, `10`–`150` arası öncelik ağırlıkları, yerinde güncelleme (*in-place coalescing*) kuralları ve 300 saniyelik duraklama koruma zamanlayıcısı (*liveActivityIdleRetentionDuration*) ile yönetilmektedir. İkinci ve üçüncü eşzamanlı etkinlikler ana çentikle karşılıklı dışlama (*mutual exclusivity*) garantisiyle sağ/sol dairesel Uydu Kürelerine (`28 pt`) yönlendirilerek tek dokunuşla ana yuvaya takas edilebilmektedir.
4. **Düşük Yük Olay Güdümlü Gözlemci Mimarisi ve Donanım Niyeti Filtreleme:** İndirme takibi için `DispatchSourceFileSystemObject` VNODE ve `NSMetadataQuery` + Üstel Hareketli Ortalama (EMA, $\alpha = 0.70$), ekran/klavye parlaklığı için ortam ışığı sensörü (ALS) sapmalarını fiziksel kullanıcı tuşlamalarından ayıran adım eşiği filtreleri (`0.009` ve `0.045`), ekran kaydı sahte uyarılarını önlemek için `sysctl` + `lsof` aktif `.mov/.mp4` dosya tanıtıcısı doğrulaması ve `SkyLight.framework` üzerinden Mission Control / Tam Ekran / Kilit Ekranı uzay farkındalığı geliştirilmiştir.
5. **4-Katmanlı Hibrit *Scribble* El Yazısı ve Sembol Tanıma Motoru:** Ağır sinir ağları indirmeden anlık yanıt verebilmek için (i) Ramer-Douglas-Peucker basitleştirme ve topolojik dolanım/kesişim analizli Yapısal Geometrik Sınıflandırıcı, (ii) vuruştan bağımsız `$P` Nokta Bulutu Eşleştiricisi, (iii) sıralı çoklu çizgi + Protractor açısal kosinüs uzaklık hibriti ve (iv) 4 kopyalı yatay döşeme tekniği ile küçük harf/tek karakter doğruluğunu artıran Vision OCR (`VNRecognizeTextRequest`) + Kiril homoglyf filtresi kademeli olarak birleştirilmiştir.

### 3.4. Amaç, Somut Hedefler, Araştırma Soruları ve Hipotezler

**Genel Amaç:** macOS kullanıcılarının sistem durumu takibi ve günlük mikro-üretkenlik görevleri sırasında yaşadığı görsel tıkanmayı, uygulama bağlamı değiştirme maliyetini ve bilişsel yükü en aza indiren; donanım geometrisine uyarlanabilir, sıfır harici bağımlılıklı *DynamicNotch* ekosistemini tam kapsamıyla gerçekleştirmek, teknik performans sınırlarını profillemek ve kontrollü kullanıcı deneyleri ile ampirik olarak doğrulamaktır.

**Somut Hedefler:**
- **H1:** Sabit tuval tabanlı pencereleme ve 120 Hz ProMotion yay fiziği ile kare düşme oranını $<\%1$, boşta (idle) CPU kullanımını $<\%1.0$ ve bellek ayak izini $<120\text{ MB}$ sınırında tutan kararlı bir yerel macOS çekirdeği oluşturmak.
- **H2:** Fiziksel çentikli (MacBook Pro/Air), çentiksiz (MacBook Air M1/iMac) ve harici monitör yapılandırmalarında %100 uyumlu çift-kip geometri hesaplayıcı ve Mission Control / Tam Ekran / Kilit Ekranı farkındalığına sahip uzay yöneticisini gerçekleştirmek.
- **H3:** 14 sistem gözlemcisini ve 15 araçlı Radyal Hızlı Eylem Menüsü + 3 yuvalı Uydu Küresi orkestrasyonunu harici üçüncü parti paket kullanmadan doğrulamak.
- **H4:** 4-katmanlı hibrit *Scribble* motorunda hedef matematiksel semboller ve kısa alfasayısal diziler için $\ge \%90$ tanıma doğruluğu ve $<50\text{ ms}$ yerel çıkarım gecikmesi elde etmek.
- **H5:** Denek içi ($N \ge 24$) HCI deneylerinde mevcut macOS yerleşik iş akışına kıyasla görev tamamlama süresinde $\ge \%20$ azalma ve NASA-TLX toplam iş yükü puanında istatistiksel olarak anlamlı düşüş ($p < 0.05$) göstermek.
- **H6:** System Usability Scale (SUS) ortalama skorunun $\ge 80$ (Bangor vd. ölçeğine göre "Mükemmel" / A sınıfı) seviyesine ulaşmasını sağlamak.

**Araştırma Soruları (AS) ve Hipotezler (Hip):**
- **AS1:** Çevresel çentik/kapsül etkileşim modeli, standart macOS HUD ve ayrı uygulama iş akışlarına kıyasla görev tamamlama süresini ve kullanıcıların algıladığı zihinsel iş yükünü nasıl etkiler?
  - **Hip1:** *DynamicNotch* kullanımı, kontrollü mikro-üretkenlik görevlerinde standart macOS iş akışına göre ortalama görev tamamlama süresini ve NASA-TLX bilişsel yük skorunu istatistiksel olarak anlamlı düzeyde azaltacaktır ($p < 0.05$, orta-büyük etki büyüklüğü Cohen's $d \ge 0.50$).
- **AS2:** Aracılanmış öncelik kuyruğu ve 3 yuvalı Uydu Küresi tasarımı, çoklu eşzamanlı etkinlik yönetiminde kullanıcıların algıladığı kullanılabilirlik ve durumsal farkındalık düzeyini nasıl etkiler?
  - **Hip2:** 3 yuvalı Uydu Küresi ve radyal hızlı eylem menüsü mimarisi, $\ge 80$ ortalama SUS skoru elde ederek yüksek algılanan kullanılabilirlik sağlayacaktır.
- **AS3:** Sabit tuval (`Fixed-Canvas NSWindow`), bellek içi kilitli geometri önbelleği ve VNODE/olay-güdümlü gözlemci tasarımı, sistem kaynak tüketimi ve 120 Hz animasyon akıcılığı üzerinde nasıl bir performans profili üretir?
  - **Hip3:** Olay güdümlü gözlemciler ve Sabit Tuval mimarisi, yoğun eşzamanlı senaryoda dahi dinamik pencere yeniden boyutlandırmaya kıyasla belirgin biçimde düşük frame-pacing sapması ve $<\%1.0$ boşta CPU tüketimi sunacaktır.
- **AS4:** Geometrik + `$P` + Sıralı Çoklu Çizgi + Vision OCR birleşimli 4 katmanlı *Scribble* mimarisi, tekil katmanlara göre sembol ve karakter tanıma doğruluğunu ne ölçüde iyileştirir?
  - **Hip4:** Aşamalı 4-katmanlı hibrit sınıflandırıcı, tek başına Vision OCR kullanımına kıyasla matematiksel sembollerde ve izole harf çizimlerinde anlamlı düzeyde daha yüksek doğruluk ($p < 0.05$) ve daha düşük tepki süresi sağlayacaktır.

---

## BÖLÜM 4. YÖNTEM

### 4.1. Araştırma Tasarımı

Araştırma **iki fazlı ardışık karma mühendislik ve deneysel HCI yöntemi** üzerine kurulmuştur:
- **Faz I (Sistem Mühendisliği ve Çekirdek Gerçekleştirim):** Swift 5.9+ / AppKit / SwiftUI tabanlı altı katmanlı yazılım mimarisinin (`App`, `Core`, `Observers`, `Features`, `UI`, `Utilities`) geliştirilmesi, donanım/işletim sistemi kenar durumlarının (`macOS 14.0+`–`26.x`) birim ve entegrasyon testleriyle giderilmesi. Mevcut *DynamicNotch v1.9.10* sürümü (133 Swift dosyası, 42.002 satır, 21 MB `.app` paketi) bu mimari tasarımın işler doğrulama temelini oluşturmaktadır.
- **Faz II (Nicel Performans Telemetrisi ve Kontrollü Kullanıcı Çalışması):** Geliştirilen yazılım üzerinde donanım tabanlı profil ölçümlerinin (`Xcode Instruments`, `powermetrics`, `XCTest` metrikleri) alınması ve $N \ge 24$ katılımcılı, karşıt dengeli (*counterbalanced*) denek içi (*within-subjects*) kullanılabilirlik deneylerinin yürütülmesi.

### 4.2. Sistem Mimarisi ve Algoritmik Tasarım

#### 4.2.1. Altı Katmanlı Modüler Mimari

```text
+-----------------------------------------------------------------------------+
|                        UYGULAMA VE YAŞAM DÖNGÜSÜ (App)                      |
|  DynamicNotchApp (@main AppKit) -> AppDelegate (Menü Çubuğu, URL Scheme,    |
|  11 Küresel Kısayol Yöneticisi: Option+Shift+[V,T,H,E,C,P,N,R,S,W], F5/F6) |
+--------------------------------------+--------------------------------------+
                                       |
        +------------------------------+------------------------------+
        v                                                             v
+-----------------------------------+   +-------------------------------------+
|   OLAY VE SİSTEM GÖZLEMCİLERİ     |   |    ÜRETKENLİK VE ÖZELLİK MOTORLARI  |
|        (Observers - 14 Modül)     |   |          (Features - 92 Dosya)      |
| - MediaObserver (MediaRemote/AE)  |   | - SpotifyAPIService (OAuth PKCE)    |
| - Volume & Brightness & KbdHUD    |   | - LyricsService (LRCLIB + LRC Sync) |
| - Battery (IOKit) & Bluetooth     |   | - ScribbleRecognitionEngine (4-Kat) |
| - Network (NWPath/CoreWLAN)       |   | - AirPods 3D/HEVC & AudioRoute      |
| - Download (VNODE + Metadata)     |   | - Calendar (EventKit+MeetLink)      |
| - ScreenRecording (CGS+sysctl+lsof|   | - Shelf (QLThumbnail), Drives,      |
| - Screenshot (FSEvents + OCR)     |   |   Hotspot, QuickNote/Reminder,      |
| - Timer (LogStream+Local) & Focus |   |   Clipboard (Cmd-Hold), LockScreen  |
| - Clipboard & LockScreen          |   | - SatelliteOrb (28pt Bağımsız HUD)  |
+-----------------+-----------------+   +------------------+------------------+
                  |                                        |
                  +--------------------+-------------------+
                                       v
+-----------------------------------------------------------------------------+
|            MERKEZİ DURUM MAKİNESİ VE ORKESTRASYON (Core/Notch)              |
|  NotchViewModel (Öncelik Kuyruğu: 10..150, Yerinde Birleştirme, 300s Tutma) |
|  NotchState (9 LiveActivity + 30 Alert) | QuickActionManager (15 Araç)      |
|  NotchContentRouter (3-Slot Yönlendirme: Ana Çentik + Sağ/Sol Uydu Küresi)  |
+--------------------------------------+--------------------------------------+
                                       v
+-----------------------------------------------------------------------------+
|          PENCERELEME, GEOMETRİ VE ANİMASYON MOTORU (Core/Window & Anim)     |
|  NotchPanel (Fixed-Canvas NSHostingView sizingOptions=[])                   |
|  SkyLightSpaceBridge (Mission Control 0x9 Maskesi, Kilit Ekranı Düzeyi 400) |
|  NotchPositionCalculator (NSLock Önbellek, Fiziksel vs Yüzen Kapsül)        |
|  NotchSizeCalculator (Runtime NSString Ölçümü + 0.60 Ekran Kısıtı)          |
|  NotchShape (0.448 Squircle + TopEar) | DynamicIslandShape | SpringConfig   |
+-----------------------------------------------------------------------------+
```

#### 4.2.2. Uyarlanabilir Geometri ve Sabit Tuval Matematiği

1. **Çift-Kip Ekran Tespiti ve Kanat Genişlikleri (`NotchPositionCalculator`):**
   Sistem `automatic`, `physicalNotch` ve `floatingCapsule` kiplerini destekler. Fiziksel çentik genişliği `NSScreen.auxiliaryTopLeftArea` ve `auxiliaryTopRightArea` boşluğundan dinamik ölçülür; donanım bilgisi eksikse güvenli üst iç boşluk (`safeAreaInsets.top`) değerine göre `40+ pt → 212 pt` (MacBook Pro 14"/16"), `20..40 pt → 184 pt` (MacBook Air 13.6"/15.3") ve varsayılan `160 pt` atanır. Çentiksiz veya harici ekranlarda ise menü çubuğunun `10 pt` altında veya ekran üst kenarında konumlanan $186 \times 34\text{ pt}$ boyutlu yüzen kapsül (*Floating Dynamic Island*) oluşturulur. Fiziksel çentikli kompakt kipte toplam yatay genişlik şu formülle hesaplanır:

   $$W_{\text{compact}} = W_{\text{notch}} + 2 \cdot W_{\text{wing}} + 2 \cdot R_{\text{topEar}}$$

   Burada $W_{\text{wing}} = 42.0\text{ pt}$ ve $R_{\text{topEar}} = 10.0\text{ pt}$ değerindedir.

2. **Kübik Bezier Çentik Konturu (`NotchShape`):**
   Çentiğin ekran üst çerçevesiyle pürüzsüz birleşmesi için üst köşelerde $R_{\text{top}} = \min(\text{topEarRadius}, 0.25w, 0.45h)$ konkav kulak eğrileri $(0.55 R_{\text{top}}, 0.45 R_{\text{top}})$ kontrol çarpanlarıyla, alt köşelerde ise Apple'ın sürekli eğrilikli ($G^2$ benzeri) *squircle* estetiğini üreten $c = 0.448$ kübik Bezier kontrol çarpanıyla dış hat çizilir:

   $$P_{\text{ctrl,1}} = \left(x_{\text{wall}}, \, y_{\max} - c \cdot R_{\text{bot}}\right), \qquad P_{\text{ctrl,2}} = \left(x_{\text{wall}} + c \cdot R_{\text{bot}}, \, y_{\max}\right)$$

   Üst çerçeveye yapışan kısımda beyaz çizgi parlamasını önlemek amacıyla `NotchRimShape` üst yatay segmenti çizmeden yalnızca sol-alt-sağ konturu işler.

3. **Sabit Tuval Penceresi (*Fixed-Canvas Window*):**
   AppKit'in `updateConstraintsForSubtreeIfNeeded` sonsuz düzen döngülerini (*crash loop*) ve pencere *backing store* titremelerini önlemek için ana panel genişliği $W_{\text{canvas}} = \lceil \min(\max(0.64 \cdot W_{\text{screen}}, 620), 960) \rceil$, yüksekliği $H_{\text{canvas}} = 380\text{ pt}$ olarak sabitlenir ve `NSHostingView.sizingOptions = []` atanır. Uydu küresi penceresi de benzer biçimde $360 \times 260\text{ pt}$ sabit tuval üzerinde konumlanır. Açık pencere genişlikleri `NotchSizeCalculator` tarafından çalışma zamanında `NSString.size(withAttributes:)` ile ölçülüp $0.60 \cdot W_{\text{screen}}$ üst sınırına kırpılır.

4. **Yay Fiziği (`SpringConfig`) ve Radyal Geometri (`QuickActionMenuGeometryEngine`):**
   Tüm durum geçişleri merkezi sönümlü harmonik yay parametreleriyle tanımlanır: genişleme `(response: 0.44, damping: 0.64)`, kompakt kanat açılımı `(0.36, 0.66)`, kapanma `(0.36, 0.82)`, uydu küresi açılımı `(0.38, 0.68)`. Radyal Hızlı Eylem Menüsü, $260 \times 260\text{ pt}$ alanda $R = 80\text{ pt}$ yarıçaplı çember üzerinde $46 \times 46\text{ pt}$ boyutundaki 8 aracı saat yönünde $\theta_k = k \cdot 45^\circ$ ($k \in \{0,\dots,7\}$) açılarına yerleştirir; merkez buton (varsayılan Masaüstü Uzayları `.spaces`) ise $(0,0)$ koordinatında yer alır ve iOS tarzı *Jiggle* düzenleme moduyla kişiselleştirilebilir.

#### 4.2.3. Öncelik Kuyruğu ve 3 Yuvalı Uydu Küresi (*Satellite Orb*) Orkestrasyonu

`NotchViewModel`, `NotchState.ContentType` altındaki **9 kalıcı canlı etkinlik** (`.onboarding/.welcomeGreeting` [150], `.screenRecording` [100], `.timer` [85], `.nowPlaying` [80], `.calendarEvent` [76], `.hotspot` [74], `.externalDrive` [72], `.download` [70]) ve **30 geçici/etkileşimli uyarıyı** tekil durum makinesinde yönetir.
- **Yerinde Birleştirme (*In-Place Coalescing*):** Ardışık ses, parlaklık, indirme ve zamanlayıcı güncellemeleri (`updatesInPlace == true`) çentik kapatılmadan doğrudan değer günceller.
- **5 Dakika Duraklama Koruması (`liveActivityIdleRetentionDuration = 300 s`):** Duraklatılan medya veya zamanlayıcı 300 saniye boyunca erişilebilir kalır; süre dolduğunda diğer etkinliği gölgelememek için temizlenir.
- **3-Slot Karşılıklı Dışlama Kuralı:** Eşzamanlı ikinci canlı etkinlik (veya ana çentik etkileşimli kartla doluyken birincil etkinlik) **Sağ Uydu Küresi**ne (`28 pt` dairesel kapsül), ikincil anlık uyarılar ise gerektiğinde **Sol Uydu Küresi**ne yönlendirilir. Uydu küresine tıklandığında `swapLiveActivities()` ile ana çentik içeriğiyle yay animasyonlu yer değiştirme gerçekleşir; hiçbir içerik aynı anda iki yuvada yinelenmez.

#### 4.2.4. Dört Katmanlı Hibrit *Scribble* El Yazısı ve Sembol Tanıma Motoru

`ScribbleRecognitionEngine`, harici ağ bağlantısı veya ağır model dosyası gerektirmeyen dört aşamalı bir tanıma boru hattı işletir:

1. **Katman 1 — Yapısal Geometrik Sınıflandırıcı:**
   Kullanıcı çizimleri önce $140 \times 140$ normlanmış uzaya alınır ve $\varepsilon = 2.0$ toleranslı **Ramer-Douglas-Peucker** algoritmasıyla köşe sayısına indirgenir (Douglas & Peucker, 1973). Çokgen kapanım oranı, en-boy oranı, kendi kendine kesişim (*self-intersection*) sayısı, işaretli alan (*signed shoelace area*) ve kıvrım yönüne göre matematiksel ve yapısal semboller (`∞`, `✓`, `+`, `-`, `=`, `≠`, `÷`, `×`, `π`, dörtgen, üçgen, daire, oklar) milisaniye altı sürede kesin kurallarla ayrıştırılır.
2. **Katman 2 — `$P` Nokta-Bulutu Eşleştiricisi (*Point-Cloud Matcher*):**
   Vuruş sırasından bağımsız olarak çizilmesi olası kalp, yıldız, kontrol işareti gibi çok vuruşlu semboller $N=32$ noktaya yeniden örneklenerek Açgözlü Nokta-Bulutu Uzaklık (*Greedy Cloud Matching*; Vatavu vd., 2012) metriği ile eşleştirilir.
3. **Katman 2.5 — Sıralı Çoklu Çizgi ve Protractor Melezi:**
   Küçük/büyük harfler (`a-z`, `A-Z`), rakamlar (`0-9`) ve noktalama işaretleri için her vuruşun ayrı yönelimsel poligon vektörleri $\mathbf{v}_s$ ile başlangıç yön tanjantı $\theta_0$ birleştirilir; şablonlarla Protractor açısal kosinüs uzaklığı hesaplanır (Wobbrock vd., 2007; Li, 2010):

   $$d_{\text{angular}}(\mathbf{u}, \mathbf{v}) = \arccos \left( \frac{\sum_i (u_i \cos \theta + v_i \sin \theta)}{\|\mathbf{u}\| \|\mathbf{v}\|} \right)$$

4. **Katman 3 — Çift Geçişli Apple Vision OCR (`VNRecognizeTextRequest`) ve Yatay Döşeme:**
   Çok karakterli kelimeler, belirsiz harfler veya sayı dizileri için çizim bitmap üzerine rasterleştirilir; tek karakterlerin Vision motorunca metin yerine gürültü olarak elenmesini engellemek üzere karakterin **4 kopyalı yatay döşemesi (*4-copy horizontal tiling*)** oluşturularak çift geçişli (*ham tanıma + dil düzeltmeli tanıma*) OCR çalıştırılır, ardından Kiril homoglyf düzeltmesi (`А→A`, `В→B`, `С→C`, `Е→E`, `Н→H`, `К→K`, `М→M`, `О→O`, `Р→P`, `Т→T`, `Х→X`) uygulanır. Tanınan karakter/sembol **Katman 4**'te Quartz HID `CGEvent.keyboardSetUnicodeString` aracılığıyla o an odaklanılan macOS uygulamasına sıfır gecikmeyle yazdırılır.

#### 4.2.5. Sistem Gözlemcileri ve Güvenli Entegrasyon Protokolleri

14 gözlemci düşük yük ilkeleriyle tasarlanmıştır:
- **İndirme Hızı Yumuşatma (`DownloadObserver`):** Safari `.download`, Chrome `.crdownload` ve Firefox `.part` dosyaları `~/Downloads` üzerinde VNODE `DispatchSource` ile izlenir; anlık hız dalgalanmaları Üstel Hareketli Ortalama (EMA) ile kararlı hâle getirilir:

  $$v_t = 0.30 \, v_{t-1} + 0.70 \, \hat{v}_t$$

- **ALS Gürültü Filtreleme (`BrightnessObserver`, `KeyboardBrightnessObserver`):** Ortam ışığı sensörünün otomatik parlaklık ayarlamalarının sahte HUD açmasını önlemek için ekran parlaklığında $\Delta b \ge 0.009$, klavye aydınlatmasında $\Delta k \ge 0.045$ adım eşiği ve donanım tuş olayı (`NX_SUBTYPE_AUX_CONTROL_BUTTONS`, `keyCode 21/22`) korelasyonu uygulanır.
- **Aktif Ekran Kaydı Doğrulaması (`ScreenRecordingObserver`):** `CGSIsScreenWatcherPresent()` ön geçidini takiben `sysctl(KERN_PROC_ALL)` ve `/usr/sbin/lsof -p <pid> -Fn` üzerinden yalnızca etkin `.mov/.mp4` dosya tanıtıcısı açık olan `screencapture` süreçleri canlı etkinlik sayılır; geri sayım/araç çubuğu anları filtrelenir.
- **OAuth 2.0 PKCE Medya ve Senkron Sözler:** Spotify Web API bağlantısı istemci sırrı gömmeden SHA-256 tabanlı RFC 7636 PKCE ile `ASWebAuthenticationSession` üzerinden gerçekleştirilir; şarkı sözleri LRCLIB + `lyrics.ovh` üzerinden `NSCache` (kapasite: 120) ile eşzamanlı LRC zaman damgalı sunulur.
- **Uzay ve Tam Ekran Köprüsü (`SkyLightSpaceBridge`):** `SkyLight.framework` dinamik bağlama ile Mission Control / App Exposé / Masaüstünü Göster (`mask = 0x9`) etkinliğinde etkileşim askıya alınır; Masaüstü Uzay Geçiş Aracı (`DesktopSpacesSwitcherView`), uygulamayı öne alma, pencere PID odaklama ve `CGEvent` Ctrl+Ok tuşu stratejileriyle 3 aşamalı güvenli uzay geçişi sağlar.

### 4.3. Deneysel Test Protokolü ve Veri Toplama Araçları

#### 4.3.1. Sistem Performansı, Animasyon Akıcılığı ve Enerji Telemetrisi

Önerilen mimari, Apple Silicon (`arm64`, macOS 14.0+ / 26.x) ProMotion (120 Hz) destekli MacBook Pro test donanımı üzerinde **4 kontrollü yük senaryosunda** profilenecektir:
1. **Senaryo S1 (Boşta Bekleme / Idle):** Arka planda 14 gözlemci pasif dinlemedeyken 15 dakikalık ölçüm.
2. **Senaryo S2 (120 Hz Dinamik Geçiş):** Aralıksız 60 saniye boyunca kompakt ↔ genişletilmiş yay animasyonları ve hover takipleri (`Core Animation Instrument` ve `CADisplayLink`/ekran yenileme hızı ölçümü).
3. **Senaryo S3 (Çoklu Eşzamanlı Uydu Yükü):** Eşzamanlı Spotify medya + AudioVisualizer spektrum + aktif geri sayım sayacı + indirme takibi çalışırken (3-slot aktif) 5 dakikalık ölçüm.
4. **Senaryo S4 (Yoğun Bilgisayarlı Görme / Scribble OCR Yükü):** *Scribble* el yazısı ve ekran görüntüsü *Vision OCR* tanıma ardışık 50 çağrı profillemesi.

Her senaryoda `Xcode Instruments` (*Time Profiler*, *Core Animation*, *Allocations*, *Energy Log*), `powermetrics` ve `XCTest` metrikleri aracılığıyla **ortalama %CPU, Tepe RAM (MB), 120 Hz Kare Düşme Oranı (Dropped Frames %), Uyandırma Sayısı (Idle Wakeups/s), Güç/Enerji Etkisi (mW / Energy Impact) ve Scribble Gecikmesi (ms)** kayıt altına alınacaktır. Ayrıca *Scribble* modülü için her biri 5 katılımcı tarafından yazılan $\ge 25$ karakter/sembol sınıfından oluşan kontrollü bir test veri setiyle sınıflandırma doğruluğu (Confusion Matrix, F1-skoru, tek katman vs. 4-katmanlı ablasyon karşılaştırması) hesaplanacaktır.

#### 4.3.2. Kontrollü Kullanıcı Deneyimi (HCI) Deneyi Protokolü

- **Örneklem Büyüklüğü ve Güç Analizi:** Eşleştirilmiş iki grup karşılaştırması (*paired t-test / Wilcoxon*, iki yönlü $\alpha = 0.05$, hedef güç $1 - \beta = 0.80$, beklenen orta-büyük etki büyüklüğü $d = 0.60$) için G\*Power analizi gereği en az **$N = 24$ (yedeklerle $N = 28$)** aktif macOS kullanıcısı üniversite öğrencisi ve bilgi çalışanı çalışmaya dahil edilecektir.
- **Deney Deseni:** Öğrenme ve yorgunluk etkisini dengelemek amacıyla **2 × 2 Karşıt Dengeli Denek İçi (*Counterbalanced Within-Subjects*)** tasarım kullanılacaktır (Grup A: önce Standart macOS, sonra DynamicNotch; Grup B: önce DynamicNotch, sonra Standart macOS). Her iki oturum arasında en az 5 dakika dinlenme ve araç tanıtım (*warm-up*) süresi verilecektir.
- **Standartlaştırılmış 5 Görev Senaryosu:**
  - *G1 (Çoklu Çevresel Kontrol):* Arka planda müzik çalarken sistem sesini ve klavye parlaklığını belirli hedef kademelere getirme ve kalan zamanlayıcı süresini doğrulama.
  - *G2 (Bağlam Koruyucu Alıntı ve Pano İş Akışı):* Ekranın bir bölümünden alıntı alıp içindeki metni OCR ile kopyalama ve hedef belgeye önceki pano öğesiyle birlikte yapıştırma.
  - *G3 (Hızlı Fikir Kaydı ve Masaüstü Geçişi):* Tam ekran belge penceresinden çıkmadan kısa bir not ve anımsatıcı ekleyip farklı bir macOS Masaüstü Uzayına (*Space*) geçiş yapma.
  - *G4 (Uydu Takibi ve Çakışma Yönetimi):* Bir dosya indirilirken ve zamanlayıcı işlerken aktif medya denetimi ile uydu yuvaları arasında geçiş yapma.
  - *G5 (Sembol ve Kısa Metin Girişi — Scribble):* Matematiksel sembol dizisini (`∞`, `≠`, `÷`) ve kısa kelimeyi fare/izleme dörtgeni üzerinden çizerek açık metin alanına aktarma.
- **Ölçüm Araçları:**
  1. **Görev Performans Logları:** Görev Tamamlama Süresi (saniye), Hata/Yanlış Tıklama Sayısı, Fitts Yasası imleç katetme mesafesi ve hareket süresi bileşenleri.
  2. **System Usability Scale (SUS) — Türkçe Uyarlaması (Brooke, 1996):** 10 maddelik 5'li Likert ölçeği (0–100 puan; tek maddeler $x_i - 1$, çift maddeler $5 - x_i$, toplam $\times 2.5$). Sonuçlar Bangor ve arkadaşlarının (2009) sıfat ölçeğiyle yorumlanacaktır.
  3. **NASA-TLX Bilişsel İş Yükü Ölçeği (Hart & Staveland, 1988):** Zihinsel Talep, Fiziksel Talep, Zamansal Talep, Performans, Çaba ve Hayal Kırıklığı olmak üzere 6 alt ölçek (0–100 puan).

### 4.4. Veri Analizi Yöntemleri

Toplanan nicel performans ve kullanıcı verilerinin dağılım normalliği **Shapiro-Wilk Testi** ile incelenecektir. Normal dağılım koşulunu sağlayan değişkenlerde koşullu farklar **Eşleştirilmiş Örneklemler *t*-Testi (*Paired Samples t-Test*)** ve **Cohen's $d$** etki büyüklüğü ile; normallik varsayımını sağlamayan veya sıralı ölçekli verilerde ise **Wilcoxon İşaretli Sıralar Testi (*Wilcoxon Signed-Rank Test*)** ve $r = Z / \sqrt{N}$ etki büyüklüğü ile analiz edilecektir. SUS ölçeğinin iç tutarlılığı **Cronbach Alfa ($\alpha$)** katsayısıyla denetlenecek; Fitts Yasası değerlendirmesinde ise hareket süresi ($MT$) ile zorluk indeksi ($ID = \log_2(2D/W)$) arasındaki doğrusal regresyon ($R^2$) hesaplanacaktır. Tüm analizlerde anlamlılık düzeyi $p < 0.05$ kabul edilecektir.

---

## BÖLÜM 5. PROJE YÖNETİMİ

### 5.1. İş Paketleri (İP) ve 12 Aylık İş-Zaman Çizelgesi

| İş Paketi (İP) | Tanımı ve Kapsamı | Sorumlu | Başarı Ölçütü / Çıktı | Aylar (1–12) |
| :--- | :--- | :--- | :--- | :--- |
| **İP1: Literatür, Gereksinim ve Deney Tasarımı** | HCI kesinti literatürünün derlenmesi, etik kurul başvurusunun yapılması, deney görevleri ve SUS/NASA-TLX formlarının hazırlanması | Yürütücü, Danışman | Etik Kurul Onayı, Deney Protokolü Dokümanı | Ay 1–2 |
| **İP2: Çekirdek Pencereleme ve Çift-Kip Geometri Motoru** | `NotchPanel` (Fixed-Canvas), `SkyLightSpaceBridge`, `NotchPositionCalculator` (`NSLock`), `NotchShape`/`DynamicIslandShape` ve `SpringConfig` geliştirilmesi | Yürütücü | `v1.x` Çekirdek Modül Doğrulaması (<%1 kare düşme hedefi) | Ay 2–4 |
| **İP3: Sistem Gözlemcileri, 3-Slot Uydu Küresi ve Radyal Menü** | 14 sistem gözlemcisinin (IOKit, CoreAudio, VNODE, lsof, OAuth PKCE, LRCLIB, EventKit), öncelik kuyruğunun, Uydu Kürelerinin ve Jiggle Radyal Menünün kodlanması | Yürütücü, Ortak(lar) | Modüler Entegrasyon Test Raporu (14 gözlemci + 15 araç) | Ay 4–7 |
| **İP4: 4-Katmanlı Scribble Motoru ve Ablasyon Testi** | Geometrik sınıflandırıcı, `$P`, Sıralı Çoklu Çizgi/Protractor ve 4-kopyalı Vision OCR + Kiril homoglyf filtresi geliştirilmesi ve doğruluk testi | Yürütücü | Scribble doğruluk matrisi ($\ge \%90$ doğruluk, $<50\text{ ms}$) | Ay 6–8 |
| **İP5: Performans Telemetrisi ve Kullanıcı (HCI) Deneyleri** | `Xcode Instruments` yük/enerji profillemesi ve $N \ge 24$ katılımcılı karşıt dengeli denek içi kullanılabilirlik testlerinin yürütülmesi | Yürütücü, Ortak(lar), Danışman | Ham Telemetri CSV'leri, SUS & NASA-TLX Veri Seti | Ay 8–10 |
| **İP6: İstatistiksel Analiz, Raporlama ve Yaygın Etki** | Shapiro-Wilk / Paired t-test / Wilcoxon analizleri, TÜBİTAK Sonuç Raporu, akademik bildiri/makale yazımı ve sürüm paketleme | Tüm Ekip & Danışman | TÜBİTAK 2209-A Sonuç Raporu, Bildiri/Makale Taslağı, `.app/.dmg` | Ay 10–12 |

**Gantt İş-Zaman Çizelgesi:**

| İş Paketi | Ay 1 | Ay 2 | Ay 3 | Ay 4 | Ay 5 | Ay 6 | Ay 7 | Ay 8 | Ay 9 | Ay 10 | Ay 11 | Ay 12 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **İP1** (Literatür & Protokol) | █ | █ | | | | | | | | | | |
| **İP2** (Pencere & Geometri Çekirdeği) | | █ | █ | █ | | | | | | | | |
| **İP3** (14 Gözlemci, Uydu & Radyal Menü) | | | | █ | █ | █ | █ | | | | | |
| **İP4** (4-Katmanlı Scribble & OCR) | | | | | | █ | █ | █ | | | | |
| **İP5** (Telemetri & HCI Deneyi $N\ge 24$) | | | | | | | | █ | █ | █ | | |
| **İP6** (Analiz, Sonuç Raporu & Yayın) | | | | | | | | | | █ | █ | █ |

### 5.2. Risk Yönetimi ve B Planları

| No | Risk Tanımı | Olasılık / Etki | Önleyici Tedbir | B Planı (Acil Durum Eylemi) |
| :--- | :--- | :---: | :--- | :--- |
| **R1** | macOS yeni sürümlerinde özel/yarı-açık API'lerin (`SkyLight`, `MediaRemote`, `DisplayServices`) sembol değiştirmesi | Orta / Yüksek | Tüm dinamik çağrıların `dlopen`/`dlsym` ve `NSClassFromString` güvenli sarmalayıcılar arkasında tutulması | Her alt sistem için yalnızca resmi Apple API'lerini kullanan yedek yolların (`CGWindowListCopyWindowInfo`, `AppleScript`, `AVFoundation`, `IOKit`) otomatik devreye alınması |
| **R2** | macOS TCC gizlilik izinlerinin (Erişilebilirlik, Ekran Kaydı, Takvim, Kamera, Konum) kullanıcı deneyimini aksatması | Yüksek / Orta | İhtiyaç anında izin isteme (*just-in-time permission*) ve `accessibilityPermissionRequired` etkileşimli yönlendirme kartı | İzin verilmeyen modüllerin çekirdeği çökertmeden izole biçimde devre dışı bırakılması ve açıklayıcı yönlendirme sunulması |
| **R3** | 120 Hz ProMotion animasyonlarında Auto Layout döngüsü veya pencere titremesi (*backing store jitter*) | Orta / Yüksek | Sabit Tuval Penceresi (*Fixed-Canvas*) ve `NSHostingView.sizingOptions = []` kullanımı | Sorun çıkaran görünüm bileşeninin Metal destekli `CALayer` veya azaltılmış `minimumInterval` çizim döngüsüne geçirilmesi |
| **R4** | Çentiksiz veya farklı DPI/ölçekli harici ekranlar arasında geçişte konum hatası | Orta / Orta | `ScreenHelper.targetScreen` üzerinden dinamik `NSScreen` ölçek ve `auxiliaryTopLeftArea` takibi | Kullanıcının menü çubuğundan tek tıkla "Yüzen Kapsül" veya "Ekran Üstü" konumuna kilitleyebilmesi |
| **R5** | Pano `Cmd` basılı tutma kısayolunun normal yazı yazma/kopyalama sırasında yanlış tetiklenmesi | Yüksek / Düşük | `CGEventSource` ile tüm tuş/fare basımlarının anlık izlenmesi ve mutlak iptal kilidi | Başka bir tuş/tıklama algılandığında zamanlayıcının anında iptali ve yedek sabit kısayol (`Option+Shift+V`) kullanımı |
| **R6** | Arka plan gözlemcilerinin pil ömrünü ve boşta CPU'yu artırması | Düşük / Yüksek | Periyodik yoklama yerine `DispatchSource` VNODE, `IOKit` RunLoop, `DistributedNotification` ve akıllı uyku kancaları | Adaptif yoklama sıklığı (*thermal/low-power mode throttling*) ve kullanıcı ayarından modül bazlı kapatma desteği |
| **R7** | *Scribble* el yazısı tanımada tek karakterlerin OCR tarafından reddedilmesi | Orta / Orta | Geometrik + `$P` + Protractor ön katmanları ve 4-kopyalı yatay döşeme | Düşük güven puanlı çizimlerde kullanıcıya tek tıkla en olası 3 aday alternatifinin sunulması |
| **R8** | HCI deneylerinde yeterli örneklem veya karşıt dengeli oturum katılımının sağlanamaması | Düşük / Orta | Bölüm içi duyurular ve esnek randevu takvimi ile yedek (+4) katılımcı planlanması | Uzaktan gözetimli standart test paketi + otomatik yerel zaman/hata loglayıcı ile test havuzunun genişletilmesi |

### 5.3. Araştırma Olanakları

- **Donanım Altyapısı:** Fiziksel çentikli Apple Silicon MacBook Pro/Air (ProMotion 120 Hz ekranlı) geliştirme bilgisayarı, harici 4K/FHD çentiksiz test monitörü, Bluetooth ses/çevre birimleri (AirPods Pro vb.) ve USB/SSD harici depolama birimleri `[Üniversite laboratuvarı veya proje ekibi mevcut donanım bilgileriyle detaylandırılacaktır]`.
- **Yazılım ve Analiz Araçları:** macOS 14.0–26.x işletim sistemi, Xcode IDE (Swift 5.9+/6.x, XCTest), `Xcode Instruments` (*Time Profiler*, *Core Animation*, *Allocations*, *Energy Log*), `powermetrics`, Python/R/SPSS istatistiksel analiz araçları. Ek ticari yazılım lisansı maliyeti bulunmamaktadır.

---

## BÖLÜM 6. PROJENİN YAYGIN ETKİSİ

| Etki Boyutu | Somut Katkı ve Yaygınlaşma Planı |
| :--- | :--- |
| **Bilimsel / Akademik Katkı** | Sabit tuval macOS pencereleme tekniği, 3-slot çevresel uydu orkestrasyonu ve 4-katmanlı hibrit el yazısı/OCR mimarisi üzerine yapılacak deneysel HCI ve bilişsel yük (SUS/NASA-TLX) bulgularının ulusal/uluslararası hakemli bir konferans bildirisine (ör. UYMS, SIU veya ACM CHI/ASSETS öğrenci çalışması) veya hakemli makaleye dönüştürülmesi. |
| **Teknolojik ve Yazılımsal Katkı** | Sıfır harici bağımlılığa sahip, yalnızca yerel Apple sistem çerçeveleriyle derlenebilen 42.000+ satırlık modüler Swift referans mimarisi oluşturulması; masaüstü sistem yardımcısı geliştiren araştırmacılar için *SkyLight*, *IOKit*, *CoreAudio* ve *Vision* entegrasyon kalıplarının teknik dokümantasyon hâline getirilmesi. |
| **Ekonomik ve Toplumsal Fayda** | Bilgi çalışanları, yazılım geliştiriciler, öğrenciler ve araştırmacılar için çoklu pencere geçiş kaynaklı zaman kaybının azaltılması; yüksek fiyatlı abonelik modeliyle satılan yabancı menşeli çentik/pano/OCR yazılımlarına karşı yerli, hafif ve gizlilik odaklı (tüm OCR ve el yazısı işlemlerini cihaz içi yürüten) bir yazılım alternatifi sunulması. |
| **Üniversite-Sektör ve Kariyer Etkisi** | Lisans öğrencilerinin sistem düzeyinde C/Objective-C/Swift birlikte çalışabilirliği (*interoperability*), eşzamanlı programlama ve ampirik HCI araştırma metodolojisi konularında yetkinlik kazanarak Ar-Ge ekosistemine nitelikli insan kaynağı olarak katılması. |

---

## BÖLÜM 7. KAYNAKÇA

1. Bailey, B. P., & Iqbal, S. T. (2008). Understanding changes in mental workload during execution of goal-directed tasks and its application for interruption management. *ACM Transactions on Computer-Human Interaction (TOCHI)*, 14(4), Article 21. https://doi.org/10.1145/1314683.1314689
2. Bangor, A., Kortum, P., & Miller, J. (2009). Determining what individual SUS scores mean: Adding an adjective rating scale. *Journal of Usability Studies*, 4(3), 114–123.
3. Brooke, J. (1996). SUS: A "quick and dirty" usability scale. In P. W. Jordan, B. Thomas, I. L. McClelland, & B. Weerdmeester (Eds.), *Usability Evaluation in Industry* (pp. 189–194). Taylor & Francis. https://doi.org/10.1201/9781498710411-35
4. Cutrell, E., Czerwinski, M., & Horvitz, E. (2001). Notification, disruption, and memory: Effects of messaging interruptions on memory and performance. In *Proceedings of INTERACT 2001* (pp. 263–269). IOS Press.
5. Douglas, D. H., & Peucker, T. K. (1973). Algorithms for the reduction of the number of points required to represent a digitized line or its caricature. *Cartographica: The International Journal for Geographic Information and Geovisualization*, 10(2), 112–122. https://doi.org/10.3138/FM57-6770-U75U-7727
6. Hart, S. G., & Staveland, L. E. (1988). Development of NASA-TLX (Task Load Index): Results of empirical and theoretical research. *Advances in Psychology*, 52, 139–183. https://doi.org/10.1016/S0166-4115(08)62386-9
7. Iqbal, S. T., & Bailey, B. P. (2008). Effects of intelligent notification management on users and their tasks. In *Proceedings of the SIGCHI Conference on Human Factors in Computing Systems (CHI '08)* (pp. 93–102). ACM. https://doi.org/10.1145/1357054.1357070
8. Iqbal, S. T., & Horvitz, E. (2007). Disruption and recovery of computing tasks: Field study, analysis, and directions. In *Proceedings of the SIGCHI Conference on Human Factors in Computing Systems (CHI '07)* (pp. 677–686). ACM. https://doi.org/10.1145/1240624.1240686
9. Kurtenbach, G., & Buxton, W. (1993). The limits of expert performance using hierarchic marking menus. In *Proceedings of the INTERACT '93 and CHI '93 Conference on Human Factors in Computing Systems* (pp. 482–487). ACM. https://doi.org/10.1145/169059.169326
10. Li, Y. (2010). Protractor: A fast and accurate gesture recognizer. In *Proceedings of the SIGCHI Conference on Human Factors in Computing Systems (CHI '10)* (pp. 2169–2172). ACM. https://doi.org/10.1145/1753326.1753654
11. MacKenzie, I. S. (1992). Fitts' law as a research and design tool in human-computer interaction. *Human–Computer Interaction*, 7(1), 91–139. https://doi.org/10.1207/s15327051hci0701_3
12. Mankoff, J., Dey, A. K., Hsieh, G., Kientz, J. A., Lederer, S., & Ames, M. G. (2003). Heuristic evaluation of ambient displays. In *Proceedings of the SIGCHI Conference on Human Factors in Computing Systems (CHI '03)* (pp. 169–176). ACM. https://doi.org/10.1145/642611.642642
13. Matthews, T., Dey, A. K., Mankoff, J., Carter, S., & Rattenbury, T. (2004). A toolkit for managing user attention in peripheral displays. In *Proceedings of the 17th Annual ACM Symposium on User Interface Software and Technology (UIST '04)* (pp. 247–256). ACM. https://doi.org/10.1145/1029632.1029676
14. McFarlane, D. C. (2002). Comparison of four primary methods for coordinating the interruption of people in human-computer interaction. *Human–Computer Interaction*, 17(1), 63–139. https://doi.org/10.1207/S15327051HCI1701_2
15. Vatavu, R.-D., Anthony, L., & Wobbrock, J. O. (2012). Gestures as point clouds: A `$P` recognizer for user interface prototypes. In *Proceedings of the 14th ACM International Conference on Multimodal Interaction (ICMI '12)* (pp. 273–280). ACM. https://doi.org/10.1145/2388676.2388732
16. Wobbrock, J. O., Wilson, A. D., & Li, Y. (2007). Gestures without libraries, toolkits or training: A `$1` recognizer for user interface prototypes. In *Proceedings of the 20th Annual ACM Symposium on User Interface Software and Technology (UIST '07)* (pp. 159–168). ACM. https://doi.org/10.1145/1294211.1294238

---

## BÖLÜM 8. EKLER

### Ek-1. Sistem Modül ve Kod Tabanı Envanter Özeti *(v1.9.10 Doğrulanmış Yapı)*

| Katman Dizini | Dosya Sayısı | Kod Satırı (LOC) | Başlıca Sorumluluklar ve Temel Bileşenler |
| :--- | :---: | :---: | :--- |
| `App/` | 2 | 620 | Pure AppKit `@main` girişi, `AppDelegate`, URL scheme (`dynamicnotch://`), 11 kısayol kaydı |
| `Core/` | 12 | 10.423 | `NotchViewModel`, `NotchState`, `NotchContentRouter`, `QuickActionManager`, `NotchWindowController`, `SkyLightSpaceBridge`, `NotchPositionCalculator`, `NotchSizeCalculator`, `NotchShape`, `DynamicIslandShape`, `SpringConfig` |
| `Observers/` | 14 | 6.866 | Medya, Ses, Parlaklık, Klavye Parlaklığı, Pil, Bluetooth, Ağ/VPN, İndirmeler, Ekran Kaydı, Ekran Görüntüsü, Zamanlayıcı, Pano, Odak, Kilit Ekranı |
| `Features/` | 92 | 21.933 | Scribble (4-katman), Uydu Küresi, Spotify OAuth PKCE & LRC Sözler, AirPods 3D/HEVC, Takvim, Harici Disk, Hotspot, Dosya Rafı, Hızlı Not/Anımsatıcı, Kamera Aynası, Onboarding |
| `UI/` | 8 | 1.905 | `NotchContainer`, `SettingsView`, `SettingsWindowController`, `AlbumArtView`, `MarqueeText`, `CircularBatteryView`, `ProgressBarView`, `BadgeIconView` |
| `Utilities/` | 5 | 255 | `ScreenHelper`, `NotchDetector`, Renk/Görsel/Zaman uzantıları |
| **TOPLAM** | **133** | **42.002** | **Sıfır Harici Paket Bağımlılığı • 21 MB `arm64` `.app` Derleme Çıktısı** |

### Ek-2. System Usability Scale (SUS) Değerlendirme Formu (Türkçe Protokol Taslağı)

Katılımcılar her maddeyi **1 (Kesinlikle Katılmıyorum) – 5 (Kesinlikle Katılıyorum)** aralığında puanlar:
1. Bu sistemi sık sık kullanmak isteyeceğimi düşünüyorum.
2. Sistemi gereksiz yere karmaşık buldum.
3. Sistemin kullanımının kolay olduğunu düşündüm.
4. Bu sistemi kullanabilmek için teknik bir kişinin desteğine ihtiyaç duyacağımı düşünüyorum.
5. Sistemdeki çeşitli işlevlerin iyi bir şekilde bütünleştirildiğini gördüm.
6. Sistemde çok fazla tutarsızlık olduğunu düşündüm.
7. Çoğu insanın bu sistemi çok hızlı öğreneceğini hayal edebiliyorum.
8. Sistemin kullanımını çok hantal (kullanışsız) buldum.
9. Sistemi kullanırken kendimi çok güvende/rahat hissettim.
10. Bu sistemi kullanmaya başlamadan önce çok şey öğrenmem gerekti.

**Puanlama Denklemi:** $\text{SUS} = 2.5 \times \left[ \sum_{i \in \{1,3,5,7,9\}} (x_i - 1) + \sum_{j \in \{2,4,6,8,10\}} (5 - x_j) \right]$

### Ek-3. NASA-TLX Bilişsel İş Yükü Alt Boyutları (0–100 Puan)

1. **Zihinsel Talep (*Mental Demand*):** Görevi yerine getirirken ne kadar düşünme, karar verme, arama ve hatırlama gerekti?
2. **Fiziksel Talep (*Physical Demand*):** İmleç hareketi, tıklama, çizim veya klavye girişi ne ölçüde yorucuydu?
3. **Zamansal Talep (*Temporal Demand*):** Görev hızı nedeniyle kendinizi ne kadar baskı altında hissettiniz?
4. **Performans (*Performance*):** Görev hedeflerine ulaşmada kendinizi ne kadar başarılı buldunuz?
5. **Çaba (*Effort*):** Bu performans düzeyine ulaşmak için zihinsel ve fiziksel olarak ne kadar çalışmanız gerekti?
6. **Hayal Kırıklığı (*Frustration*):** Görev boyunca ne ölçüde gergin, rahatsız veya hayal kırıklığına uğramış hissettiniz?
