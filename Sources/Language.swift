import Foundation

enum AppLanguage: String, CaseIterable {
    case tr, en, ru, zh = "zh-Hans"
    var name: String {
        switch self {
        case .tr: return "Türkçe"
        case .en: return "English"
        case .ru: return "Русский"
        case .zh: return "简体中文"
        }
    }

    static func initial(_ defaults: UserDefaults = .standard, preferred: [String] = Locale.preferredLanguages) -> Self {
        if let key = defaults.string(forKey:"interfaceLanguage"), let saved = Self(rawValue:key) { return saved }
        for code in preferred {
            switch code.split(separator:"-").first {
            case "tr": return .tr
            case "ru": return .ru
            case "zh": return .zh
            case "en": return .en
            default: continue
            }
        }
        return .en
    }

    func text(_ key: String) -> String {
        guard self != .tr, let entry = Self.catalog[key] else { return key }
        switch self {
        case .tr: return key
        case .en: return entry.en
        case .ru: return entry.ru
        case .zh: return entry.zh
        }
    }

    func duration(_ seconds: Int64) -> String {
        if seconds < 60 { return text("Az önce") }
        let unit: Int64 = seconds < 3600 ? 60 : seconds < 86400 ? 3600 : 86400
        let template = unit == 60 ? "%d dk önce" : unit == 3600 ? "%d sa önce" : "%d gün önce"
        return text(template).replacingOccurrences(of:"%d",with:String(seconds/unit))
    }

