import Foundation

// Run with the IPv4 address independently verified on the console.
// Pass --check JSON on line one, then the host's arp -an output via stdin.
@main struct LiveDiscovery {
    static func main() async throws {
        guard CommandLine.arguments.count == 2, let line = readLine() else { exit(64) }
        let lan = try JSONDecoder().decode(LAN.self, from: Data(line.utf8))
        let expected = CommandLine.arguments[1]
        if ProcessInfo.processInfo.environment["DDP_ONLY"] == "1" {
            guard PS5Discovery.search(lan)?.contains(expected) == true else {
                print("No matching DDP reply.")
                exit(1)
            }
            print("DDP matched console without ARP.")
            return
        }
        var table = ""
        while let row = readLine() { table += row + "\n" }
        guard ConsoleDiscovery.candidates(table, on: lan).contains(expected) else {
            print("Inconclusive: reference table has no matching Sony candidate.")
            exit(2)
        }
        let actual = await Task.detached { ConsoleDiscovery.read(lan) }.value
        guard actual?.addresses.contains(expected) == true else {
            print("Failed: console present in reference but absent from live reader.")
            exit(1)
        }
        print("Live discovery matched the console address.")
    }
}
