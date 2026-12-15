import SwiftUI

private struct SearchSignal: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var expand = false
    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { n in
                Circle().stroke(Palette.cyan, lineWidth:1.5)
                    .scaleEffect(expand ? 1 : 0.26).opacity(expand ? 0 : 0.95)
                    .animation(reduced ? nil : .easeOut(duration:1.1).repeatForever(autoreverses:false).delay(Double(n)*0.44),value:expand)
            }
            Circle().fill(Palette.cyan).frame(width:7,height:7)
        }.frame(width:36,height:36).accessibilityHidden(true)
         .onAppear { expand = !reduced }
    }
}

private struct DeviceRow: View {
    let ip: String
    let language: AppLanguage
    let direct: Bool
    let selected: Bool
    let select: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius:13,style:.continuous)
        Button(action:select) {
            HStack(spacing:11) {
                Image(systemName:direct ? "antenna.radiowaves.left.and.right" : "network")
                    .font(.system(size:16,weight:.medium)).foregroundColor(direct ? Palette.mint : Palette.cyan)
                    .frame(width:32,height:32).background(.black.opacity(0.16),in:Circle())
                VStack(alignment:.leading,spacing:3) {
                    Text(direct ? "PlayStation 5" : language.text("Sony cihazı")).font(TypeScale.status)
                    Text(ip).font(.system(size:12,design:.monospaced)).foregroundColor(Palette.soft)
                }
                Spacer()
                if selected {
                    Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette)
                        .foregroundStyle(.white,Color.blue).transition(.scale.combined(with:.opacity))
                } else { Image(systemName:"circle").foregroundColor(.white.opacity(0.48)) }
            }.font(.system(size:19)).padding(.horizontal,13).frame(height:58)
             .background(selected ? Color.blue.opacity(0.23) : .white.opacity(hover ? 0.12 : 0.06),in:shape)
             .overlay(shape.strokeBorder(selected ? Palette.cyan : .white.opacity(0.14),lineWidth:selected ? 1.4 : 0.8))
             .contentShape(shape)
        }.buttonStyle(.plain).onHover { hover = $0 }
         .accessibilityValue(selected ? language.text("Seçili") : language.text("Seç"))
         .animation(reduced ? nil : .spring(response:0.32,dampingFraction:0.78),value:selected)
         .animation(reduced ? nil : .easeOut(duration:0.15),value:hover)
    }
}

struct SetupGuide: View {
    @ObservedObject var model: Model
    @Binding var complete: Bool
    @Binding var secondary: String
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State var review = false
    @State private var manual = false
    private var active: Bool { model.running }
    private var waiting: Bool { model.busy || model.phase.transitioning }
    private var step: Int { active ? 3 : review ? 2 : 1 }
    private var title: String { active ? model.t("PS5’te DNS’i ayarla") : review ? model.t("Bağlantıyı hazırla") : model.t("PS5’ini seç") }
    private var card: RoundedRectangle { RoundedRectangle(cornerRadius:13,style:.continuous) }

    private func note(_ text: String) -> some View {
        Text(text).foregroundColor(Palette.soft).fixedSize(horizontal:false,vertical:true)
            .frame(maxWidth:.infinity,alignment:.leading)
    }

    private var deviceRows: some View {
        VStack(spacing:7) {
            ForEach(model.suggestions,id:\.self) { ip in
                DeviceRow(ip:ip,language:model.language,direct:model.discovery?.fromPS5 == true,selected:model.ps5 == ip) {
                    model.ps5 = ip
                    manual = false
                    model.message = ""
                }
            }
        }
    }

