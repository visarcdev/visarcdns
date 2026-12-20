# visarcdns

Windows için Türkçe, terminalden yönetilen, kendi motoru olan erişim engeli aşma aracı. Yöntemleri senin bağlantında sırayla dener ve en çok siteyi açanı Windows hizmeti olarak kurar.

```
╭─ visarcdns 1.0.0 ─────────────────── ● açık ─╮
│                                              │
│   Discord     ● açık        121 ms           │
│   Roblox      ● açık        143 ms           │
│   Wattpad     × kapalı                       │
│                                              │
│   Varsayılan · seçili siteler                │
╰──────────────────────────────────────────────╯

  › Onar / otomatik kur
    Siteleri sına
    Siteleri seç
    Ping ölç
    Ayarlar…
```

(Örnek ekran. Hangi sitelerin açılacağı internet sağlayıcına göre değişir.)

## Kullanım

1. Depoyu ZIP olarak indirip bir klasöre çıkar.
2. `visarcdns.cmd` dosyasına çift tıkla ve yönetici iznini onayla.
3. **Onar / otomatik kur**'u seç. Arama bitene kadar pencereyi kapatma.

Kurulumdan sonra hizmet bilgisayarla birlikte başlar, aracı açık tutman gerekmez. Windows 10 (1803 ve sonrası) veya Windows 11 gerekir.

Menülerin tamamı, sorun çözme ve sık sorulanlar için: **[Kullanım kılavuzu](KULLANIM.md)**

## Özellikler

- 37 sitelik katalogdan istediklerini seçersin, kendi siteni de eklersin.
- "Engellileri bul" kataloğu koruma kapalıyken tarar ve bağlantında açılmayanları gösterir.
- Yalnızca bağlantıların ilk paketine dokunur; oyun, ses ve indirme trafiği motora hiç uğramaz.
- Sekiz yöntemi seçtiğin sitelerle sınayıp en çok site açanı bulur.
- Yalnızca seçili sitelere ya da bütün sitelere uygulanır; seçimini hatırlar.
- Kurulum başarısız olursa önceki hizmeti geri getirir.
- İsteğe bağlı otomatik onarım: kapanan siteyi fark edip çalışan yönteme geçer.
- Koruma açık ve kapalıyken pingi, sapmayı ve paket kaybını karşılaştırır.
- Windows 11'de şifreli DNS (DoH): Cloudflare, Google veya Quad9.
- Çalışan ayarını dosyaya kaydedip başka bir bilgisayara ya da arkadaşına verebilirsin.
- Yeni sürüm çıkınca haber verir.
- DNS ayarı, sorun tanılama ve kaldırma menüde.

## Bilmen gerekenler

- **VPN değildir.** IP adresini gizlemez, trafiğini şifrelemez.
- Her engeli aşamaz. IP adresi düzeyindeki engellerde işe yaramaz.
- Motor DNS engelini aşmaz. Bunun için şifreli DNS'i aç; Windows 10'da bu seçenek yoktur.
- "QUIC kapalı" yöntemi bütün sitelerde HTTP3'ü engeller; tarayıcılar normal HTTPS'e geçer. Diğer yöntemler HTTP3'e dokunmaz.
- Bilgisayarda `GoodbyeDPI` hizmeti kuruluysa durdurulup devre dışı bırakılır, silinmez. Ayarlar > Önceki ayara dön ile geri açılır.
- ARM işlemcili Windows desteklenmez.
- Antivirüsler WinDivert sürücüsünü işaretleyebilir.

## Siteler

Ana ekrandaki **Siteleri seç** listesinde boşluk seçer, `e` site ekler, `b` engellileri bulur, Esc kaydeder. Başlangıçta Discord, Roblox ve Wattpad seçilidir. Seçim hem sınanacak siteleri hem de korumanın hangi alan adlarına uygulanacağını belirler.

Bir sitenin kapalı görünmesi engelli olduğunu kanıtlamaz; site o an çalışmıyor da olabilir. Katalog `src/visarcdns.ps1` içindeki `$Catalog` tablosundadır, yeni site önerilerine açıktır.

## Şifreli DNS

Ayarlar > DNS ayarı'ndan açılır. Windows sorguları HTTPS ile gönderir; internet sağlayıcın DNS sorgularını okuyamaz ve değiştiremez. Yine de bağlandığın IP adreslerini ve çoğu sitenin adını bağlantı sırasında görebilir.

- Yeni DNS cevap vermezse araç önceki ayarı geri yükler.
- Şifresiz DNS'e kendiliğinden geçilmez: sunucuya ulaşılamazsa siteler açılmaz. Otel ve kafe gibi giriş sayfalı ağlarda "Otomatik"e dönmen gerekebilir.
- Windows 11 gerekir. Aracı kaldırmak DNS ayarını değiştirmez.

## Motor nasıl çalışır

Engelleme cihazları çoğu zaman bağlantının ilk paketinde açıkça yazan site adına bakar. Motor ([visarc.cs](src/visarc.cs)) yalnızca o paketi yakalar ve yönteme göre:

- paketi, gerekirse site adının ortasından, parçalara böler ve ters sırayla gönderir. Sunucu parçaları doğru sıraya dizer.
- önüne başka bir site adı taşıyan sahte bir paket koyar. Sahte paket sunucuya varmadan ölür ya da sunucu onu geçersiz sayıp atar. Motor, seçili bir sunucuya ilk bağlantıda uzaklığı birkaç ping ile ölçer (en çok 0,1 sn) ve sunucu yakınsa paketin menzilini kısaltır.

