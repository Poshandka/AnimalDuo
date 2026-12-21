// SPDX-License-Identifier: GPL-3.0-or-later
#if os(iOS)
import SwiftUI
import UIKit

@MainActor private final class RemoteCompanionSession:ObservableObject {
    let connection:RemoteCompanionConnection
    let model:CompanionModel
    let artwork:RemoteCompanionArtwork
    init(){
        let c=RemoteCompanionConnection();connection=c
        model=CompanionModel(reader:{c.values},sender:{c.action($0,$1)},images:{c.image($0,completion:$1)},polling:false)
        artwork=RemoteCompanionArtwork(loader:{c.image($0,completion:$1)})
        model.remoteMode=true;model.externalController=true
        #if DEBUG
        RemoteCompanionDiagnostics.connection=c;RemoteCompanionDiagnostics.model=model;RemoteCompanionDiagnostics.artwork=artwork
        #endif
        let m=model,a=artwork
        c.changed={[weak m,weak c,weak a] in
            guard let m,let c,let a else{return}
            if a.generation != c.renderGeneration{m.islandName=""}
            m.remotePages=c.supportedPages
            if !c.supportedPages.contains(m.page.rawValue){m.page = .map}
            a.setScope(c.renderGeneration,online:c.phase == .connected);m.poll()
        }
    }
}
struct RemoteCompanionView:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var session=RemoteCompanionSession()
    var body:some View {RemoteCompanionScreen(connection:session.connection,model:session.model,artwork:session.artwork,close:{dismiss()})
        .onAppear{DMRemoteCompanionHost.shared().setClientMode(true);dm_remote_orientation(true);session.model.visible(true);session.connection.start()}
        .onDisappear{session.model.visible(false);session.connection.stop();dm_remote_orientation(false);DMRemoteCompanionHost.shared().setClientMode(false)}
        .onChange(of:scenePhase){_,phase in session.model.visible(phase == .active);session.connection.setActive(phase == .active);session.artwork.setScope(session.connection.renderGeneration,online:phase == .active && session.connection.phase == .connected)}
        .onChange(of:session.connection.phase){_,phase in session.artwork.setScope(session.connection.renderGeneration,online:phase == .connected)}
    }
}
private struct RemoteCompanionScreen:View {
    @ObservedObject var connection:RemoteCompanionConnection
    @ObservedObject var model:CompanionModel
    let artwork:RemoteCompanionArtwork
    let close:()->Void
    @State private var code=""
    @State private var address=""
    @State private var port=""
    @State private var showConnection=false
    private func t(_ key:String)->String{remoteCompanionText(key)}
    var body:some View {
        #if DEBUG
        let _ = {RemoteCompanionDiagnostics.screenBodies+=1}()
        #endif
        VStack(spacing:0){
            HStack(spacing:12){
                Button(action:close){Image(systemName:"chevron.left");Text(t("Settings"))}.accessibilityIdentifier("remote.close")
                Spacer();Label("AnimalDuo",systemImage:"leaf").font(.subheadline.weight(.semibold));Spacer()
                Circle().fill(connection.phase == .connected ? Color.green:Color.orange).frame(width:7,height:7)
                Button{showConnection.toggle()}label:{Text(t(connection.phase == .connected ? "Connected":"Connection")).font(.caption).lineLimit(1);Image(systemName:"network")}.accessibilityIdentifier("remote.connection-settings")
            }.padding(.horizontal,16).padding(.vertical,10).background(RemotePalette.paper)
            if !showConnection && (connection.phase == .connected || connection.hasSnapshot && [.connecting,.reconnecting,.paused].contains(connection.phase)) {
                RemoteCompanionWorkspace(model:model,connection:connection,artwork:artwork).id(connection.renderGeneration)
            }else{
                Form {
                    Section {
                        Label(t("Map, Critterpedia and pockets from Mac or iPad"),systemImage:"rectangle.on.rectangle")
                        Text(t("Keep the game running on Mac or iPad on the same local network. This mode does not need game resources or a save on the phone.")).font(.footnote)
                    }
                    Section(t("Nearby game devices")){
                        ForEach(connection.macs){mac in Button{code="";connection.connect(mac);showConnection=false}label:{Label(mac.name,systemImage:"rectangle.connected.to.line.below")}}
                        if connection.macs.isEmpty{Text(t("On iPad, enable iPhone companion for iPad; on Mac, open Phone companion → Pair phone…"));Text(t("If no device appears, allow Local Network access in system Settings.")).font(.footnote).foregroundStyle(.secondary)}
                    }
                    if connection.phase == .pairing {
                        Section(t("Pair with game device")){
                            TextField(t("Six-digit code"),text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode).onChange(of:code){_,value in code=String(value.filter(\.isNumber).prefix(6))}.accessibilityIdentifier("remote.code")
                            Button(t("Connect")){connection.pair(code:code)}.disabled(code.count != 6 || !connection.canPair).accessibilityIdentifier("remote.pair")
                            Button(t("Pair again")){code="";connection.pairAgain()}.accessibilityIdentifier("remote.pair-again")
                            Text(t(connection.status)).font(.footnote)
                        }
                    }
                    if connection.phase == .connected {Section{Button(t("Return to companion")){showConnection=false}}}
                    Section(t("Enter game device address")){
                        TextField(t("Game device local IP or hostname"),text:$address).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("remote.address")
                        TextField(t("Port shown on game device"),text:$port).keyboardType(.numberPad).accessibilityIdentifier("remote.port")
                        Button(t("Connect")){if let number=UInt16(port){code="";connection.connectAddress(address.trimmingCharacters(in:.whitespacesAndNewlines),port:number);showConnection=false}}.disabled(address.isEmpty || UInt16(port)==nil).accessibilityIdentifier("remote.connect-manual")
                    }
                }.scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden)
            }
        }.background(RemotePalette.paper).tint(RemotePalette.green).fontDesign(.rounded).preferredColorScheme(.light)
    }
}
#endif
