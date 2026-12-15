# Sürüm öncesi doğrulama

[Yerel kurulum ve kaldırma sonuçları](REVIEW.md) · Aşağıdaki liste ikinci cihazdaki testler içindir.

Yerel otomasyon için `bash scripts/test.sh` ve ardından `bash scripts/build.sh` çalıştırın. Soket testleri loopback üzerinde çalışır. Bu komutlar kurulum yapmaz.

Aşağıdaki kontroller ayrı bir test Mac’inde yapılmalı. Her deneme için tarih, sürüm, bağlantı türü, beklenen ve gözlenen sonucu yazın. IP ve hesap bilgilerini kayda almayın.

- [ ] Temiz sistemde kurulumdan sonra hizmet kapalı kalır. İlk ekranda kişisel IPv4 önceden doldurulmaz.
- [ ] Geçersiz adreslerde Başlat pasif kalır. Doğru adres kaydedilir. Yetki iptal edilince hizmet başlamaz.
- [ ] Standart modda ve hızlı erişimle başlatma ve durdurma ayrı ayrı çalışır.
- [ ] Farklı kullanıcı ve farklı imzalı istemci XPC üzerinden işlem yapamaz. Yeniden başlatmada DNS kapalı kalır.
- [ ] Aynı ağda kablolu ve kablosuz PS5 ile mağaza, video, hesap bağlama ve iki yönlü ses ayrı ayrı denenir.
- [ ] Mac açık, uyku ve tam kapalı durumlarında yeni DNS sorguları ile internet sınanır. Önbellekteki bağlantılar yeterli kanıt sayılmaz.
- [ ] DHCP değişimi, istemci izolasyonu ve dolu port senaryolarında hata ve kurtarma adımları doğrulanır.
- [ ] İkinci modem ve farklı sağlayıcı ile test tekrarlanır.
- [ ] Hızlı erişim kaldırma, tam kaldırma ve tekrar kurulum doğrulanır. Önceki ağ ayarları karşılaştırılır.
- [ ] Konsol açık ve aynı alt ağdayken önbellekteki adresi PS5 ekranıyla karşılaştırın. Kayıt yoksa elle girişle devam edin.
- [ ] Birden çok Sony cihazında hiçbir adres kendiliğinden yetkilendirilmez. Kapalı cihazın eski kaydı görünebilir.
- [ ] PKG dosyasını geliştirme araçları bulunmayan temiz bir Mac’te deneyin. Kurulum sonrası rehberin üç adımını ve yeniden açılmasını kontrol edin.

## İsteğe bağlı canlı PS5 testi

Güvenilen ev ağında PS5 açıkken konsoldan doğruladığınız IPv4 adresini girin. İlk kontrol yalnızca DDP kullanır. İkinci kontrol uygulamadaki otomatik seçimi Terminal kaydıyla karşılaştırır. Terminalde eşleşme yoksa ikinci test sonuçsuzdur. Her kontrol en fazla bir keşif mesajı gönderir. Servis başlamaz.

```bash
read -r PS5_IP
swiftc -O -target arm64-apple-macos13 Sources/{SonyPrefixes,ConsoleAddress,ConsoleDiscovery}.swift tests/LiveDiscovery.swift -o build/LiveDiscovery
build/voicebridge-relay --check | DDP_ONLY=1 build/LiveDiscovery "$PS5_IP"
{ build/voicebridge-relay --check; echo; /usr/sbin/arp -an; } | build/LiveDiscovery "$PS5_IP"
```