    static let catalog: [String:(en:String,ru:String,zh:String)] = [
        "Sony cihazı": ("Sony device", "Устройство Sony", "索尼设备"),
        "Seçili": ("Selected", "Выбрано", "已选择"),
        "Seç": ("Select", "Выбрать", "选择"),
        "PS5’te DNS’i ayarla": ("Set DNS on PS5", "Настрой DNS на PS5", "在 PS5 上设置 DNS"),
        "Bağlantıyı hazırla": ("Review settings", "Проверь настройки", "确认连接设置"),
        "PS5’ini seç": ("Choose your PS5", "Выбери PS5", "选择你的 PS5"),
        "Yerel ağdaki cihazlar": ("Local devices", "Устройства в сети", "局域网设备"),
        "Yenile": ("Refresh", "Обновить", "刷新"),
        "Aynı ağdaki PS5’ler aranıyor…": ("Looking for PS5 consoles on your network…", "Поиск PS5 в локальной сети…", "正在局域网中查找 PS5…"),
        "Cihaz listesi alınamadı. Mac’in ağ bağlantısını kontrol edip yeniden dene.": ("Couldn’t load devices. Check your Mac’s network connection and try again.", "Не удалось получить список устройств. Проверь подключение Mac к сети и повтори попытку.", "无法获取设备列表。请检查 Mac 的网络连接后重试。"),
        "PS5 bulunamadı. Konsolun açık ve Mac ile aynı ağa bağlı olduğundan emin ol, ardından Yenile’yi seç.": ("No PS5 found. Make sure your console is on and connected to the same network as your Mac, then select Refresh.", "PS5 не найдена. Убедись, что консоль включена и подключена к той же сети, что и Mac, затем нажми «Обновить».", "未找到 PS5。请确认主机已开机，并与 Mac 连接到同一局域网，然后点按“刷新”。"),
        "Bu Sony cihazları Mac’in ağ kayıtlarında görünüyor. Kayıtlar eski olabilir.": ("These Sony devices come from your Mac’s network cache. Entries may be outdated.", "Данные об этих устройствах Sony взяты из сетевого кеша Mac и могут быть устаревшими.", "这些索尼设备来自 Mac 的网络缓存，记录可能已过期。"),
        "Adresi PS5’te Ayarlar → Ağ → Bağlantı Durumu → Bağlantı Durumunu Görüntüle ekranındaki IPv4 adresiyle karşılaştır.": ("Check the IPv4 address on your PS5 under Settings → Network → Connection Status → View Connection Status.", "Сверь адрес IPv4 на PS5 в разделе «Настройки → Сеть → Состояние подключения → Просмотреть состояние подключения».", "请在 PS5 的“设定 → 网络 → 连接状态 → 查看连接状态”中核对 IPv4 地址。"),
        "PS5 IPv4 adresi": ("PS5 IPv4 address", "Адрес IPv4 PS5", "PS5 的 IPv4 地址"),
        "Örn. 192.168.1.20": ("e.g. 192.168.1.20", "Например, 192.168.1.20", "例如 192.168.1.20"),
        "IP adresini elle gir": ("Enter IP address manually", "Ввести IP-адрес вручную", "手动输入 IP 地址"),
        "Başlat’ı seçtiğinde Voice Bridge, PS5’in IP adresini kaydeder ve Mac’te DNS hizmetini başlatır. PS5’in ağ ayarları bu adımda değişmez.": ("Start saves your PS5’s IP address and starts the DNS service on your Mac. Your console’s network settings stay unchanged for now.", "Нажми «Запустить», чтобы сохранить IP-адрес PS5 и запустить службу DNS на Mac. На этом этапе настройки сети PS5 не изменятся.", "点按“启动”后，Voice Bridge 会保存 PS5 的 IP 地址并在 Mac 上启动 DNS 服务。此步骤不会更改 PS5 的网络设置。"),
        "Seçilen PS5": ("Selected PS5", "Выбранная PS5", "已选择的 PS5"),
        "Mac · Birincil DNS": ("Mac · Primary DNS", "Mac · Основной DNS", "Mac · 首选 DNS"),
        "İkincil DNS": ("Secondary DNS", "Дополнительный DNS", "备用 DNS"),
        "Mac yanıt vermezse PS5, internet erişimi için ikincil DNS’i kullanabilir. Discord aktarımı için Mac açık olmalı.": ("If your Mac stops responding, your PS5 may use the secondary DNS for internet access. Keep your Mac on to relay Discord connections.", "Если Mac не отвечает, PS5 может использовать дополнительный DNS для доступа в интернет. Для работы Discord через ретранслятор оставь Mac включённым.", "如果 Mac 没有响应，PS5 可以尝试通过备用 DNS 上网。要转发 Discord 连接，请保持 Mac 开机。"),
        "macOS yönetici onayı isteyebilir. Discord bağlantısını Mac üzerinden yönlendirmek için sonraki adımda bu iki DNS adresini PS5’e gir.": ("macOS may ask for administrator approval. In the next step, enter both DNS addresses on your PS5 to route Discord connections through your Mac.", "macOS может запросить права администратора. На следующем шаге введи оба адреса DNS на PS5, чтобы направить подключения Discord через Mac.", "macOS 可能需要管理员授权。下一步请在 PS5 上输入这两个 DNS 地址，让 Discord 连接经由 Mac 转发。"),
        "Aktarıcı çalışıyor": ("Relay running", "Ретранслятор работает", "转发服务正在运行"),
        "PS5’te Ayarlar → Ağ → Ayarlar → İnternet Bağlantısını Kur yolunu izle. Bağlı olduğun ağda Seçenekler tuşuna bas ve Gelişmiş Ayarlar’ı aç.": ("On PS5, go to Settings → Network → Settings → Set Up Internet Connection. Highlight your network, press Options and open Advanced Settings.", "На PS5 открой «Настройки → Сеть → Настройки → Установить соединение с Интернетом». Выбери свою сеть, нажми Options и открой «Дополнительные настройки».", "在 PS5 上打开“设定 → 网络 → 设定 → 设定互联网连接”。选中当前网络，按选项键，然后打开“高级设定”。"),
        "Mevcut ayarları not al. DNS Ayarları’nı Manuel yapıp aşağıdaki adresleri gir.": ("Note your current settings. Set DNS Settings to Manual and enter these addresses.", "Запиши текущие настройки. В разделе «Настройки DNS» выбери «Вручную» и введи эти адреса.", "记下当前设置。将“DNS 设定”改为“手动”，然后输入以下地址。"),
        "Birincil DNS": ("Primary DNS", "Основной DNS", "首选 DNS"),
        "Diğer ayarları değiştirmeden kaydet. İnternet bağlantısını test edip Discord’da bir ses kanalına katıl.": ("Save without changing anything else. Test your internet connection and join a Discord voice channel.", "Сохрани остальные параметры без изменений. Проверь подключение к интернету и войди в голосовой канал Discord.", "保留其他设置并保存。测试互联网连接，然后加入 Discord 语音频道。"),
        "Hızlı erişim": ("Quick access", "Быстрый доступ", "快速控制"),
        "Etkin": ("Active", "Активно", "已启用"),
        "İzin ver": ("Allow", "Разрешить", "允许"),
        "Kayıtlı PS5 adresiyle başlatıp durdururken parola gerekmez.": ("Start and stop without a password for the saved PS5 address.", "Для запуска и остановки с сохранённым адресом PS5 пароль не нужен.", "使用已保存的 PS5 地址时，无需密码即可启动或停止服务。"),
        "İsteğe bağlı bu yardımcı, yönetici onayıyla kalıcı olarak kurulur. Kayıtlı PS5 adresiyle aktarıcıyı parolasız başlatıp durdurabilirsin.": ("Administrator approval installs an optional persistent helper. You can then start and stop the relay without a password for the saved PS5 address.", "С разрешения администратора устанавливается постоянная вспомогательная служба. Она позволяет запускать и останавливать ретранслятор без пароля для сохранённого адреса PS5.", "经管理员授权后，可安装常驻辅助程序。使用已保存的 PS5 地址时，无需密码即可启动或停止转发服务。"),
        "Geri": ("Back", "Назад", "上一步"),
        "Daha sonra": ("Later", "Позже", "稍后"),
        "Tamamla": ("Finish", "Готово", "完成"),
        "Başlat": ("Start", "Запустить", "启动"),
        "Devam": ("Continue", "Далее", "继续"),
        "PS5 trafiği etkin": ("PS5 traffic detected", "Есть трафик PS5", "检测到 PS5 流量"),
        "Son trafik · ": ("Last activity · ", "Последняя активность · ", "上次活动 · "),
        "PS5 trafiği bekleniyor": ("Waiting for PS5 traffic", "Ожидание трафика PS5", "正在等待 PS5 流量"),
        "Durdur": ("Stop", "Остановить", "停止"),
        "Voice Bridge’i aç": ("Open Voice Bridge", "Открыть Voice Bridge", "打开 Voice Bridge"),
        "Çıkış aktarıcıyı durdurmaz.": ("Quitting leaves the relay running.", "При выходе ретранслятор продолжит работу.", "退出应用后转发服务仍会运行。"),
        "Çıkış": ("Quit", "Выйти", "退出"),
        "Servis durum kaydı güncel değil. Yeniden Başlat’ı deneyin.": ("Service status is out of date. Try restarting the relay.", "Состояние службы устарело. Перезапусти ретранслятор.", "服务状态已过期。请尝试重启转发服务。"),
        "LAN bilgisi alınamadı. Bağlantını kontrol edip yenile.": ("Couldn’t read network settings. Check your connection and refresh.", "Не удалось получить параметры сети. Проверь подключение и обнови данные.", "无法读取局域网设置。请检查连接后刷新。"),
        "Yönetici onayı iptal edildi.": ("Administrator approval was canceled.", "Запрос прав администратора отменён.", "已取消管理员授权。"),
        "İşlem tamamlanamadı. Yönetici iznini ve uygulama kurulumunu kontrol et.": ("Couldn’t complete the operation. Check administrator permissions and the installation.", "Не удалось завершить операцию. Проверь права администратора и установку приложения.", "操作未完成。请检查管理员权限及应用安装情况。"),
        "Tek seferlik izinle bu Mac’te aktarıcıyı parolasız başlatıp durdurabilirsin.": ("Approve once to start and stop the relay on this Mac without a password.", "Разреши один раз, чтобы запускать и останавливать ретранслятор на этом Mac без пароля.", "授权一次后，即可在这台 Mac 上免密启动或停止转发服务。"),
        "İzin alınamadı. Standart mod kullanılabilir.": ("Permission wasn’t granted. Standard mode is still available.", "Нет разрешения. Можно использовать обычный режим.", "未获得授权。仍可使用标准模式。"),
        "Hızlı erişime ulaşılamadı. Bağlantı ayrıntılarından tekrar dene.": ("Quick access is unavailable. Try again in Connection details.", "Быстрый доступ недоступен. Повтори попытку в разделе «Параметры подключения».", "快速控制不可用。请在“连接详情”中重试。"),
        "Aktarıcı durumu değiştirilemedi.": ("Couldn’t change relay status.", "Не удалось изменить состояние ретранслятора.", "无法更改转发服务状态。"),
        "Yeni PS5 adresini kaydetmek için yönetici izni gerekiyor.": ("Saving a new PS5 address requires administrator approval.", "Для сохранения нового адреса PS5 нужны права администратора.", "保存新的 PS5 地址需要管理员授权。"),
        "macOS yönetici izni bekleniyor…": ("Waiting for macOS administrator approval…", "Ожидание разрешения администратора macOS…", "正在等待 macOS 管理员授权…"),
        "Durum doğrulanamadı. Aktarıcıyı kontrol et.": ("Couldn’t verify the status. Check the relay.", "Не удалось проверить состояние. Проверь ретранслятор.", "无法确认状态。请检查转发服务。"),
        "Aktarıcıyı kontrol et.": ("Check the relay.", "Проверь ретранслятор.", "请检查转发服务。"),
        "Mac’in IP’si değişti. Aktarıcıyı yeniden başlatıp PS5 DNS’ini güncelle.": ("Your Mac’s IP address changed. Restart the relay and update the DNS address on your PS5.", "IP-адрес Mac изменился. Перезапусти ретранслятор и обнови адрес DNS на PS5.", "Mac 的 IP 地址已更改。请重启转发服务并更新 PS5 的 DNS 地址。"),
        "PS5 adresini gir": ("Enter PS5 address", "Ввести адрес PS5", "输入 PS5 地址"),
        "Bağlantıyı kontrol et": ("Check connection", "Проверить подключение", "检查连接"),
        "Henüz trafik görülmedi": ("No traffic yet", "Трафика пока нет", "暂无流量"),
        "İzleme kapalı": ("Monitoring off", "Мониторинг выключен", "监测已关闭"),
        "Veri bekleniyor": ("Waiting for data", "Ожидание данных", "正在等待数据"),
        "PS5 trafiği": ("PS5 traffic", "Трафик PS5", "PS5 流量"),
        "Yalnız ayarlı PS5 IP’sinden gelen DNS ve aktarıcı trafiğini gösterir. Sessizlik cihazın kapalı olduğunu, trafik ise Discord sesinin çalıştığını kanıtlamaz.": ("Only DNS and relay traffic from the configured PS5 address is shown. Silence does not mean the PS5 is off, and traffic cannot confirm voice chat.", "Здесь виден только трафик DNS и ретранслятора с указанного адреса PS5. По нему нельзя определить, выключена ли консоль и работает ли голосовой чат.", "仅显示来自已配置 PS5 地址的 DNS 和转发流量。没有流量并不代表主机已关机，有流量也无法确认语音聊天是否正常。"),
        "Bekle": ("Please wait", "Подожди", "请稍候"),
        "DNS aktarıcısını durdurur.": ("Stops the DNS relay.", "Останавливает ретранслятор DNS.", "停止 DNS 转发服务。"),
        "DNS aktarıcısını başlatır.": ("Starts the DNS relay.", "Запускает ретранслятор DNS.", "启动 DNS 转发服务。"),
        "DNS adresini kopyala": ("Copy DNS address", "Скопировать адрес DNS", "复制 DNS 地址"),
        "Mac kapalıyken internet aksarsa PS5 DNS’ini Otomatik yap.": ("If the internet stops working when your Mac is off, set PS5 DNS to Automatic.", "Если при выключенном Mac пропадает интернет, выбери на PS5 автоматическую настройку DNS.", "如果 Mac 关机后无法上网，请将 PS5 的 DNS 设为“自动”。"),
        "Bağlantı ayrıntıları": ("Connection details", "Параметры подключения", "连接详情"),
        "Açık": ("Expanded", "Развёрнуто", "已展开"),
        "Kapalı": ("Collapsed", "Свёрнуто", "已收起"),
        "Yerel ağ bilgisini yenile": ("Refresh network information", "Обновить данные сети", "刷新网络信息"),
        "Birincil DNS · Mac": ("Primary DNS · Mac", "Основной DNS · Mac", "首选 DNS · Mac"),
        "Seçtiğin adresi PS5’e elle gir.": ("Enter the selected address on your PS5 manually.", "Введи выбранный адрес на PS5 вручную.", "请在 PS5 上手动输入所选地址。"),
        "İkincil DNS adresini kopyala": ("Copy secondary DNS address", "Скопировать дополнительный DNS", "复制备用 DNS 地址"),
        "Modem geçidi": ("Router gateway", "Шлюз", "路由器网关"),
        "Bu hesap için kalıcı yardımcı kurar. Kayıtlı adresle başlatıp durdururken parola sorulmaz.": ("Installs a persistent helper for this account. Start and stop without a password for the saved address.", "Устанавливает постоянную службу для этой учётной записи. С сохранённым адресом запуск и остановка доступны без пароля.", "为此账户安装常驻辅助程序。使用已保存的地址时，无需密码即可启动或停止服务。"),
        "DNS sorgusu": ("DNS queries", "Запросы DNS", "DNS 查询"),
        "Yönlendirme": ("Redirects", "Перенаправления", "重定向"),
        "TCP bağlantısı": ("TCP connections", "TCP-соединения", "TCP 连接"),
        "Kurulum rehberini aç": ("Open setup guide", "Открыть мастер настройки", "打开设置向导"),
        "Aktarıcı kapalı": ("Relay off", "Ретранслятор выключен", "转发服务已关闭"),
        "Başlatılıyor…": ("Starting…", "Запуск…", "正在启动…"),
        "Aktarıcı açık": ("Relay on", "Ретранслятор включён", "转发服务已开启"),
        "Durduruluyor…": ("Stopping…", "Остановка…", "正在停止…"),
        "Kontrol gerekiyor": ("Needs attention", "Нужна проверка", "需要检查"),
        "PS5’in IPv4 adresini gir.": ("Enter the IPv4 address of your PS5.", "Введи IPv4-адрес PS5.", "请输入 PS5 的 IPv4 地址。"),
        "Mac’in yerel ağ bilgilerini yenile.": ("Refresh your Mac’s network information.", "Обнови данные локальной сети Mac.", "请刷新 Mac 的局域网信息。"),
        "Mac veya modem adresi yerine PS5 adresini gir.": ("Enter the PS5 address instead of the Mac or router address.", "Укажи адрес PS5, а не Mac или маршрутизатора.", "请输入 PS5 的地址，请勿输入 Mac 或路由器的地址。"),
        "PS5 ve Mac aynı yerel ağda olmalı. Adresi kontrol et.": ("Your PS5 and Mac must be on the same network. Check the address.", "PS5 и Mac должны быть в одной сети. Проверь адрес.", "PS5 和 Mac 必须连接到同一局域网。请检查地址。"),
        "Dil": ("Language", "Язык", "语言"),
        "Adım": ("Step", "Шаг", "步骤"),
        "Az önce": ("Just now", "Только что", "刚刚"),
        "%d dk önce": ("%d min ago", "%d мин назад", "%d 分钟前"),
        "%d sa önce": ("%d hr ago", "%d ч назад", "%d 小时前"),
        "%d gün önce": ("%d d ago", "%d дн. назад", "%d 天前"),
    ]
}
