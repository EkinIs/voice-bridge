![Voice Bridge · PS5 Discord Relay · macOS · Apple Silicon · SwiftUI](docs/assets/header.png)

# Voice Bridge

**Türkçe** · [English](docs/EN.md) · [Русский](docs/RU.md) · [简体中文](docs/ZH-Hans.md)

**PS5’te Discord için Apple Silicon Mac’inizi DNS aktarıcısı olarak kullanın.** PS5’in ağ geçidi modeminiz olarak kalır. Mac, DNS sorgularını yanıtlar ve seçili Discord bağlantılarını aktarır. Oyunlar ve sesli sohbetin UDP trafiği doğrudan modemden geçer.

[Kurulum](#kurulum) · [Test planı](docs/TEST.md) · [Güvenlik](SECURITY.md) · [Sürüm notları](CHANGELOG.md)

> [!TIP]
> **Mac kapalıyken PS5 internete bağlı kalabilir.** PS5’in ağ geçidi modemdir. Mac yanıt vermediğinde PS5, ikincil DNS’i otomatik kullanarak oyunlara, PlayStation Store’a ve YouTube’a erişmeye devam edebilir. **Voice Bridge üzerinden Discord bağlantısı için Mac açık ve aktarıcı çalışır durumda olmalıdır.**
>
> Bir ev ağında Google DNS (`8.8.8.8`) ile bir haftalık kullanımda otomatik geçiş gözlendi. Geçiş her ağda aynı şekilde çalışmayabilir. Bağlantı aksarsa PS5’te DNS’i **Otomatik** yapın veya önceki ayarları geri yükleyin.

**[Beta paketini indir · macOS ARM64](https://github.com/EkinIs/voice-bridge/releases/tag/v0.8.0-beta.1)**

> [!IMPORTANT]
> **v0.8.0-beta.1** · macOS 13 ve üzeri · Apple Silicon · Türkçe, İngilizce, Rusça ve Basitleştirilmiş Çince
> [Yerel kurulum ve kaldırma testi](docs/REVIEW.md) 0.7.0 sürümünde yapıldı. 0.7.3 ile bir ev ağında PS5 keşfi ve Discord bağlantısı denendi. 0.7.5 kurulum ekranları örnek verilerle sınandı.

![Örnek verilerle 10 saniyelik kurulum önizlemesi](docs/assets/preview.gif)

## Uygulama

İlk açılışta macOS dil tercihleri kullanılır. Desteklenen bir dil yoksa arayüz İngilizce açılır. Kurulumun ilk adımından veya **Bağlantı ayrıntıları → Dil** bölümünden seçiminizi değiştirebilirsiniz. Seçim hemen uygulanır ve sonraki açılışta korunur.

[Adresleri kontrol etme](docs/assets/review.png) · [PS5 DNS ayarları](docs/assets/dns.png)

| Aktarıcı kapalı | PS5 trafiği etkin |
| --- | --- |
| ![Ana pencere](docs/assets/home.png) | ![Örnek trafik göstergesi](docs/assets/active.png) |

Görseller gerçek SwiftUI pencerelerini örnek ağ verileriyle gösterir. Buzlu camın tonu masaüstüne göre değişir. macOS’ta Saydamlığı Azalt seçildiğinde opak arka plan kullanılır. Dalga, son 30 saniyede PS5 adresinden trafik geldiğini belirtir. Sesli sohbet bağlantısı hakkında bilgi vermez.

**Menü çubuğu** · Pencereyi kapattığınızda Voice Bridge menü çubuğunda kalır. Dalga simgesinden durumu kontrol edebilir, aktarıcıyı başlatıp durdurabilir ve pencereyi yeniden açabilirsiniz. Uygulamadan çıkmak servisi durdurmaz. Servisi kapatmak için önce **Durdur**’u seçin.

**Bağlantı ayrıntıları** · Kurulumdan sonra PS5 IP adresi ve DNS değerleri bu bölümde yer alır. PS5 adresini değiştirmek için önce aktarıcıyı durdurun. macOS’ta Hareketi Azalt açıksa ışık ve dalga hareketleri sadeleşir.

<details>
<summary>Kurulum rehberi ve bağlantı ayrıntıları</summary>

| İlk açılış | Ayarlar |
| --- | --- |
| ![Kurulum rehberi](docs/assets/setup.png) | ![Ayarlar ve sayaçlar](docs/assets/details.png) |

</details>

## Nasıl çalışır?

| İşlem | İzlediği yol |
| --- | --- |
| Genel DNS sorguları | PS5 → Mac → modem |
| Seçili Discord TCP bağlantıları | PS5 → Mac → Discord |
| Sesli sohbetin UDP trafiği | PS5 → modem → Discord |

Sanal makine, Rosetta veya ikinci bir Ethernet bağlantısı gerekmez. Voice Bridge bağımsız bir topluluk projesidir. Sony veya Discord ile bağlantısı yoktur.

## Kurulum

macOS’ta uygulama adı **Voice Bridge** olarak görünür. Kaynak ZIP’ini indirdiyseniz [kaynaktan kurulum](#kaynaktan-kurulum) adımlarını izleyin. Hazır PKG dosyanız varsa aşağıdaki grafik kurulum yolunu kullanabilirsiniz.

- Mac ve PS5 aynı özel IPv4 alt ağında olmalı. Misafir ağı veya istemci izolasyonu bağlantıyı engelleyebilir.
- Mac’te normal Wi-Fi veya Ethernet rotası gerekir. Varsayılan rotayı değiştiren VPN’ler desteklenmez.
- Bu sürüm test amaçlıdır. Developer ID imzası ve Apple noter onayı yoktur. macOS güvenlik korumalarını kapatmayın.
- Yalnızca kaynaktan derlemek için Xcode Command Line Tools, Go 1.26.3 ve Python 3 gerekir. Go, gerekirse araç zincirini indirir. Modül kaynakları pakette bulunur.
- v0.5 ayrı kurulu kalabilir. İki aktarıcı aynı portları kullanır. Voice Bridge’i başlatmadan önce eski aktarıcıyı durdurun.

### Terminal kullanmadan ilk kurulum

1. Önceden kurulum bulunmayan bir Apple Silicon Mac’te **Voice-Bridge-0.8.0-beta.1-arm64.pkg** dosyasına çift tıklayın. macOS paketi engellerse korumaları kapatmayın. İnternetten indirilen paketlerin açılışı ayrıca test edilmelidir.
2. Kurulum planını okuyun. Onay verirseniz uygulama, iki yardımcı program ve sistem servisi kurulur. Aktarıcı kapalı kalır.
3. Uygulamalar → Voice Bridge’i açın. Rehberde PS5’in adresini doğrulayın, aktarıcıyı başlatın ve DNS değerlerini konsola girin. Rehberi Bağlantı ayrıntıları bölümünden tekrar açabilirsiniz.

**Cihaz önerileri** için önce Mac’in ARP önbelleğinde Sony üretici önekleri aranır. Aday yoksa desteklenen özel ev ağlarında tek bir PlayStation keşif mesajı gönderilir (UDP 9302). macOS yerel ağ izni isteyebilir. Yalnızca güvendiğiniz ağda kullanın. Kayıt eski olabilir. PS5 ekranından adresi doğrulayın. Öneri yoksa konsolu açıp Yenile’ye basın veya adresi elle girin. Uygulama cihazı kendiliğinden yetkilendirmez.

### Kaynaktan kurulum

Proje klasöründe Terminal açın. Önce normal kullanıcı olarak testleri ve derlemeyi çalıştırın.

```sh
bash scripts/test.sh
bash scripts/build.sh
bash scripts/install.sh --plan
```

Dağıtım paketi oluşturmak için derlemeden sonra `bash scripts/package.sh` çalıştırın. Çıktı `dist/` klasörüne yazılır.

Elle kurulum için planı ve betiği inceleyin. Sonraki komut yönetici izniyle uygulamayı, iki çalıştırılabilir dosyayı ve bir sistem servisini yükler. Servis kapalı kalır. Modem, Mac DNS, PF, NAT ve PS5 ayarları değiştirilmez.

```sh
sudo bash scripts/install.sh
open "/Applications/Voice Bridge.app"
```

## İlk bağlantı

1. PS5’te **Ayarlar → Ağ → Bağlantı Durumu → Bağlantı Durumunu Görüntüle** ekranını açın. IPv4 adresini kontrol edip uygulamadaki listeden seçin veya elle girin.
2. **Başlat** düğmesine basın. İlk adresi kaydetmek için macOS yönetici onayı gerekir. **Aktarıcı açık** yazısını bekleyin.
3. PS5’te **Ayarlar → Ağ → Ayarlar → İnternet Bağlantısını Kur** yolundan etkin bağlantının seçeneklerini açın. **Gelişmiş Ayarlar** altında önceki DNS değerlerini not edin.
4. Yalnızca DNS’i **Manuel** yapın. Birincil alana uygulamada gösterilen Mac’in yerel IPv4 adresini, ikincil alana seçtiğiniz Google veya Cloudflare adresini girin. IP ve MTU otomatik, proxy kapalı kalsın.
5. PS5 internet testini çalıştırın. Önce mağazayı açın, ardından bağlı bir Discord hesabıyla ses kanalına katılıp iki yönlü sesi kontrol edin. Trafik göstergesi yalnızca son 30 saniyede kayıtlı IP’den istek geldiğini belirtir.

**Hızlı erişim** isteğe bağlıdır. Kurulumun son adımında veya Bağlantı ayrıntıları bölümünde İzin ver ile kalıcı denetleyici kurulur. Bu kullanıcı ve imzalı sürüm kayıtlı adresle başlatıp durdurabilir. IP veya sürüm değişince yeniden onay gerekebilir. Bilgisayar açıldığında DNS servisi otomatik başlamaz.

## Sorun giderme

| Belirti | İlk kontrol |
| --- | --- |
| Başlat pasif | PS5 IPv4 adresini ve Mac’in ağ bilgisini yenileyin. |
| PS5 trafiği yok | IP adreslerinin değişmediğini ve birincil DNS’in Mac olduğunu kontrol edin. |
| İnternet var ama Discord açılmıyor | İkincil DNS devrede olabilir. PS5’in Mac’e sorgu gönderip göndermediğini kontrol edin. |
| Mac kapalıyken bağlantı aksıyor | PS5 DNS’ini Otomatik yapın veya önceki değerleri geri girin. |

## Kaldırma

Önce PS5 DNS’ini geri alın, aktarıcıyı durdurun ve uygulamadan çıkın. Planı inceleyip tam kaldırma için aşağıdaki komutları çalıştırın.

```sh
bash scripts/uninstall.sh --plan
sudo bash scripts/uninstall.sh
```

Yalnızca hızlı erişim iznini kaldırmak için tam kaldırma yerine `sudo bash scripts/uninstall.sh --control-only` çalıştırın. macOS kullanıcı tercihleri kalabilir.

## Kapsam

Normal DNS sorguları modeme gider. Seçili Discord alan adları için Cloudflare veya Google üzerinden HTTPS ile DNS çözümlemesi yapılır. Mac, uygun IPv4 yanıtlarında kendi adresini döndürür. TCP bağlantısının TLS içeriği çözülmez. Ses ve medya UDP trafiği modemden doğrudan gider. ECH, SNI içermeyen istemciler ve QUIC aktarımı desteklenmez.

[GPL-3.0](LICENSE) · [Üçüncü taraf kaynakları](docs/NOTICES.md)
