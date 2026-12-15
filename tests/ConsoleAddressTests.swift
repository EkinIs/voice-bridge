@main struct AddressTests {
    static func main() {
        func allowed(_ ip: String, mask: String = "255.255.255.0") -> Bool {
            ConsoleAddress.problem(ip, mac:"192.168.50.2", router:"192.168.50.1", mask: mask) == nil
        }
        for bad in ["", "192.168.50.1", "192.168.50.2", "192.168.50.0", "192.168.50.255",
                    "192.168.51.5", "192.168.50.03", "192.168.50.3;id", "192.168.50.256", "::1"] {
            precondition(!allowed(bad))
        }
        precondition(allowed("192.168.50.5"))
        precondition(allowed("192.168.51.5",mask:"255.255.254.0"))
        precondition(!allowed("192.168.50.5",mask:"255.0.255.0"))
        precondition(ConsoleAddress.problem("10.0.1.9",mac:nil,router:nil,mask:nil) != nil)
        print("14 address checks passed")
    }
}
