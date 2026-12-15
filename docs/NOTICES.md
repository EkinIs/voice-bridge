# Voice Bridge · Kaynak ve lisans kaydı

Proje [GNU GPL sürüm 3](../LICENSE) metniyle dağıtılır. Önceki Go geliştirme tabanı [go-pcap2socks](https://github.com/DaniilSokolyuk/go-pcap2socks) idi. [Kaynak lisansı](../source/LICENSE) korunur. Eski sanal ağ geçidi dağıtıma dahil değildir.

## C kaynakları

[bol-van/zapret kaynak ağacı](https://github.com/bol-van/zapret/tree/5fa754d03113d290e6ce30dc9d0d08aa9d481612/tpws) ile yerel tpws-source altındaki 50 dosyanın tamamı karşılaştırıldı. Tüm dosyalar ve [MIT metni](../licenses/Zapret-MIT.txt) aynı Git nesne kimliğine sahip. Bu, içerik eşleşmesidir. İlk indirilen sürümün geçmişi ayrıca bilinmiyor. [Dosya bazında kimlikler](../licenses/tpws-origin.json) kaynak paketindedir.

- [epoll-shim](https://github.com/jiixyj/epoll-shim) için [MIT bildirimi](../licenses/epoll-shim.txt) korunur.
- kavl.h, uthash.h, macos/sys/tree.h ve Android uyumluluk kaynaklarının bildirimleri [C bildirimlerinde](../licenses/C-notices.txt) bulunur. Android kaynakları macOS ikili dosyasında derlenmez.

## Go

[Altı bağımlılığın sürümleri](../source/vendor/modules.txt) ve [lisans konumları](../licenses/dependencies-index.json) depodadır. Kilitli Go modüllerinden tekrar üretilen vendor dizini yerel kopyayla aynıdır. [Go çalışma zamanı bildirimi](../licenses/Go-runtime.txt) ve bağımlılık lisansları yükleyicinin bilgi ekranına dahil edilir.

## Diğer kaynaklar

Cihaz önerileri [IEEE MA-L kayıtlarından](https://standards-oui.ieee.org/oui/oui.csv) seçilen Sony üretici öneklerini kullanır. Üretim betiği scripts/sony-prefixes.py dosyasındadır. PS5 ve Discord isimleri uyumluluğu açıklamak için kullanılır. Proje bağımsızdır.

Dağıtım sırasında ikili paketle aynı sürümün tam kaynak kodu, derleme betikleri ve lisans metinleri birlikte erişilebilir tutulmalıdır. Bu dosya teknik envanterdir. Hukuki uygunluk görüşü içermez.
