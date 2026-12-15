// This target renders the real AppKit / SwiftUI views with private data replaced.
// No network, launchd actions, or real user preferences are needed.
import AppKit
import SwiftUI

@main struct WindowSnapshots {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .darkAqua)
        let suite = "tr.voicebridge.snapshots." + UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        for language in AppLanguage.allCases {
        for mode in ["setup","review","dns","empty","multiple","home","active","details","light","dark","opaque"] {
            if language != .tr && !["setup","review","dns","active","home","details"].contains(mode) { continue }
            prefs.set(!["setup","review","dns","empty","multiple"].contains(mode), forKey:"setupCompleted07")
            prefs.set("8.8.8.8",forKey:"secondaryDNS")
            let model = Model()
            model.language = language
            model.lan = LAN(localIP:"192.168.50.2",gateway:"192.168.50.1",mask:"255.255.255.0",interface:"en0")
            model.ps5 = mode == "empty" ? "" : "192.168.50.20"
            model.discovery = .init(addresses:mode == "empty" ? [] : mode == "multiple" ? ["192.168.50.20","192.168.50.23","192.168.50.42","192.168.50.44"] : ["192.168.50.20"],fromPS5:mode != "multiple")
            if mode == "active" || mode == "dns" {
                let now = Int64(Date().timeIntervalSince1970)
                model.status = RelayStatus(state:"running",message:"",localIP:"192.168.50.2",gateway:"192.168.50.1",ps5IP:model.ps5,ps5LastSeen:now,updated:now,dns:10,redirected:2,tcp:1,rejected:0,errors:0)
            }
            let view = ContentView(model:model,settings:mode == "details",reviewSetup:mode == "review",forceSolid:mode == "opaque").defaultAppStorage(prefs)
            // AppKit cache snapshots omit the WindowServer backdrop. Use local
            // colors under the native material so no desktop pixels can leak.
            let ground: [Color]
            switch mode {
            case "light": ground = [.white,.white]
            case "dark": ground = [.black,.black]
            default: ground = [Color(red:0.28,green:0.33,blue:0.47),
                               Color(red:0.095,green:0.15,blue:0.25),
                               Color(red:0.35,green:0.26,blue:0.41)]
            }
            let backdrop = LinearGradient(colors:ground,startPoint:.topLeading,endPoint:.bottomTrailing)
            let host = NSHostingView(rootView:view
                .background(backdrop.ignoresSafeArea()))
            let window = NSWindow(contentRect:NSRect(origin:.zero,size:host.fittingSize),
                                  styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],
                                  backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.contentView = host
            window.setContentSize(host.fittingSize)
            window.center()
            window.makeKeyAndOrderFront(nil)
            RunLoop.current.run(until:Date().addingTimeInterval(1))
            window.setContentSize(host.fittingSize)
            window.displayIfNeeded()
            guard let frame = host.superview,
                  let bitmap = frame.bitmapImageRepForCachingDisplay(in:frame.bounds)
            else { fatalError("Missing frame") }
            frame.cacheDisplay(in:frame.bounds,to:bitmap)
            if mode != "opaque" {
                precondition(!window.isOpaque && window.backgroundColor == .clear, "Window is not transparent")
            }
            let folder = ["light","dark","opaque","empty","multiple"].contains(mode) ? "build/" : "docs/assets/"
            let prefix = language == .tr ? "" : language.rawValue + "-"
            let file = URL(fileURLWithPath:folder + prefix + mode + ".png")
            try bitmap.representation(using:.png,properties:[:])!.write(to:file)
            window.close()
        }
        }
    }
}
