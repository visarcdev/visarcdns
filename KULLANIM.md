# visarcdns kullanım kılavuzu

Bu kılavuz 1.0.0 sürümüne göre yazıldı. Yalnızca kurmak istiyorsan [İlk kurulum](#ilk-kurulum) bölümü yeterli. Bir şey ters gittiyse [Sorun çözme](#sorun-çözme) bölümüne geç.

- [Başlamadan önce](#başlamadan-önce)
- [İlk kurulum](#ilk-kurulum)
- [Ana ekran](#ana-ekran)
- [Siteleri seçme](#siteleri-seçme)
- [Siteleri sınama ve ping ölçme](#siteleri-sınama-ve-ping-ölçme)
- [Ayarlar](#ayarlar)
- [Güncelleme](#güncelleme)
- [Kaldırma](#kaldırma)
- [Sorun çözme](#sorun-çözme)
- [Sık sorulanlar](#sık-sorulanlar)

## Başlamadan önce

Gerekenler:

- Windows 11 ya da Windows 10 (1803 ve sonrası). ARM işlemcili bilgisayarlarda çalışmaz.
- Yönetici izni verebildiğin bir Windows hesabı.
- Kurulum sırasında internet bağlantısı.

Kurmadan önce şunları yap:

- **VPN'i kapat.** Açıkken bütün siteler zaten açılır ve araç yöntemleri karşılaştıramaz.
- **Zapret gibi benzer programları kapat.** Aynı anda çalışırlarsa birbirlerini bozabilirler. `GoodbyeDPI` adlı hizmet kuruluysa araç onu kendisi durdurup devre dışı bırakır, silmez.
- **Kaspersky kullanıyorsan** aracın ihtiyaç duyduğu WinDivert sürücüsü büyük olasılıkla engellenir.

visarcdns VPN değildir: IP adresini gizlemez, trafiğini şifrelemez. Yalnızca site adına bakarak yapılan engelleri aşar.

## İlk kurulum

1. [Son sürüm sayfasını](https://github.com/visarcdev/visarcdns/releases/latest) aç, en alttaki **Source code (zip)** dosyasını indir.
2. ZIP dosyasına sağ tıklayıp **Tümünü ayıkla** ile bir klasöre çıkar. ZIP'in içinden çalıştırma; araç yanındaki `src` klasörüne ihtiyaç duyar.
3. `visarcdns.cmd` dosyasına çift tıkla. Windows dosyanın internetten geldiğini söyleyip uyarabilir. Dosyayı yukarıdaki sayfadan indirdiysen devam edebilirsin.
4. Yönetici iznini onayla. Siyah pencerede ana ekran açılır.
5. İstersen önce **Siteleri seç** ile listeni düzenle. Dokunmazsan Discord, Roblox ve Wattpad seçilidir.
6. **Onar / otomatik kur** satırındayken Enter'a bas.
7. Araç ilk seferde kapsamı sorar. **Yalnızca seçili siteler (önerilen)** çoğu kişi için doğru seçimdir.
8. Bekle ve **pencereyi kapatma**. Araç sürücüyü indirir, motoru derler, sonra en fazla sekiz yöntemi sırayla dener. Bütün seçili siteleri açan bir yöntem bulursa aramayı orada bitirir.
9. Bazı siteler hiçbir yöntemle açılmadıysa araç hangileri olduğunu yazıp yine de kurulsun mu diye sorar. `e` evet demektir, başka bir tuş vazgeçer.
10. **Otomatik onarım açılsın mı?** sorusuna `e` demen iyi olur. Bir site sonradan kapanırsa araç yöntemi kendisi değiştirir.

Ekranda "Kuruldu" yazısını gördüğünde iş bitmiştir. Pencereyi kapatabilirsin; koruma arka planda çalışır ve bilgisayar açılınca kendiliğinden başlar.

Discord ya da Roblox kurulumdan önce açıktıysa tamamen kapatıp yeniden aç. Discord'u saatin yanındaki simgesinden de kapatman gerekir.

## Ana ekran

```
╭─ visarcdns 1.0.0 ─────────────────── ● açık ─╮
│                                              │
│   Discord             ● açık        121 ms   │
│   Roblox              ● açık        143 ms   │
│   Wattpad             × kapalı               │
│                                              │
│   Varsayılan · seçili siteler                │
│   şifreli DNS: Cloudflare                    │
│   otomatik onarım açık                       │
╰──────────────────────────────────────────────╯
```

Sağ üstteki yazı korumanın durumudur:

| Yazı | Anlamı |
|---|---|
| ● açık | Koruma çalışıyor. |
| ○ durdu | Kurulu ama şu an çalışmıyor. |
| ○ kurulu değil | Henüz kurulum yapılmamış. |

Sitenin yanındaki süre, sitenin cevap verme süresidir; oyundaki ping değildir. Altta kurulu yöntem, kapsam ve açık olan ek özellikler yazar. Sekizden fazla site seçtiysen önce kapalı olanlar gösterilir.

Menüde gezinme:

| Tuş | Ne yapar |
|---|---|
| ↑ ↓ | Satırlar arasında gezer |
| Enter | Seçer |
| Esc | Geri döner, ana ekranda aracı kapatır |
| Rakamlar | Ayarlar'da o satırı doğrudan açar |
| `e` | Sorulara evet der, başka her tuş hayır sayılır |

Aracı kapatmak korumayı kapatmaz.

## Siteleri seçme

**Siteleri seç** ekranı iki şeyi belirler: aracın hangi siteleri sınayacağını ve korumanın özellikle hangi sitelere uygulanacağını.

| Tuş | Ne yapar |
|---|---|
| Boşluk ya da Enter | Siteyi seçer, seçiliyse bırakır |
| `e` | Listede olmayan bir site ekler |
| `b` | Engellileri bulur |
| Delete | Kendi eklediğin siteyi siler |
| Page Up / Page Down | Listede hızlı gezer |
| Esc | Kaydedip çıkar |

**Site eklemek** için `e`'ye bas, adresi yaz ya da bağlantıyı yapıştır. `site.com` yazman yeterli, alt adresleri de kapsar. Bazı siteler resim ve videolarını başka bir adresten yükler; sayfa açılıyor ama içerik gelmiyorsa o adresi de eklemen gerekebilir.

**Engellileri bul**, hazır listedeki 37 siteyi koruma kapalıyken dener ve açılmayanları gösterir. Yaklaşık yarım dakika sürer, bu sırada koruma durur. Listede çıkan bir site engelli olmayabilir, o an çalışmıyor da olabilir.

Yeni siteler ekledikten sonra ana ekranda kapalı görünen varsa **Onar / otomatik kur**'u yeniden çalıştır. Başka bir yöntem hepsini birden açabilir.

Gereksiz site seçme. Açılması mümkün olmayan bir site listede kalırsa araç her aramada bütün yöntemleri dener ve iş uzar.

## Siteleri sınama ve ping ölçme

**Siteleri sına**, seçili sitelere şu anki ayarla bağlanmayı dener ve sonucu gösterir. Hiçbir ayarı değiştirmez. Birden fazla adresi olan bir site ancak hepsi cevap verirse açık sayılır.

**Ping ölç**, koruma açık ve kapalıyken bağlantını karşılaştırır. Yaklaşık 20 saniye sürer ve koruma kısa süre durur, o yüzden oyun sırasında yapma.

| Sütun | Anlamı |
|---|---|
| Ping | Cevabın ortalama gelme süresi. Düşük olması iyidir. |
| Sapma | Pingin ne kadar oynadığı. Yüksekse oyunda takılma hissedilir. |
| Kayıp | Cevapsız kalan paketlerin oranı. 0 olmalı. |

İki durum arasındaki birkaç milisaniyelik fark normaldir. Kayıp koruma kapalıyken de varsa sorun bağlantındadır.

## Ayarlar

### 1. Yöntemi kendim seçeyim

Otomatik arama yerine yöntemi elle kurarsın.

| Yöntem | Ne yapar |
|---|---|
| Varsayılan | İlk paketi böler, önüne 5 adım giden sahte bir paket koyar |
| Kısa menzil | Sahte paket 3 adım gider |
| Uzun menzil | Sahte paket 8 adım gider |
| Sahtesiz | Yalnızca böler, en hafif yöntemdir |
| Eski sıra | Sahte paketin sıra numarası eskidir |
| Bozuk toplam | Sahte paketin sağlaması bozuktur |
| Hepsi birden | Bütün teknikleri birlikte kullanır |
| QUIC kapalı | Bütün teknikler; ayrıca HTTP3'ü her sitede engeller |

Hangisinin çalışacağı internet sağlayıcına bağlıdır. "Daha güçlü" bir yöntem yoktur; emin değilsen otomatik aramayı kullan.

### 2. Otomatik onarım

Açıkken siteler 15 dakikada bir arka planda kontrol edilir. Daha önce açıldığı görülen bir site kapanırsa araç 45 saniye sonra yeniden bakar, hâlâ kapalıysa diğer yöntemleri dener. Arama sırasında koruma birkaç dakika kesilebilir.

Yöntem değişirse ya da çözüm bulunamazsa Windows bildirimi gelir. Çözüm bulunamadıysa araç 6 saat bekleyip yeniden dener. Bu ekranda son olayları görür, özelliği açıp kapatırsın.

Araç penceresi açıkken arka plan kontrolü çalışmaz; pencereyi sürekli açık bırakma.

### 3. Kapsam

- **Yalnızca seçili siteler:** Koruma sadece listendeki sitelere uygulanır.
- **Bütün siteler:** Listedekilere yöntemin tamamı, diğer bütün sitelere hafif bir hâli uygulanır. Çok sayıda engelli siteye giriyorsan işe yarar. Seçmediğin bir site bozulursa diğer kapsama dön.

### 4. DNS ayarı

Bazı engeller DNS üzerinden yapılır ve motor bunları aşamaz. Yöntem bulunduğu hâlde bir site açılmıyorsa burayı dene.

- **Cloudflare, Google, Quad9 (şifreli):** Yalnızca Windows 11'de vardır. Üçünden biri yeterlidir, emin değilsen Cloudflare ile başla.
- **Yandex (şifresiz):** Şifreli olanlara ulaşılamıyorsa denenebilir. Windows 10'da şifresiz Cloudflare de listede çıkar.
- **Otomatik (modemden al), şifresiz:** Windows'u modemin verdiği DNS'e döndürür.

Seçtiğin DNS cevap vermezse araç eski ayarı geri yükler. Otel, kafe, yurt gibi giriş sayfası açan ağlarda şifreli DNS yüzünden sayfa gelmeyebilir; orada **Otomatik**'i seç.

Bu ayar, seçtiğin anda bağlı olan ağ bağdaştırıcılarına uygulanır. Kablodan Wi-Fi'ye geçersen yeniden seçmen gerekebilir.

### 5. Önceki ayara dön

Son değişiklikten önceki yöntemi geri getirir. Önceden `GoodbyeDPI` kullanıyorsan ona da buradan dönersin.

### 6. Sorun tanılama

Motor dosyalarını, hizmeti, DNS'i ve sorun çıkarabilecek programları kontrol eder. Kırmızı satırlar sorunu gösterir. Sonunda `e` dersen rapor, aracın klasörüne `tanilama.txt` adıyla kaydedilir.

### 7. Hizmeti durdur / başlat

Korumayı geçici olarak kapatır. Bilgisayarı yeniden başlatınca koruma yine açılır. Kalıcı olarak istemiyorsan kaldırman gerekir.

### 8. Ayarı yedekle / paylaş

**Dosyaya kaydet**, yöntemini, kapsamını ve site listeni aracın klasörüne `visarcdns-ayar.json` adıyla yazar. DNS ayarını içermez. Dosya hangi siteleri seçtiğini gösterir, paylaşırken bunu unutma.

Dosyayı alan kişi:

1. visarcdns'i indirip bir klasöre çıkarır.
2. Dosyayı `visarcdns.cmd`'nin yanına koyar.
3. **Dosyadan yükle**'yi seçer, özeti okuyup `e` ile onaylar.

Senin yöntemin onun internetinde çalışmayabilir. O zaman **Onar / otomatik kur**'u seçmesi yeterli.

### 9. Sürüm ve güncelleme

Yeni sürüm olup olmadığına hemen bakar.

### 0. Kaldır

[Kaldırma](#kaldırma) bölümüne bak.

## Güncelleme

Araç açıldığında günde en çok bir kez yeni sürüm arar ve varsa ana ekranda yazar. Kendiliğinden bir şey indirmez.

1. [Son sürüm sayfasından](https://github.com/visarcdev/visarcdns/releases/latest) yeni ZIP'i indir.
2. Yeni bir klasöre çıkar ve içindeki `visarcdns.cmd`'yi aç.
3. **Onar / otomatik kur**'u seç.

Site listen ve kapsamın korunur. Eski klasörü silebilirsin; `visarcdns-ayar.json` yedeğin içindeyse önce onu al.

## Kaldırma

1. Şifreli DNS açtıysan ve eski hâline dönmek istiyorsan önce Ayarlar > DNS ayarı'ndan **Otomatik**'i seç. Aracı kaldırmak DNS ayarını değiştirmez.
2. **Ayarlar > Kaldır**'ı seç, `e` ile onayla.
3. İndirdiğin klasörü sil.

Klasörü silmek tek başına korumayı kaldırmaz, çünkü kurulu dosyalar `C:\Program Files\visarcdns` içindedir. Klasörü önce sildiysen aracı yeniden indirip Kaldır'ı seç.

"Bazı dosyalar hâlâ kullanımda" yazarsa bilgisayarı yeniden başlatıp ekranda yazan klasörü sil.

## Sorun çözme

Önce şu sırayı dene, çoğu sorun burada çözülür:

1. Açılmayan uygulamayı ya da tarayıcıyı tamamen kapatıp yeniden aç.
2. VPN'i ve benzer programları kapat.
3. **Onar / otomatik kur**'u çalıştır.
4. Windows 11'de **DNS ayarı**'ndan şifreli DNS seç, sonra siteleri yeniden sına.
5. **Sorun tanılama**'daki kırmızı satırlara bak.

### Araç açılmıyor

| Ne görüyorsun | Ne yapmalı |
|---|---|
| "Yonetici izni verilmedi, arac acilamadi." | `visarcdns.cmd`'yi yeniden aç ve izin sorusuna Evet de. |
| `visarcdns.ps1` bulunamadı gibi bir hata | ZIP'in içinden açmışsın ya da `src` klasörü eksik. Hepsini bir klasöre çıkar. |
| "Aracın başka bir penceresi açık ya da otomatik onarım çalışıyor. Bekleniyor..." | Diğer pencereyi kapat. Onarım çalışıyorsa birkaç dakika bekle, kendiliğinden açılır. |

### Kurulum tamamlanmıyor

| Ne görüyorsun | Ne yapmalı |
|---|---|
| "Tüm siteler koruma olmadan da açılıyor" | VPN'i kapatıp yeniden dene. VPN yoksa seçtiğin siteler bağlantında zaten engelli değil. Yine de kurmak istersen yöntemi elle seç. |
| "Hiçbir yöntem ek bir site açamadı" | DNS ayarını değiştirip yeniden dene. Yine olmazsa engel bu aracın aşamadığı türden olabilir. |
| "Motor hiç çalışmadı" ya da "WinDivert sürücüsünü engelledi" | Antivirüsün geçmişine bak, WinDivert dosyalarını engellemiş olabilir. |
| "WinDivert indirilemedi" | İnternet bağlantını kontrol et, sonra yeniden dene. |
| "İndirilen dosya beklenen özetle eşleşmiyor" | İnen dosya bozuk ya da değiştirilmiş, araç onu sildi. Başka bir ağda dene; sürerse bildir. |
| "Başka bir programın farklı WinDivert sürümü yüklü" | Benzer programları kapatıp bilgisayarı yeniden başlat. |
| "Temel Filtreleme Altyapısı (BFE) hizmeti kapalı" | Bu Windows hizmeti açık olmalı. Bir "hızlandırma" programı kapatmış olabilir. |

Antivirüs uyarısı WinDivert'in ağ paketlerine dokunabilen bir sürücü olmasından kaynaklanır. Araç, inen dosyanın resmi sürümle aynı olduğunu denetler. Dosyalara istisna tanıyıp tanımamak senin kararındır; antivirüsü tamamen kapatma.

### Kurulu ama bir şey çalışmıyor

| Sorun | Ne yapmalı |
|---|---|
| Site araçta açık, tarayıcıda kapalı | Tarayıcıyı tamamen kapatıp aç, VPN ve proxy eklentilerini kapat. Sürerse **QUIC kapalı** yöntemini elle dene. |
| Dün açılan site bugün kapalı | Onar / otomatik kur'u çalıştır ve otomatik onarımı aç. |
| Hiçbir site açılmıyor | Önce **Hizmeti durdur / başlat** ile korumayı durdur. Siteler hâlâ açılmıyorsa DNS'i **Otomatik** yap. Yine açılmıyorsa sorun internet bağlantındadır. |
| Seçmediğin bir site bozuldu | Kapsamı **Yalnızca seçili siteler** yap. Kurulu yöntem QUIC kapalı ise başka bir yöntem dene. |
| Aramayı yarıda kapattın, koruma durdu | Hizmeti durdur / başlat ile başlat ya da aramayı yeniden çalıştır. |
| Oyunda ping yükseldi | Ping ölç ile koruma açık ve kapalı sonuçları karşılaştır. Aynıysa sebep araç değildir. |

### Yardım isteme

Çözemediysen [Issues](https://github.com/visarcdev/visarcdns/issues) sayfasında yeni bir kayıt aç ve şunları yaz:

- internet sağlayıcın,
- Windows sürümün,
- açılmayan siteler,
- ekranda yazan hata.

`tanilama.txt` dosyasını da ekleyebilirsin. Issues herkese açıktır, eklemeden önce dosyanın içini gözden geçir.

## Sık sorulanlar

**Aracı açık tutmam gerekiyor mu?**
Hayır. Kurduktan sonra yalnızca ayar değiştirmek için açarsın.

**İnternetimi ya da oyunumu yavaşlatır mı?**
Motor yalnızca bağlantının başındaki pakete dokunur; oyun, ses ve indirme trafiği ona uğramaz. Kendi bağlantında görmek için Ping ölç'ü kullan.

**İndirdiğim klasörü taşıyabilir miyim?**
Evet. Koruma o klasörden çalışmaz. Aracı yeniden açmak için `visarcdns.cmd` ile `src` yan yana kalmalı.

**VPN ile birlikte kullanabilir miyim?**
Genelde gerekmez, VPN açıkken engeller zaten aşılır. Kurulum ve sınama sırasında VPN kapalı olmalı.

**Telefonumda da işe yarar mı?**
Hayır, yalnızca kurulu olduğu Windows bilgisayarda çalışır.

**Gizliliğimi korur mu?**
IP adresini gizlemez. Şifreli DNS, internet sağlayıcının DNS sorgularını okumasını engeller, ama sağlayıcın bağlandığın adresleri yine görebilir.

**Araç bilgi topluyor mu?**
Hayır. Yalnızca şunlara bağlanır: sınanan siteler, internetin ve DNS'in çalıştığını anlamak için birkaç bilinen adres, sürücü ve yeni sürüm denetimi için GitHub. Kodun tamamı bu depodadır.

**Yasal mı?**
Aracı kullanmanın yasal sorumluluğu kullanıcıya aittir.
