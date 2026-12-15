import Foundation

@main struct LanguageTests {
    static func main() {
        let name = "tr.voicebridge.language-tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName:name)!
        defer { defaults.removePersistentDomain(forName:name) }
        for (code, lang, start, age) in [
            ("tr-TR", AppLanguage.tr, "Başlat", "2 dk önce"),
            ("en-GB", .en, "Start", "2 min ago"),
            ("ru-RU", .ru, "Запустить", "2 мин назад"),
            ("zh-Hans-CN", .zh, "启动", "2 分钟前")
        ] {
            precondition(AppLanguage.initial(defaults,preferred:[code]) == lang)
            precondition(lang.text("Başlat") == start && lang.duration(120) == age)
            precondition(lang.text("192.168.1.1") == "192.168.1.1")
            for k in AppLanguage.catalog.keys {
                precondition(!lang.text(k).isEmpty)
                if lang != .tr { precondition(lang.text(k) != k) }
            }
        }
        precondition(AppLanguage.initial(defaults,preferred:["de-DE"]) == .en)
        defaults.set("ru",forKey:"interfaceLanguage")
        precondition(AppLanguage.initial(defaults,preferred:["tr-TR"]) == .ru)
        print("4 languages, \(AppLanguage.catalog.count) entries, overrides and fallback passed")
    }
}
