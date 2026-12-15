# Voice Bridge 0.7.0 · 14 Aralık 2026

Bu kayıt yerel geliştirme paketi için yapılan kaynak incelemesini, otomatik testleri ve sistem kurulum denemesini kapsar. Bağımsız denetim veya hukuki uygunluk raporu değildir.

## Kurulum ve kaldırma

Apple Silicon geliştirme Mac’inde Voice Bridge uygulamasının, yardımcı klasörünün, servisinin ve makbuzunun önceden bulunmadığı doğrulandı. Aynı bilgisayarda ayrı kimlikli iki eski uygulama kurulu kaldı.

| Kontrol | Sonuç |
| --- | --- |
| ARM64 PKG arşivi | Açıldı. İçindeki dosya özetleri ve geçici kod imzaları doğrulandı. |
| Sistem kurulumu | Yerel PKG, macOS Installer ile kuruldu. Uygulama çalıştırılabilir dosyası derleme çıktısıyla eşleşti. |
| Başlangıç | launchd kaydı mevcuttu. Etkin işlem sayısı sıfırdı. Aktarıcı başlatılmadı. |
| Kaldırma | Proje betiğiyle uygulama, yardımcı klasörü, servis ve makbuz kaldırıldı. |
| Önceki uygulamalar | Dokuz dosyanın SHA-256 değerleri test öncesi ve sonrası aynıydı. |

Sınırlar: sıfırlanmış ikinci Mac, internetten indirilen PKG’nin Gatekeeper davranışı, yeniden başlatma, hızlı erişim kurulu durumdaki kaldırma ve PS5 bağlantısı bu denemeye dahil edilmedi. Developer ID ve noter onayı yoktur.

## Güvenlik

- Eski uygulamanın yollarıyla çakışma giderildi. Uygulama kimliği `tr.voicebridge.relay.ui`, servis `tr.voicebridge.relay`, isteğe bağlı denetleyici `tr.voicebridge.relay.control` oldu. Sistem servisleri farklı kimlikte olsa da aynı ağ portlarını kullanırlar. Aynı anda tek aktarıcı çalıştırın.
- Kurulum sabit araç arama yolu kullanır. Kaldırma betiği uygulama kimliğini, makbuzu, dosya sahipliğini ve beklenen bileşenleri kontrol eder. Ek dosya veya sembolik bağlantı gördüğünde durur. Uygulama içeriği dosya bazında kaldırılır.
- XPC dinleyicisi kullanıcı kimliği ve çalıştırılabilir dosyanın imza özetiyle sınırlandırılır. Arabirim kayıtlı adresi okur ve tek servisi başlatıp durdurur. [Apple XPC imza gereksinimleri](https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement(_:)) incelendi. Farklı kullanıcıyla canlı ret testi yapılmadı.
- DNS ve TCP için kaynak IP filtresi, izinli alan adları, özel hedeflerin reddi, kaynak sınırları ve ayrıcalık düşürme yolları incelendi. IP ve üretici eşleşmesi cihaz kimliğini kanıtlamaz. DHCP değişiminde adresi yeniden doğrulayın.
- Paket özeti bütünlüğü karşılaştırır. Yayıncının kimliğini doğrulamaz. Yönetici izni gerektiren kurulum ve güncelleme araçlarında yalnızca güvendiğiniz kaynakları kullanın. Bu inceleme tüm bağımlılıklar için güncel güvenlik açığı taraması içermez.

## Kaynak ve testler

[Kaynak envanteri](NOTICES.md) ve [dosya kayıtları](../licenses/tpws-origin.json) eklendi. C kaynaklarının 50 tanesi ve MIT metni aynı upstream commit ile eşleşti. Go 1.26.3 araç zinciriyle modüller doğrulandı ve yeniden üretilen vendor ağacı aynı çıktı. Yükleyici bildirimlerine C başlıkları ve Go çalışma zamanı lisansı eklendi. İkili dosyayı dağıtırken aynı sürümün kaynaklarını da erişilebilir tutun. [GPL metni, bölüm 6](../LICENSE).

Yerel testler: Swift 12 durum ve 14 adres kontrolü, cihaz önerisi örnekleri, 11 Python testi, Go yarış algılama testleri ve go vet geçti. README görüntüleri gerçek SwiftUI görünümlerinin çevrimdışı örnek verilerle oluşturulan pencere yakalamalarıdır. Yeniden üretmek için macOS grafik oturumunda `bash scripts/snapshots.sh` çalıştırın.
