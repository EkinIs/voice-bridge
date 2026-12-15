import Foundation

struct LAN: Decodable {
    let localIP, gateway, mask, interface: String
}

enum ConsoleDiscovery {
    // macOS arp -an may omit a leading zero from each octet.
    static func candidates(_ table: String, on lan: LAN) -> [String] {
        var found = Set<String>()
        for line in table.split(whereSeparator: { $0.isNewline }) {
            let fields = line.split(whereSeparator: { $0.isWhitespace })
            guard fields.count >= 6, fields[2] == "at", fields[4] == "on",
                  fields[5] == lan.interface, fields[1].first == "(", fields[1].last == ")" else { continue }
            let ip = String(fields[1].dropFirst().dropLast())
            guard ConsoleAddress.problem(ip, mac:lan.localIP, router:lan.gateway, mask:lan.mask) == nil else { continue }
            let parts = fields[3].split(separator:":", omittingEmptySubsequences:false)
            guard parts.count == 6, parts.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy(\.isHexDigit) }) else { continue }
            let prefix = parts.prefix(3).map { ($0.count == 1 ? "0" : "") + $0.uppercased() }.joined()
            if sonyPrefixes.contains(prefix) { found.insert(ip) }
        }
        return found.sorted { $0.compare($1, options:.numeric) == .orderedAscending }
    }

    struct Suggestions: Sendable {
        let addresses: [String]
        let fromPS5: Bool
    }

    static func read(_ lan: LAN) -> Suggestions? {
        if let cached = cachedCandidates(lan), !cached.isEmpty { return Suggestions(addresses:cached, fromPS5:false) }
        return PS5Discovery.search(lan).map { Suggestions(addresses:$0, fromPS5:true) }
    }

    private static func cachedCandidates(_ lan: LAN) -> [String]? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath:"/usr/sbin/arp")
        p.arguments = ["-an"]
        p.environment = ["LC_ALL":"C"]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let bytes = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return candidates(String(decoding:bytes,as:UTF8.self),on:lan)
    }
}

// One SRCH datagram on the selected private LAN. No wake, pairing or credentials.
enum PS5Discovery {
    private static let port: UInt16 = 9302
    private static let version = "00030010"

    static func broadcast(_ lan: LAN) -> UInt32? {
        guard let ip = ConsoleAddress.parse(lan.localIP), let mask = ConsoleAddress.parse(lan.mask),
              (16...30).contains(mask.nonzeroBitCount), (~mask & (~mask &+ 1)) == 0,
              ip & ~mask != 0, ip & ~mask != ~mask else { return nil }
        let dest = ip | ~mask
        for range in [0x0A000000...0x0AFFFFFF, 0xAC100000...0xAC1FFFFF, 0xC0A80000...0xC0A8FFFF] as [ClosedRange<UInt32>] {
            if range.contains(ip) && range.contains(dest) { return dest }
        }
        return nil
    }

    static func accepts(_ text: String, ip: String, port: UInt16, lan: LAN) -> Bool {
        guard port == self.port,
              ConsoleAddress.problem(ip, mac:lan.localIP, router:lan.gateway, mask:lan.mask) == nil else { return false }
        let lines = text.replacingOccurrences(of:"\r\n",with:"\n").components(separatedBy:"\n")
        guard let status = lines.first, status.hasPrefix("HTTP/1.1 200 ") || status.hasPrefix("HTTP/1.1 620 ") else { return false }
        var model: String?, protocolID: String?
        for line in lines.dropFirst() {
            if line.isEmpty { break }
            guard let colon = line.firstIndex(of:":") else { continue }
            let value = line[line.index(after:colon)...].trimmingCharacters(in:.whitespaces)
            switch line[..<colon].lowercased() {
            case "host-type": guard model == nil else { return false }; model = value
            case "device-discovery-protocol-version": guard protocolID == nil else { return false }; protocolID = value
            default: break
            }
        }
        return model == "PS5" && protocolID == version
    }

    static func search(_ lan: LAN) -> [String]? {
        guard let dest = broadcast(lan), let local = ConsoleAddress.parse(lan.localIP) else { return nil }
        var index = if_nametoindex(lan.interface)
        guard index != 0 else { return nil }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var yes: Int32 = 1
        guard setsockopt(fd,IPPROTO_IP,IP_BOUND_IF,&index,socklen_t(MemoryLayout.size(ofValue:index))) == 0,
              setsockopt(fd,SOL_SOCKET,SO_BROADCAST,&yes,socklen_t(MemoryLayout<Int32>.size)) == 0 else { return nil }
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = local.bigEndian
        let length = socklen_t(addr.sin_len)
        let bound = withUnsafePointer(to:&addr) { ptr in
            ptr.withMemoryRebound(to:sockaddr.self,capacity:1) { Darwin.bind(fd,$0,length) }
        }
        guard bound == 0 else { return nil }
        addr.sin_addr.s_addr = dest.bigEndian
        addr.sin_port = port.bigEndian
        let request = Array("SRCH * HTTP/1.1\ndevice-discovery-protocol-version:\(version)\n".utf8)
        let sent = withUnsafePointer(to:&addr) { ptr in
            ptr.withMemoryRebound(to:sockaddr.self,capacity:1) { sendto(fd,request,request.count,0,$0,length) }
        }
        guard sent == request.count else { return nil }

        var found = Set<String>()
        var event = pollfd(fd:fd, events:Int16(POLLIN), revents:0)
        var bytes = [UInt8](repeating:0,count:4097)
        let deadline = ProcessInfo.processInfo.systemUptime + 1.2
        for _ in 0..<32 {
            let ms = Int32((deadline - ProcessInfo.processInfo.systemUptime) * 1000)
            guard ms > 0, poll(&event,1,ms) > 0, event.revents & Int16(POLLIN) != 0 else { break }
            var peer = sockaddr_in(), size = length
            let count = withUnsafeMutablePointer(to:&peer) { ptr in
                ptr.withMemoryRebound(to:sockaddr.self,capacity:1) { recvfrom(fd,&bytes,4097,MSG_DONTWAIT,$0,&size) }
            }
            guard (1...4096).contains(count), size == length, peer.sin_family == AF_INET,
                  let text = String(bytes:bytes.prefix(count),encoding:.utf8) else { continue }
            var ipBuffer = [CChar](repeating:0,count:Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET,&peer.sin_addr,&ipBuffer,socklen_t(INET_ADDRSTRLEN)) != nil else { continue }
            let ip = String(cString:ipBuffer)
            if accepts(text,ip:ip,port:UInt16(bigEndian:peer.sin_port),lan:lan) { found.insert(ip) }
        }
        return found.sorted()
    }
}
