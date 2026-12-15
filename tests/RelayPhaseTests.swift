@main struct PhaseTests {
    static func main() {
        for (state,request,expected) in [
            (nil,nil,RelayPhase.off), ("stopped",true,.starting), ("starting",nil,.starting),
            ("running",nil,.running), ("running",false,.stopping), ("stopping",nil,.stopping),
            ("error",nil,.error), ("stopped",nil,.off)
        ] as [(String?,Bool?,RelayPhase)] {
            precondition(RelayPhase.resolve(state,requested:request) == expected)
            precondition(expected.transitioning == (expected == .starting || expected == .stopping))
        }
        print("8 phase checks passed")
    }
}