    private var choose: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text(model.t("Yerel ağdaki cihazlar")).font(TypeScale.status)
                if !model.suggestions.isEmpty {
                    Text(String(model.suggestions.count)).monospacedDigit().font(TypeScale.detail)
                        .padding(.horizontal,6).padding(.vertical,2).background(.white.opacity(0.11),in:Capsule())
                }
                Spacer()
                Button { model.inspect() } label: {
                    Label(model.t("Yenile"),systemImage:"arrow.clockwise").font(TypeScale.detail)
                }.disabled(model.searching || waiting)
            }
            if model.searching {
                HStack(spacing:10) { SearchSignal(); Text(model.t("Aynı ağdaki PS5’ler aranıyor…")) }
                    .padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:58,alignment:.leading)
                    .background(.white.opacity(0.055),in:card)
            } else if model.suggestions.isEmpty {
                note(model.discovery == nil ? model.t("Cihaz listesi alınamadı. Mac’in ağ bağlantısını kontrol edip yeniden dene.") : model.t("PS5 bulunamadı. Konsolun açık ve Mac ile aynı ağa bağlı olduğundan emin ol, ardından Yenile’yi seç."))
            } else {
                Group {
                    if model.suggestions.count > 3 {
                        ScrollView { deviceRows.padding(.trailing,8) }.frame(height:187)
                    } else { deviceRows }
                }.transition(.opacity.combined(with:.offset(y:reduced ? 0 : 7)))
                if model.discovery?.fromPS5 == false {
                    note(model.t("Bu Sony cihazları Mac’in ağ kayıtlarında görünüyor. Kayıtlar eski olabilir."))
                }
            }
            note(model.t("Adresi PS5’te Ayarlar → Ağ → Bağlantı Durumu → Bağlantı Durumunu Görüntüle ekranındaki IPv4 adresiyle karşılaştır."))
            if manual || (!model.searching && (model.suggestions.isEmpty || (!model.ps5.isEmpty && !model.suggestions.contains(model.ps5)))) {
                HStack {
                    Text(model.t("PS5 IPv4 adresi")).font(TypeScale.row)
                    TextField(model.t("Örn. 192.168.1.20"),text:Binding(get:{ model.ps5 },set:{ manual = true; model.ps5 = $0 })).textFieldStyle(.roundedBorder)
                }
                if !model.ps5.isEmpty, let reason = model.problem { Text(model.t(reason)).foregroundColor(.orange) }
            } else if !model.searching {
                Button { manual = true } label: { Label(model.t("IP adresini elle gir"),systemImage:"keyboard") }
                    .buttonStyle(.plain).foregroundColor(Palette.cyan)
            }
        }.animation(reduced ? nil : .easeOut(duration:0.26),value:model.searching)
         .animation(reduced ? nil : .easeOut(duration:0.18),value:manual)
    }

    private func address(_ title:String,_ ip:String) -> some View {
        HStack {
            Text(title).font(TypeScale.row)
            Spacer()
            Text(ip).font(.system(size:13,weight:.medium,design:.monospaced)).textSelection(.enabled)
        }
    }

    private var confirm: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(model.t("Başlat’ı seçtiğinde Voice Bridge, PS5’in IP adresini kaydeder ve Mac’te DNS hizmetini başlatır. PS5’in ağ ayarları bu adımda değişmez."))
            VStack(spacing:11) {
                address(model.t("Seçilen PS5"),model.ps5)
                Divider()
                address(model.t("Mac · Birincil DNS"),model.lan?.localIP ?? "—")
                Divider()
                HStack {
                    Text(model.t("İkincil DNS")).font(TypeScale.row)
                    Spacer()
                    Picker(model.t("İkincil DNS"),selection:$secondary) {
                        Text("Google · 8.8.8.8").tag("8.8.8.8")
                        Text("Cloudflare · 1.1.1.1").tag("1.1.1.1")
                    }.labelsHidden().fixedSize()
                }
            }.padding(14).background(.black.opacity(0.15),in:card)
            note(model.t("Mac yanıt vermezse PS5, internet erişimi için ikincil DNS’i kullanabilir. Discord aktarımı için Mac açık olmalı."))
            Label {
                Text(model.t("macOS yönetici onayı isteyebilir. Discord bağlantısını Mac üzerinden yönlendirmek için sonraki adımda bu iki DNS adresini PS5’e gir."))
                    .fixedSize(horizontal:false,vertical:true)
            } icon: { Image(systemName:"lock").foregroundColor(Palette.cyan) }
            .font(TypeScale.detail).foregroundColor(Palette.soft)
        }
    }

    private var finish: some View {
        VStack(alignment:.leading,spacing:13) {
            Label(model.t("Aktarıcı çalışıyor"),systemImage:"checkmark.circle.fill").foregroundColor(Palette.mint).font(TypeScale.row)
            Text(model.t("PS5’te Ayarlar → Ağ → Ayarlar → İnternet Bağlantısını Kur yolunu izle. Bağlı olduğun ağda Seçenekler tuşuna bas ve Gelişmiş Ayarlar’ı aç."))
            note(model.t("Mevcut ayarları not al. DNS Ayarları’nı Manuel yapıp aşağıdaki adresleri gir."))
            VStack(spacing:11) {
                address(model.t("Birincil DNS"),model.status?.localIP ?? "—")
                Divider()
                address(model.t("İkincil DNS"),secondary)
            }.padding(14).background(.black.opacity(0.15),in:card)
            note(model.t("Diğer ayarları değiştirmeden kaydet. İnternet bağlantısını test edip Discord’da bir ses kanalına katıl."))
            Divider()
            HStack {
                Text(model.t("Hızlı erişim")).font(TypeScale.status)
                Spacer()
                if model.quick { Label(model.t("Etkin"),systemImage:"checkmark").foregroundColor(Palette.mint) }
                else { Button(model.t("İzin ver")) { model.prepare(retry:true) }.disabled(waiting) }
            }
            note(model.quick ? model.t("Kayıtlı PS5 adresiyle başlatıp durdururken parola gerekmez.") : model.t("İsteğe bağlı bu yardımcı, yönetici onayıyla kalıcı olarak kurulur. Kayıtlı PS5 adresiyle aktarıcıyı parolasız başlatıp durdurabilirsin.")).font(TypeScale.detail)
        }
    }

    var body: some View {
        VStack(alignment:.leading,spacing:17) {
            HStack {
                VStack(alignment:.leading,spacing:8) {
                    Text("Voice Bridge   /   " + model.t("Adım") + " \(step) / 3").font(TypeScale.row).foregroundColor(Palette.soft)
                    Text(title).lineLimit(1).minimumScaleFactor(0.78).font(TypeScale.heading).tracking(-0.55)
                }
                Spacer()
                ConsoleArt(phase:model.phase).scaleEffect(0.53).frame(width:76,height:86)
            }
            HStack(spacing:5) {
                ForEach(1...3,id:\.self) { i in
                    Capsule().fill(i <= step ? Color.blue : Color.white.opacity(0.15)).frame(height:3)
                }
            }.accessibilityHidden(true)
            Group {
                if active { finish } else if review { confirm } else { choose }
            }.fixedSize(horizontal:false,vertical:true)
            if step == 1 { LanguagePicker(model:model) }
            if !model.message.isEmpty || model.status?.state == "error" {
                Text(model.t(model.message.isEmpty ? model.status?.message ?? "" : model.message))
                    .font(.callout).foregroundColor(.orange).lineLimit(4)
            }
            HStack {
                if review && !active { Button(model.t("Geri")) { model.message = ""; review = false }.disabled(waiting) }
                if !active && !review { Button(model.t("Daha sonra")) { complete = true }.disabled(waiting) }
                Spacer()
                Button(active ? model.t("Tamamla") : review ? model.t("Başlat") : model.t("Devam")) {
                    if active { complete = true }
                    else if review { model.action(start:true) }
                    else { review = true }
                }.buttonStyle(.borderedProminent).controlSize(.large)
                 .disabled(waiting || (!active && (model.problem != nil || model.searching)))
            }
        }.font(.system(size:13)).lineSpacing(2).frame(width:398).padding(28)
         .animation(reduced ? nil : .easeInOut(duration:0.22),value:step)
    }
}
