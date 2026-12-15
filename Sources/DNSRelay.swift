import SwiftUI
import AppKit
import Combine

private let helper = "/Library/PrivilegedHelperTools/tr.voicebridge.relay/voicebridge-relay"
private let job = "system/tr.voicebridge.relay"
struct RelayStatus: Decodable {
 var state: String; var message: String; var localIP: String; var gateway: String; var ps5IP: String
 var ps5LastSeen: Int64?; var ps5DNS: UInt64?; var ps5TCP: UInt64?
 var updated: Int64; var dns: UInt64; var redirected: UInt64; var tcp: UInt64; var rejected: UInt64; var errors: UInt64
}

@MainActor final class Model: ObservableObject {
 @Published var language = AppLanguage.initial()
 func t(_ key: String) -> String { language.text(key) }
 @Published var status: RelayStatus?
 @Published var lan: LAN?
 @Published var ps5 = UserDefaults.standard.string(forKey:"lastPS5") ?? ""
 var problem: String? { ConsoleAddress.problem(ps5,mac:lan?.localIP,router:lan?.gateway,mask:lan?.mask) }
 @Published var busy = false
 @Published var message = ""
 @Published var requested: Bool?
 var phase: RelayPhase { .resolve(status?.state, requested:requested) }
 var running: Bool { status?.state == "running" }
 var disabled: Bool { busy || phase.transitioning || (!running && (problem != nil || searching)) }
 var presence: PS5Presence {
  PS5Presence.resolve(running:running,lastSeen:status?.ps5LastSeen,now:Int64(Date().timeIntervalSince1970))
 }
 private var monitor: AnyCancellable?
 func observe() {
  guard monitor == nil else { refresh(); inspect(); return }
  refresh(); inspect(); prepare()
  monitor = Timer.publish(every:1,on:.main,in:.common).autoconnect().sink { [weak self] _ in self?.refresh() }
 }
 func refresh() {
  if let data = try? Data(contentsOf: URL(fileURLWithPath: "/private/var/run/tr.voicebridge.relay/status.json")), let s = try? JSONDecoder().decode(RelayStatus.self, from:data) {
   if ((s.state == "running" && Date().timeIntervalSince1970 - Double(s.updated) > 5) || (s.state == "starting" && Date().timeIntervalSince1970 - Double(s.updated) > 30)) { status=nil; message="Servis durum kaydı güncel değil. Yeniden Başlat’ı deneyin." }
   else {status=s; if s.state == "running" {ps5=s.ps5IP}}
  } else {status=nil}
 }
 @Published var discovery: ConsoleDiscovery.Suggestions?
 var suggestions: [String] { discovery?.addresses ?? [] }
 @Published var searching = false
 func inspect() {
  guard !searching else { return }
  searching = true
  discovery = nil
  Task { let result = await Task.detached { () -> Data? in
   let p=Process(); p.executableURL=URL(fileURLWithPath:helper); p.arguments=["--check"]; let out=Pipe(); p.standardOutput=out; p.standardError=FileHandle.nullDevice
   do { try p.run(); let b=out.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit();return p.terminationStatus == 0 ? b : nil } catch {return nil}
  }.value
  defer { searching = false }
  if let result, let v = try? JSONDecoder().decode(LAN.self,from:result) {
   lan = v
   if message.hasPrefix("LAN bilgisi") { message = "" }
   if UserDefaults.standard.bool(forKey:"setupCompleted07") == false {
    discovery = await Task.detached { ConsoleDiscovery.read(v) }.value
   }
  } else { lan = nil; message = "LAN bilgisi alınamadı. Bağlantını kontrol edip yenile." }
  }
 }
 @Published var quick = false
 private var saved = ""
 private var checked = false

