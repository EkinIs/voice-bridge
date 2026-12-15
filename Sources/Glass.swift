import SwiftUI
import AppKit

// Only the backing surface is translucent. Controls keep their own opacity.
final class WindowGlass: NSVisualEffectView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.hasShadow = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct Frost: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowGlass {
        let view = WindowGlass()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.appearance = NSAppearance(named: .darkAqua)
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: WindowGlass, context: Context) {}
}

struct GlassSurface: View {
    let phase: RelayPhase
    var forceSolid = false
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorSchemeContrast) private var contrast
    private var light: Double {
        switch phase {
        case .starting: return 0.35
        case .running: return 0.22
        default: return 0.105
        }
    }
    var body: some View {
        ZStack {
            if solid || forceSolid {
                Color(red:0.085,green:0.10,blue:0.135)
            } else {
                Frost()
                Color(red:0.028,green:0.057,blue:0.125)
                    .opacity(contrast == .increased ? 0.72 : 0.36)
                LinearGradient(colors:[.white.opacity(0.075),.clear,.black.opacity(0.22)],
                               startPoint:.topLeading,endPoint:.bottomTrailing)
            }
            GeometryReader { bounds in
                RadialGradient(colors:[Color(red:0.38,green:0.68,blue:1).opacity(light),.clear],
                               center:UnitPoint(x:0.76,y:110 / max(1,bounds.size.height)),
                               startRadius:4,endRadius:194)
                    .animation(still ? nil : .easeInOut(duration:0.55),value:phase)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct GlassRim: View {
    var body: some View {
        RoundedRectangle(cornerRadius:16,style:.continuous)
            .strokeBorder(LinearGradient(colors:[.white.opacity(0.29),.white.opacity(0.07),.white.opacity(0.13)],
                                         startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.75)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

enum TypeScale {
    static let title = Font.system(size:31,weight:.semibold,design:.rounded)
    static let heading = Font.system(size:26,weight:.semibold,design:.rounded)
    static let status = Font.system(size:14,weight:.medium,design:.rounded)
    static let action = Font.system(size:15,weight:.semibold,design:.rounded)
    static let row = Font.system(size:13,weight:.medium)
    static let detail = Font.system(size:12,weight:.regular)
}
