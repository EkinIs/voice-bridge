import Foundation
@main struct DiscoveryTests {
    static func main() throws {
        let lan = try JSONDecoder().decode(LAN.self,from:Data(#"{"localIP":"10.0.0.2","gateway":"10.0.0.1","mask":"255.255.255.0","interface":"en4"}"#.utf8))
        let table = """
        ? (10.0.0.14) at f4:64:12:0:0:1 on en4 ifscope [ethernet]
        ? (10.0.0.3) at 0:1f:a7:0:0:2 on en4 ifscope [ethernet]
        ? (10.0.0.3) at 00:1F:A7:0:0:2 on en4
        ? (10.0.0.5) at (incomplete) on en4
        ? (10.0.0.9) at 02:00:00:00:00:01 on en4
        ? (10.0.0.1) at f4:64:12:0:0:1 on en4
        ? (10.0.0.2) at f4:64:12:0:0:1 on en4
        ? (10.0.0.6) at f4:64:12:0:0:1 on en0
        ? (10.0.1.6) at f4:64:12:0:0:1 on en4
        ? (10.0.0.4) at f4:64:12:0:0:zz on en4
        """
        precondition(ConsoleDiscovery.candidates(table,on:lan) == ["10.0.0.3","10.0.0.14"])
        precondition(ConsoleDiscovery.candidates("",on:lan).isEmpty)
        let ok = "HTTP/1.1 200 Ok\r\nhost-type:PS5\r\ndevice-discovery-protocol-version:00030010\r\n"
        func accepted(_ text: String, _ ip: String = "10.0.0.42", _ port: UInt16 = 9302) -> Bool {
            PS5Discovery.accepts(text, ip:ip, port:port, lan:lan)
        }
        precondition(PS5Discovery.broadcast(lan) == 0x0A0000FF)
        let publicLAN = LAN(localIP:"203.0.113.2",gateway:"203.0.113.1",mask:lan.mask,interface:"en0")
        let badMask = LAN(localIP:lan.localIP,gateway:lan.gateway,mask:"255.0.255.0",interface:"en0")
        precondition(PS5Discovery.broadcast(publicLAN) == nil)
        precondition(PS5Discovery.broadcast(badMask) == nil)
        precondition(accepted(ok))
        precondition(accepted(ok.replacingOccurrences(of:"200 Ok",with:"620 Server Standby")))
        precondition(accepted(ok.replacingOccurrences(of:"\r\n",with:"\n")))
        precondition(!accepted(ok.replacingOccurrences(of:"PS5",with:"PS4")))
        precondition(!accepted(ok.replacingOccurrences(of:"00030010",with:"00020020")))
        precondition(!accepted(ok.replacingOccurrences(of:"200",with:"500")))
        precondition(!accepted(ok + "host-type:PS4\n"))
        precondition(!accepted(ok,"10.0.1.42"))
        precondition(!accepted(ok,"10.0.0.1"))
        precondition(!accepted(ok,"10.0.0.255"))
        precondition(!accepted(ok,"10.0.0.42",987))
        print("Discovery fixtures passed")
    }
}