 private func authorize(_ command: String) async -> String? {
  await Task.detached {
   let escaped = command.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")
   let script = NSAppleScript(source:"do shell script \"\(escaped)\" with administrator privileges")
   var err: NSDictionary?
   guard script?.executeAndReturnError(&err) != nil, err == nil else {
    if (err?[NSAppleScript.errorNumber] as? NSNumber)?.intValue == -128 ||
       (err?[NSAppleScript.errorMessage] as? String)?.lowercased().contains("user canceled") == true {
     return "Yönetici onayı iptal edildi."
    }
    return "İşlem tamamlanamadı. Yönetici iznini ve uygulama kurulumunu kontrol et."
   }
   return nil
  }.value
 }

 func prepare(retry: Bool = false) {
  guard !busy, !checked || retry else { return }
  checked = true
  busy = true
  Task {
   defer { busy = false }
   var address: String? = await RelayControl.request { $0.savedAddress($1) }
   if retry && address == nil && Bundle.main.executableURL?.path == RelayControl.app {
    message = "Tek seferlik izinle bu Mac’te aktarıcıyı parolasız başlatıp durdurabilirsin."
    let error = await authorize("'\(RelayControl.app)' --enable-control \(getuid())")
    if let error { message = error; return }
    address = await RelayControl.request { $0.savedAddress($1) }
   }
   guard let address else {
    quick = false
    if retry { message = "İzin alınamadı. Standart mod kullanılabilir." }
    return
   }
   saved = address
   if !address.isEmpty { ps5 = address }
   quick = true
   message = ""
  }
 }

 func action(start: Bool) {
  guard !busy, !phase.transitioning else { return }
  let ip = ps5
  if start, let problem { message = problem; return }
  busy = true
  requested = start
  message = ""
  Task {
   defer { busy = false; requested = nil; refresh() }
   if quick && (!start || ip == saved) {
    let ok: Bool? = await RelayControl.request { $0.setRunning(start,reply:$1) }
    if ok == nil { quick = false; message = "Hızlı erişime ulaşılamadı. Bağlantı ayrıntılarından tekrar dene." }
    else if ok == false { message = "Aktarıcı durumu değiştirilemedi." }
    if ok == true { await waitForState(start) }
    return
   }
   message = quick ? "Yeni PS5 adresini kaydetmek için yönetici izni gerekiyor." : "macOS yönetici izni bekleniyor…"
   let command = start ? "\(helper) --configure \(ip) && /bin/launchctl kickstart \(job)" : "/bin/launchctl kill SIGTERM \(job)"
   let error = await authorize(command)
   if start && error == nil { saved = ip; UserDefaults.standard.set(ip,forKey:"lastPS5") }
   message = error ?? ""
   if error == nil { await waitForState(start) }
  }
 }
 private func waitForState(_ start: Bool) async {
  for _ in 0..<50 {
   refresh()
   if start ? running : (!running && status?.state != "stopping") { return }
   try? await Task.sleep(nanoseconds:200_000_000)
  }
  message = "Durum doğrulanamadı. Aktarıcıyı kontrol et."
 }
}

