// SPDX-License-Identifier: GPL-3.0-or-later
#if os(iOS)
import SwiftUI
import Combine
import UIKit

@MainActor final class MobileCompanionHostModel:ObservableObject {
    @Published private(set) var supported=false
    @Published private(set) var enabled=false
    @Published private(set) var connected=false
    @Published private(set) var status=""
    @Published private(set) var code=""
    @Published private(set) var port:UInt16=0
    @Published private(set) var seconds=0
    private let host=DMRemoteCompanionHost.shared()
    private var observation:AnyCancellable?
    init(){
        refresh()
        observation=NotificationCenter.default.publisher(for:Notification.Name("DmMobileCompanionHostChanged"),object:host)
            .sink{[weak self] _ in Task{@MainActor in self?.refresh()}}
    }
    func refresh(){supported=host.supported;enabled=host.enabled;connected=host.connected;status=host.status;code=host.pairingCode;port=host.port;seconds=Int(host.pairingSeconds)}
    func enable(_ value:Bool){host.setEnabled(value);refresh()}
    func pair(){host.pair();refresh()}
}
struct MobileCompanionHostSettings:View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model=MobileCompanionHostModel()
    private func t(_ key:String)->String{remoteCompanionText(key)}
    var body:some View {
        NavigationStack{
            Form{
                Section{
                    Toggle(t("Let iPhone be this iPad's companion"),isOn:Binding(get:{model.enabled},set:{model.enable($0)}))
                        .disabled(!model.supported).accessibilityIdentifier("remote.host-enabled")
                    Text(t("This iPad runs the game and saves progress. Your iPhone shows the map, Critterpedia and pockets over the same Wi-Fi.")).font(.footnote)
                }
                if model.enabled {
                    Section(t("Pair iPhone")){
                        Label(t(model.status),systemImage:model.connected ? "checkmark.circle.fill":"network").accessibilityIdentifier("remote.host-status")
                        if !model.code.isEmpty {
                            Text(model.code).font(.system(size:36,weight:.semibold,design:.monospaced)).frame(maxWidth:.infinity).textSelection(.enabled).accessibilityIdentifier("remote.host-code")
                            Text(t("Code expires in two minutes. Pair again to replace the connected phone.")).font(.footnote)
                        }
                        Button(t("New pairing code")){model.pair()}.accessibilityIdentifier("remote.host-pair")
                        if model.port>0{LabeledContent(t("Port"),value:String(model.port))}
                        Text(t("Open Companion mode on iPhone, select this iPad and enter the code. Start the game on iPad to load its island.")).font(.footnote)
                    }
                    Section{
                        Text(t("The local iPad panel returns when the phone disconnects. Keep the iPad game in the foreground; sharing pauses in the background and reconnects on return.")).font(.footnote)
                    }
                }
            }.navigationTitle(t("iPhone companion for iPad"))
                .toolbar{ToolbarItem(placement:.confirmationAction){Button(t("Done")){dismiss()}}}
        }.task{
            while !Task.isCancelled{try? await Task.sleep(for:.seconds(1));if !Task.isCancelled{model.refresh()}}
        }
    }
}
@MainActor @_cdecl("dm_remote_host_show")
func dmRemoteHostShow(_ pointer:UnsafeMutableRawPointer){
    let parent=Unmanaged<UIViewController>.fromOpaque(pointer).takeUnretainedValue()
    guard parent.presentedViewController==nil else{return}
    let sheet=GameHostingController(rootView:MobileCompanionHostSettings());sheet.orientationOwner=parent;sheet.modalPresentationStyle = .pageSheet
    parent.present(sheet,animated:true)
}
#endif
