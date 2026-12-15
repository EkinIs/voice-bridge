enum ConsoleAddress {
    static func parse(_ text: String) -> UInt32? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var number: UInt32 = 0
        for part in parts {
            guard let byte = UInt8(part), String(byte) == part else { return nil }
            number = (number << 8) | UInt32(byte)
        }
        return number
    }

    static func problem(_ text: String, mac: String?, router: String?, mask: String?) -> String? {
        guard let ip = parse(text) else { return "PS5’in IPv4 adresini gir." }
        guard let local = parse(mac ?? ""), let gateway = parse(router ?? ""),
              let net = parse(mask ?? ""), net != 0, (~net & (~net &+ 1)) == 0
        else { return "Mac’in yerel ağ bilgilerini yenile." }
        guard ip != local, ip != gateway else { return "Mac veya modem adresi yerine PS5 adresini gir." }
        guard ip & net == local & net, ip & ~net != 0, ip & ~net != ~net
        else { return "PS5 ve Mac aynı yerel ağda olmalı. Adresi kontrol et." }
        return nil
    }
}