Sahte paketler yalnızca seçtiğin sitelere gider. Çok yakın bir sunucuya ulaşan sahte paket o bağlantıyı bozabilir; "bütün siteler" kapsamında bile diğer siteler bu yüzden yalnızca bölünür.

Şifreli içeriğe bakmaz ve hiçbir şey kaydetmez. Motor durursa trafik olduğu gibi akar.

## Otomatik onarım

Kurulumdan sonra sorulur, Ayarlar > Otomatik onarım'dan açılıp kapatılır. Açıkken Windows Görev Zamanlayıcı 15 dakikada bir kısa bir kontrol çalıştırır:

1. Seçtiğin sitelerin adreslerine bağlanmayı dener. Yalnızca kurulu ayarla daha önce açıldığı görülen siteler izlenir.
2. Biri kapanmışsa 45 saniye sonra yeniden bakar. Anlık kesintide hiçbir şey yapmaz.
3. Hâlâ kapalıysa yöntemleri sırayla dener ve daha çok site açan varsa ona geçer. Bu sırada koruma birkaç dakika kesilir.
4. Sorun tamamen çözülmezse önceki ya da en iyi ayarla devam eder ve 6 saat bekler.

Yöntem değişirse ya da çözüm bulunamazsa onarımı açan Windows kullanıcısına bildirim gösterir; bildirimleri Windows Ayarları'ndan "visarcdns" adıyla kapatabilirsin. Koruma çökerse yeniden başlatır; menüden bilerek durdurduysan dokunmaz. Olaylar aynı ekranda listelenir.

## Ayarı yedekle / paylaş

Ayarlar > Ayarı yedekle / paylaş, kurulu yöntemi, kapsamı ve site seçimini araç klasöründeki `visarcdns-ayar.json` dosyasına yazar. Dosyada kişisel bilgi ya da DNS ayarı yoktur; ama hangi siteleri seçtiğini gösterir. Karşı taraf dosyayı kendi araç klasörüne koyup **Dosyadan yükle**'yi seçer, özeti görüp onaylar.

Dosyadan komut okunmaz: yalnızca aracın bildiği yöntem adları ve geçerli site adları kabul edilir. Aynı yöntem başka bir bağlantıda çalışmayabilir; o zaman **Onar / otomatik kur** uygun olanı arar.

## Güncelleme

Araç açıldığında günde en çok bir kez GitHub'daki son yayın numarasına bakar ve yeni sürüm varsa ana ekranda yazar. Kendiliğinden hiçbir şey indirmez veya kurmaz. Yeni sürümü indirip **Onar / otomatik kur**'u seçmen yeterli; ayarların korunur.

## Güvenlik

Bu depoda çalıştırılabilir dosya yoktur. Motor, kurulum sırasında Windows'la gelen C# derleyicisiyle senin bilgisayarında derlenir. Paketleri yakalayan imzalı sürücü WinDivert 2.2.2 resmi GitHub sayfasından iner; arşivin ve dosyaların SHA-256 özeti betikteki sabit değerlerle karşılaştırılır, eşleşmezse kurulum durur. Dosyalar yalnızca yöneticilerin yazabildiği `C:\Program Files\visarcdns` klasöründe tutulur. Otomatik onarım görevi SYSTEM yetkisiyle çalıştığı için betiği de bu klasörden okur.

## Geliştirme

| | |
|---|---|
| `visarcdns.cmd` | Başlatıcı; yönetici izni isteyip menüyü açar |
| `src/visarcdns.ps1` | Menü, kurulum, otomatik onarım |
| `src/visarc.cs` | Motor |
| `tests/` | Testler |

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

Testler hizmetlere, DNS ayarına ve sürücülere dokunmaz. Motorun ürettiği paketleri WinDivert'in kendi işlevleriyle doğrular ve sunucu gibi birleştirip asıl veriyle karşılaştırır.

Yeni sürüm için `src/visarcdns.ps1` içindeki `$Version` ile `src/visarc.cs` içindeki `AssemblyVersion` değerini birlikte yükselt, sonra `v1.2.3` biçiminde bir GitHub yayını oluştur. Güncelleme denetimi `$Repo` değişkenindeki depoya bakar.

## Teşekkür ve lisans

Motor, basil00'ın [WinDivert](https://github.com/basil00/WinDivert) kütüphanesini ve sürücüsünü kullanır (LGPL-3.0 / GPL-2.0); lisans metni onunla birlikte kurulur. Kullanılan tekniklerin bu alanda yaygınlaşmasında ValdikSS'in [GoodbyeDPI](https://github.com/ValdikSS/GoodbyeDPI) projesinin payı büyüktür; visarcdns onun kodunu içermez. visarcdns bu projelerle bağlantılı değildir.

visarcdns'in kendi kodu [MIT](LICENSE) lisanslıdır.

Aracı kullanmanın yasal sorumluluğu kullanıcıya aittir.

---

**English:** visarcdns is a Turkish-language DPI circumvention tool for Windows with its own small open-source engine. It tests several methods on your connection and installs the best one as a service. The engine is compiled locally from source; the signed WinDivert driver is downloaded from its official release and verified by SHA-256.
