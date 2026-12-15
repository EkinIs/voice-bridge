import SwiftUI
import AppKit

struct RelayMenu: View {
    @ObservedObject var model: Model
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Text("Voice Bridge · " + model.t(model.phase.label))
        if model.running {
            switch model.presence {
            case .active: Text(model.t("PS5 trafiği etkin"))
            case .lastSeen(let age): Text(model.t("Son trafik · ") + model.language.duration(age))
            default: Text(model.t("PS5 trafiği bekleniyor"))
            }
        } else if let issue = model.problem { Text(model.t(issue)) }
        if !model.message.isEmpty { Text(model.t(model.message)) }
        Divider()
        Button(model.running ? model.t("Durdur") : model.t("Başlat")) {
            model.action(start:!model.running)
        }.disabled(model.disabled)
        Button(model.t("Voice Bridge’i aç")) {
            openWindow(id:"main")
            NSApp.activate(ignoringOtherApps:true)
        }
        Divider()
        if model.running { Text(model.t("Çıkış aktarıcıyı durdurmaz.")) }
        Button(model.t("Çıkış")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

struct PowerStyle: ButtonStyle {
    var running: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius:15,style:.continuous)
        let colors: [Color] = running
            ? [.white.opacity(0.20),.white.opacity(0.08)]
            : [Color(red:0.18,green:0.49,blue:1),Color(red:0.035,green:0.26,blue:0.78)]
        return configuration.label
            .background {
                shape.fill(LinearGradient(colors:colors,startPoint:.top,endPoint:.bottom))
                    .overlay(shape.fill(LinearGradient(colors:[.white.opacity(0.18),.clear],
                                                       startPoint:.topLeading,endPoint:.center)))
                    .overlay(shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.58),.white.opacity(0.11),.white.opacity(0.24)],
                                                                startPoint:.top,endPoint:.bottom),lineWidth:0.85))
                    .shadow(color:running ? .black.opacity(0.10) : .blue.opacity(hover ? 0.30 : 0.16),radius:9,y:4)
            }
            .contentShape(shape)
            .brightness(configuration.isPressed ? -0.1 : hover ? 0.055 : 0)
            .scaleEffect(!reduced && configuration.isPressed ? 0.966 : 1)
            .animation(reduced ? nil : .easeOut(duration:0.15),value:configuration.isPressed)
            .animation(reduced ? nil : .easeOut(duration:0.18),value:hover)
            .onHover { hover = $0 }
    }
}

struct TrafficWave: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/18,paused:reduced)) { tick in
            let t = reduced ? 0 : tick.date.timeIntervalSinceReferenceDate * 4
            HStack(spacing:2) {
                ForEach(0..<5,id:\.self) { i in
                    let amplitude = 1 - abs(Double(i)-2)*0.27
                    Capsule().frame(width:2,height:3 + amplitude * (7 + 4*sin(t+Double(i)*1.5)))
                }
            }.frame(height:15)
        }.accessibilityHidden(true)
    }
}

struct LanguagePicker: View {
    @ObservedObject var model: Model
    var body: some View {
        HStack {
            Label(model.t("Dil"), systemImage:"globe").foregroundColor(Palette.soft)
            Spacer()
            Picker(model.t("Dil"), selection:Binding(get:{ model.language },set:{ language in
                model.language = language
                UserDefaults.standard.set(language.rawValue,forKey:"interfaceLanguage")
            })) {
                ForEach(AppLanguage.allCases,id:\.self) { language in
                    Text(language.name).tag(language)
                }
            }.labelsHidden().fixedSize()
        }.font(TypeScale.detail)
    }
}