enum Palette {
 static let cyan = Color(red:0.42,green:0.70,blue:1)
 static let mint = Color(red:0.48,green:0.94,blue:0.73)
 static let soft = Color.white.opacity(0.80)
}
struct PressStyle: ButtonStyle {
 func makeBody(configuration: Configuration) -> some View {
  configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1)
   .opacity(configuration.isPressed ? 0.8 : 1)
   .animation(.easeOut(duration:0.16),value:configuration.isPressed)
 }
}
struct ContentView: View {
 @ObservedObject var model: Model
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 @AppStorage("setupCompleted07") private var setupComplete=false
 @State var settings=false
 var reviewSetup = false
 var forceSolid = false
 @State private var copied=""
 @AppStorage("secondaryDNS") private var secondaryDNS="1.1.1.1"
 private var running: Bool {model.status?.state == "running"}
 private var starting: Bool {model.status?.state == "starting"}
 private var failed: Bool {model.status?.state == "error"}
 private var addressChanged: Bool {running && model.lan != nil && model.lan?.localIP != model.status?.localIP}
 private var localIP: String {running ? (model.status?.localIP.nonempty ?? "—") : (model.lan?.localIP ?? "—")}
 private var stateColor: Color { failed ? .orange : model.phase.transitioning ? Palette.cyan : running ? Palette.mint : Palette.soft }
 var body: some View {
  Group {
   if !setupComplete {
    SetupGuide(model:model,complete:$setupComplete,secondary:$secondaryDNS,review:reviewSetup)
   } else {
    dashboard
   }
  }
  .frame(width:454)
  .background { GlassSurface(phase:model.phase,forceSolid:forceSolid).ignoresSafeArea() }
  .overlay { GlassRim().ignoresSafeArea() }
  .foregroundColor(.white)
  .preferredColorScheme(.dark)
  #if !WINDOW_SNAPSHOTS
  .onAppear {model.observe()}
  #endif
  .animation(reduceMotion ? nil : .easeInOut(duration:0.22),value:setupComplete)
 }
 private var dashboard: some View {
  VStack(spacing:0) {
   hero
   if !model.message.isEmpty || failed {
    Text(model.t(model.message.nonempty ?? model.status?.message ?? "Aktarıcıyı kontrol et."))
     .foregroundColor(failed ? .orange : Palette.soft).font(.callout).lineLimit(3)
     .textSelection(.enabled).padding(.bottom,12)
   }
   if addressChanged {
    Text(model.t("Mac’in IP’si değişti. Aktarıcıyı yeniden başlatıp PS5 DNS’ini güncelle."))
     .font(.callout).foregroundColor(.orange).padding(.bottom,10)
   }
   if !running && !model.searching && model.problem != nil && !settings {
    Button(model.ps5.isEmpty ? model.t("PS5 adresini gir") : model.t("Bağlantıyı kontrol et")) { settings = true }
     .buttonStyle(.link).padding(.bottom,12)
   }
   Divider()
   consoleIndicator.padding(.vertical,16)
   Divider()
   details.padding(.top,5)
  }.padding(.horizontal,28).padding(.bottom,12)
   .animation(reduceMotion ? nil : .easeInOut(duration:0.45),value:model.phase)
   .animation(reduceMotion ? nil : .easeInOut(duration:0.22),value:settings)
 }
 private var hero: some View {
  HStack(spacing:0) {
   VStack(alignment:.leading,spacing:11) {
    Text("Voice Bridge").font(TypeScale.title).tracking(-0.85)
    HStack(spacing:8) {
     Circle().fill(stateColor).frame(width:7,height:7)
     Text(model.t(model.phase.label)).font(TypeScale.status).lineLimit(1).minimumScaleFactor(0.8).foregroundColor(stateColor)
    }
    powerButton.padding(.top,16)
   }
   Spacer()
   ConsoleArt(phase:model.phase).scaleEffect(1.12).padding(.trailing,6)
  }.padding(.top,35).padding(.bottom,25)
 }
 private var presence: PS5Presence { model.presence }
 private var consoleTint:Color {
  switch presence {case .active:return Palette.mint;case .lastSeen:return Color.orange.opacity(0.85);default:return Palette.soft}
 }
 private var consoleDetail:String {
  switch presence {
  case .active:return model.t("Etkin")
  case .lastSeen(let seconds):return model.t("Son trafik · ") + model.language.duration(seconds)
  case .never:return model.t("Henüz trafik görülmedi")
  case .inactive:return model.t("İzleme kapalı")
  case .pending:return model.t("Veri bekleniyor")
  }
 }
 private var consoleIndicator:some View {
  HStack(spacing:8) {
   Text(model.t("PS5 trafiği")).font(TypeScale.row)
   Spacer()
   if presence == .active {
    TrafficWave().foregroundColor(consoleTint)
   } else { Circle().fill(consoleTint).frame(width:6,height:6) }
   Text(consoleDetail).font(TypeScale.detail).foregroundColor(consoleTint)
  }
   .animation(reduceMotion ? nil : .easeInOut(duration:0.3),value:consoleTint)
   .help(model.t("Yalnız ayarlı PS5 IP’sinden gelen DNS ve aktarıcı trafiğini gösterir. Sessizlik cihazın kapalı olduğunu, trafik ise Discord sesinin çalıştığını kanıtlamaz."))
   .accessibilityElement(children:.combine)
 }
 private var powerButton: some View {
  Button { model.action(start:!running) } label: {
   HStack(spacing:9) {
    if model.busy || model.phase.transitioning {ProgressView().controlSize(.small).tint(.white)}
    else {Image(systemName:running ? "stop.fill" : "power").font(.system(size:13,weight:.bold))}
    Text(model.phase.transitioning ? model.t("Bekle") : running ? model.t("Durdur") : model.t("Başlat"))
     .font(TypeScale.action)
   }.frame(width:162,height:42)
  }.buttonStyle(PowerStyle(running:running)).disabled(model.disabled)
   .opacity(model.disabled && !model.phase.transitioning ? 0.55 : 1)
   .accessibilityHint(running ? model.t("DNS aktarıcısını durdurur.") : model.t("DNS aktarıcısını başlatır."))
 }
 private func dnsRow(_ label:String,_ value:String) -> some View {
  Button {
   NSPasteboard.general.clearContents();NSPasteboard.general.setString(value,forType:.string)
   copied=value
   DispatchQueue.main.asyncAfter(deadline:.now()+1.5) {if copied == value {copied=""}}
  } label: {
   HStack(spacing:9) {
    Text(label).font(.system(size:12)).foregroundColor(Palette.soft)
    Spacer()
    Text(value).font(.system(size:13,design:.monospaced))
    Image(systemName:copied == value ? "checkmark" : "doc.on.doc")
     .font(.system(size:11)).foregroundColor(copied == value ? Palette.mint : Palette.soft)
     .frame(width:14)
   }.contentShape(Rectangle())
  }.buttonStyle(PressStyle()).disabled(value == "—").help(model.t("DNS adresini kopyala"))
 }
 private var reminder: some View {
  HStack(alignment:.top,spacing:7) {
   Image(systemName:"info.circle").font(.system(size:10)).padding(.top,1)
   Text(model.t("Mac kapalıyken internet aksarsa PS5 DNS’ini Otomatik yap."))
    .font(.system(size:11)).fixedSize(horizontal:false,vertical:true)
   Spacer(minLength:0)
  }.foregroundColor(Palette.soft).padding(.horizontal,2)
 }
 private var details: some View {
  VStack(spacing:0) {
   Button {settings.toggle()} label: {
    HStack {
     Image(systemName:"slider.horizontal.3").font(.system(size:12,weight:.medium))
     Text(model.t("Bağlantı ayrıntıları")).font(TypeScale.row)
     Spacer()
     Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold)).rotationEffect(.degrees(settings ? 180 : 0))
    }.foregroundColor(Palette.soft).contentShape(Rectangle()).padding(.vertical,8)
   }.buttonStyle(.plain).accessibilityValue(settings ? model.t("Açık") : model.t("Kapalı"))
   if settings {
    ViewThatFits(in:.vertical) {
     settingsPanel
     ScrollView { settingsPanel }.frame(height:220)
    }.padding(.top,5).transition(.opacity)
   }
  }
 }
 private var settingsPanel: some View {
    VStack(alignment:.leading,spacing:10) {
     HStack {
      Text(model.t("PS5 IPv4 adresi"))
      Spacer()
      TextField("IPv4",text:$model.ps5).font(.system(size:12,design:.monospaced))
       .textFieldStyle(.roundedBorder).frame(width:150).disabled(running || model.busy || starting)
      Button { model.inspect() } label: { Image(systemName:"arrow.clockwise") }
       .buttonStyle(.plain).help(model.t("Yerel ağ bilgisini yenile")).disabled(model.searching)
     }
     if !running, let issue = model.problem {
      Text(model.t(issue)).foregroundColor(.orange).font(.callout)
     }
     dnsRow(model.t("Birincil DNS · Mac"),localIP)
     HStack {
      Text(model.t("İkincil DNS")).foregroundColor(Palette.soft)
      Spacer()
      Picker(model.t("İkincil DNS"),selection:$secondaryDNS) {
      Text("Cloudflare · 1.1.1.1").tag("1.1.1.1")
      Text("Google · 8.8.8.8").tag("8.8.8.8")
      }.labelsHidden().fixedSize().help(model.t("Seçtiğin adresi PS5’e elle gir."))
      Button {
       NSPasteboard.general.clearContents()
       NSPasteboard.general.setString(secondaryDNS,forType:.string)
       copied = secondaryDNS
       DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { if copied == secondaryDNS {copied=""} }
      } label: {
       Image(systemName:copied == secondaryDNS ? "checkmark" : "doc.on.doc")
        .font(.system(size:11)).frame(width:14)
      }.buttonStyle(.plain).help(model.t("İkincil DNS adresini kopyala"))
     }
     HStack {Text(model.t("Modem geçidi"));Spacer();Text(model.lan?.gateway ?? "—").monospaced()}.foregroundColor(Palette.soft)
     Divider()
     HStack {
      Text(model.t("Hızlı erişim"))
      Spacer()
      if model.quick {Text(model.t("Etkin")).foregroundColor(Palette.mint)}
      else {Button(model.t("İzin ver")) {model.prepare(retry:true)}.disabled(model.busy)}
     }
     if !model.quick {
      Text(model.t("Bu hesap için kalıcı yardımcı kurar. Kayıtlı adresle başlatıp durdururken parola sorulmaz."))
       .font(.system(size:11)).foregroundColor(Palette.soft).fixedSize(horizontal:false,vertical:true)
     }
     HStack(spacing:0) {
      metric(model.t("DNS sorgusu"),model.status?.dns ?? 0)
      metric(model.t("Yönlendirme"),model.status?.redirected ?? 0)
      metric(model.t("TCP bağlantısı"),model.status?.tcp ?? 0)
     }
     reminder
     LanguagePicker(model:model)
     Button(model.t("Kurulum rehberini aç")) { setupComplete = false; model.inspect() }.disabled(model.busy)
    }.font(TypeScale.detail).padding(15)
     .background(Color.black.opacity(0.16),in:RoundedRectangle(cornerRadius:15,style:.continuous))
     .overlay(RoundedRectangle(cornerRadius:15,style:.continuous).strokeBorder(.white.opacity(0.13),lineWidth:0.75).allowsHitTesting(false))
 }
 private func metric(_ title:String,_ value:UInt64) -> some View {
  VStack(alignment:.leading,spacing:5) {
   Text("\(value)").font(.system(size:17,weight:.medium,design:.rounded)).monospacedDigit()
   Text(title).font(.system(size:11)).foregroundColor(Palette.soft)
  }.frame(maxWidth:.infinity,alignment:.leading)
 }
}
private extension String {var nonempty:String? {isEmpty ? nil : self}}
#if !WINDOW_SNAPSHOTS
@main struct EntryPoint {
 @MainActor static func main() {
  let args = CommandLine.arguments
  if geteuid() == 0 {
   guard args.count >= 3, let uid = uid_t(args[2]) else { exit(1) }
   if args.count == 4 && args[1] == "--control" && args[3] == RelayControl.receiptHash() { RelayControl.serve(uid:uid) }
   guard args.count == 3, args[1] == "--enable-control" else { exit(1) }
   do { try RelayControl.register(uid:uid); exit(0) } catch { exit(1) }
  }
  DNSRelayApp.main()
 }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { false }
}
struct DNSRelayApp:App {
 @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
 @StateObject private var model = Model()
 var body:some Scene {
  Window("Voice Bridge",id:"main") { ContentView(model:model) }
   .windowStyle(.hiddenTitleBar).windowResizability(.contentSize)
   .commands {CommandGroup(replacing:.newItem){}}
  MenuBarExtra {
   RelayMenu(model:model)
  } label: {
   Image(systemName:model.phase == .running ? "waveform.circle.fill" : "waveform.circle")
    .accessibilityLabel("Voice Bridge · " + model.t(model.phase.label))
  }
 }
}
#endif
