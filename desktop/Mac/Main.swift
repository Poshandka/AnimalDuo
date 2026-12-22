import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let localFiles=FileManager.default
private let folderOfApp=Bundle.main.bundleURL.deletingLastPathComponent()
private let projectWork=folderOfApp.deletingLastPathComponent().appendingPathComponent("work")
private let localPython=projectWork.appendingPathComponent("build-venv/bin/python")
private var isLocal:Bool {
    folderOfApp.lastPathComponent=="outputs" && localFiles.isExecutableFile(atPath:localPython.path)
}

private enum Launch {
    static func process(_ args:[String]) throws -> Process {
        let task=Process()
        let here=Bundle.main.resourceURL!.appendingPathComponent("tools")
        var env=ProcessInfo.processInfo.environment
        let paths=["/opt/homebrew/bin","/usr/local/bin","/usr/local/share/dotnet","/usr/bin","/bin","/usr/sbin","/sbin"]
        var choices=[URL]()
        if isLocal {choices.append(localPython)}
        if let specified=env["ANIMALDUO_PYTHON"] { choices.append(URL(fileURLWithPath:specified)) }
        choices += ["/opt/homebrew/bin/python3.14","/usr/local/bin/python3.14"].map(URL.init(fileURLWithPath:))
        guard let python=choices.first(where:{localFiles.isExecutableFile(atPath:$0.path)}) else {
            throw NSError(domain:"AnimalDuo",code:1,userInfo:[NSLocalizedDescriptionKey:"请安装 Python 3.14 和依赖，或通过 ANIMALDUO_PYTHON 指定虚拟环境。"])
        }
        env["PATH"]=([python.deletingLastPathComponent().path]+paths+[env["PATH"] ?? ""]).joined(separator:":")
        if isLocal {
            env["NUGET_PACKAGES"]=projectWork.appendingPathComponent("nuget").path
            env["DOTNET_CLI_HOME"]=projectWork.appendingPathComponent("dotnet-home").path
        }
        env["DOTNET_CLI_TELEMETRY_OPTOUT"]="1"
        env["DOTNET_NOLOGO"]="1"
        task.environment=env
        task.executableURL=python
        task.currentDirectoryURL=here
        task.arguments=["-I","-B","-X","utf8",here.appendingPathComponent("convert.py").path]+args
        return task
    }
}

private enum OutputTarget:String,CaseIterable {
    case mac="mac-app", ios="ios"

    static var initial:Self {
        if #available(macOS 27.0, *) {return .mac}
        return .ios
    }
    var title:String { self == .mac ? "Mac 原生应用" : "iPhone / iPad" }
    var symbol:String { self == .mac ? "macbook" : "ipad.and.iphone" }
    var action:String { self == .mac ? "生成 Mac 应用" : "生成完整 IPA" }
    var hint:String {
        self == .mac ? "需要 Apple 芯片和 macOS 27 或更高版本，请预留 32 GiB。"
                     : "请预留至少 32 GiB 空间，生成的 IPA 需要签名后安装。"
    }
}

@MainActor private final class Model: NSObject,ObservableObject,NSWindowDelegate {
    @Published private(set) var target=OutputTarget.initial
    @Published var game:URL?
    @Published var key:URL?
    @Published var destination:URL?=isLocal ? folderOfApp : nil
    @Published var busy=false
    @Published var checking=false
    @Published var result:URL?
    @Published var message=""
    @Published var fraction:Double=0
    @Published var failure=false
    @Published var passed=false
    @Published var drop=false
    weak var window:NSWindow?
    private var activity:NSObjectProtocol?
    private(set) var started=Date()
    func windowShouldClose(_ sender:NSWindow)->Bool { !busy }
    func reset() {
        result=nil; fraction=0; failure=false; passed=false
        message=""
    }
    func select(_ value:OutputTarget) {
        guard !busy, target != value else {return}
        target=value
        reset()
    }
    func openGame() {
        guard !busy, target == .mac, let app=result, app.pathExtension=="app" else {return}
        NSWorkspace.shared.openApplication(at:app,configuration:NSWorkspace.OpenConfiguration()) { _,error in
            guard error != nil else {return}
            DispatchQueue.main.async {
                guard self.result == app else {return}
                self.failure=true
                self.message="应用已生成。未能打开时，请在访达中检查应用和系统要求。"
            }
        }
    }
    func choose(_ kind:Int,forBuild:Bool=false) {
        let p=NSOpenPanel()
        p.canChooseDirectories=kind != 1
        p.canChooseFiles=kind==1
        p.canCreateDirectories=kind==2
        p.allowsMultipleSelection=false
        p.title=["选择游戏文件夹","选择自己的本机密钥文件",target == .mac ? "选择保存 Mac 应用的文件夹":"选择保存 IPA 的文件夹"][kind]
        p.prompt=forBuild ? "选择并生成" : "选择"
        if forBuild {p.message="选定文件夹后，将在本机检查环境并"+target.action+"。"}
        if kind==1,let type=UTType(filenameExtension:"keys") {
            p.allowedContentTypes=[type];p.directoryURL=game
        } else if kind==2 { p.directoryURL=destination ?? game }
        if p.runModal() == .OK,let url=p.url {
            if kind==0 {game=url} else if kind==1 {key=url} else {destination=url}
            reset()
        }
    }
    func apply(_ data:Data) {
        guard let j=try? JSONSerialization.jsonObject(with:data) as? [String:Any],let state=j["stage"] as? String else {return}
        if let msg=j["message"] as? String {message=msg}
        if let progress=j["percent"] as? NSNumber {fraction=max(fraction,min(100,progress.doubleValue))}
        if let f=j["file"] as? String, state=="done", j["target"] as? String == target.rawValue,
           localFiles.fileExists(atPath:f) {result=URL(fileURLWithPath:f)}
        if state=="failed" {failure=true}
        if state=="checked" || result != nil {passed=true}
    }
    func run(_ build:Bool) {
        guard !busy,!build || game != nil else {return}
        let output=destination ?? game
        guard let output else {choose(2);return}
        reset()
        checking = !build
        var args=[build ? "convert" : (game==nil ? "verify-tool":"check"),"--target",target.rawValue,"--output",output.path]
        if let game { args+=["--input",game.path] }
        if let key { args+=["--keys",key.path] }
        do {
            let process=try Launch.process(args)
            let pipe=Pipe()
            process.standardOutput=pipe
            process.standardError=FileHandle.nullDevice
            try process.run()
            started=Date()
            if build {
                activity=ProcessInfo.processInfo.beginActivity(options:.userInitiated,reason:"AnimalDuo 本地转译")
            }
            busy=true
            window?.standardWindowButton(.closeButton)?.isEnabled=false
            message="正在检查本机环境…"
            DispatchQueue.global(qos:.userInitiated).async {
                var pending=Data()
                while true {
                    let chunk=pipe.fileHandleForReading.availableData
                    if chunk.isEmpty {break}
                    pending.append(chunk)
                    while let end=pending.firstIndex(of:10) {
                        let row=Data(pending[..<end])
                        pending.removeSubrange(...end)
                        DispatchQueue.main.async { self.apply(row) }
                    }
                }
                process.waitUntilExit()
                DispatchQueue.main.async {
                    if let token=self.activity {ProcessInfo.processInfo.endActivity(token); self.activity=nil}
                    self.busy=false
                    self.window?.standardWindowButton(.closeButton)?.isEnabled=true
                    if process.terminationStatus != 0 || !self.passed || (build && self.result == nil) {
                        if !self.failure {self.message="生成未完成。请检查输出位置、磁盘空间和本机依赖。"}
                        self.failure=true; self.passed=false
                    } else {self.fraction=100}
                }
            }
        } catch {
            failure=true; message=error.localizedDescription
        }
    }
}

// The artwork stays flat and vector-based in the package. Render the static
// layers once at Retina resolution so progress changes don't repaint the island.
private extension Color {
    init(ink hex: String) { self.init(cgColor: Sketch.color(hex[...])) }
}
private let cocoa=Color(ink:"634b36")
private let teal=Color(ink:"226e5e")
private let moss=Color(ink:"277458")
private let rust=Color(ink:"a63e2b")
private let secondaryInk=Color(ink:"806e57")

private struct Art: View {
    static let art: [String:CGImage] = {
        guard let root=Bundle.main.resourceURL,
              let book=try? Sketch(root.appendingPathComponent("Island/theme.json")) else{return [:]}
        let frames:[String:(Int,Int)]=[
            "backdrop":(704,578),"folder":(58,58),"key":(58,58),"parcel":(58,58),
            "glass":(28,28),"plane":(30,30),"chevron":(8,12),"note":(26,26),
            "shoot":(28,28),"ok":(26,26),"warning":(26,26)]
        return Dictionary(uniqueKeysWithValues:frames.map { key,size in
            (key,book.raster(key,w:size.0,h:size.1,scale:2))
        })
    }()
    var kind:String
    init(_ name:String) {kind=name}
    var body: some View {
        Group {
            if let image=Self.art[kind] {
                Image(decorative:image,scale:2,orientation:.up)
            } else if kind=="backdrop" {
                Color(ink:"fff9e9").frame(width:704,height:578)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
private enum Taste {
    case pick, check, build, clear
    var colors:(String,String,String) {
        switch self {
        case .pick:return ("d7f1df","b9e1c8","bcebd3")
        case .check:return ("d2f2e1","acd9bd","b9edd1")
        case .build:return ("ffda56","e4a949","ffe581")
        case .clear:return ("f4eccf","e2d7b9","fff2b8")
        }
    }
}
private struct SoftButton: ButtonStyle {
    let kind:Taste
    @Environment(\.isEnabled) var enabled
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var hovering=false
    func makeBody(configuration: Configuration)->some View {
        let press=configuration.isPressed
        let over=hovering && enabled
        let (base,under,bright)=kind.colors
        let depth: CGFloat = kind == .build || kind == .check ? 4 : 2
        return configuration.label
            .background {
                ZStack {
                    Capsule().fill(Color(ink:under)).offset(y:press ? 0:depth)
                    Capsule().fill(Color(ink:over ? bright:base))
                    if over {Capsule().strokeBorder(Color.white.opacity(0.65),lineWidth:2)}
                }
            }
            .contentShape(Capsule())
            .offset(y:press ? depth:0)
            .scaleEffect(over && !press && !reduced ? 1.026:1)
            .opacity(enabled ? 1:0.6)
            .animation(reduced ? nil:.easeOut(duration:0.13),value:over)
            .animation(reduced ? nil:.easeOut(duration:0.07),value:press)
            .onHover {hovering=$0}
    }
}
private struct Panel:View {
    @ObservedObject var state:Model
    @Environment(\.accessibilityReduceMotion) var reduced
    private var heading:some View {
        HStack(spacing:2) {
            ForEach(OutputTarget.allCases,id: \.self) { option in
                let selected=state.target == option
                Button { state.select(option) } label:{
                    HStack(spacing:6) {
                        Image(systemName:option.symbol).font(.system(size:15,weight:.semibold))
                        Text(option.title).font(.system(size:14,weight:.bold,design:.rounded))
                    }
                    .foregroundStyle(selected ? Color.white:cocoa)
                    .frame(width:143,height:32)
                    .background { Capsule().fill(selected ? teal:.clear) }
                    .contentShape(Capsule())
                }.buttonStyle(.plain)
                    .accessibilityLabel(option.title).accessibilityAddTraits(selected ? .isSelected:[])
                    .help(option == .mac ? "生成独立运行的 macOS 应用 (.app)" : "生成 iPhone 和 iPad 安装包 (.ipa)")
            }
        }
        .padding(4)
        .background { Capsule().fill(Color(ink:"fff9e9")).shadow(color:teal.opacity(0.32),radius:0,y:3) }
        .animation(reduced ? nil:.easeOut(duration:0.16),value:state.target)
        .disabled(state.busy)
        .accessibilityElement(children:.contain)
        .accessibilityLabel("选择生成的应用类型")
    }
    private func row(_ idx:Int,_ icon:String,_ name:String,_ url:URL?,_ prompt:String)->some View {
        let restore=idx>0 && url != nil
        let active=idx==0 && state.drop
        let value=url.map{ $0.lastPathComponent.isEmpty ? $0.path : $0.lastPathComponent } ?? prompt
        return HStack(spacing:0) {
            Button{ state.choose(idx) } label:{
                HStack(spacing:18){
                    Art(icon)
                    VStack(alignment:.leading,spacing:4){
                        Text(name).font(.system(size:18,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                        Text(active ? "松开即可导入文件夹" : value)
                            .font(.system(size:14,weight:url == nil ? .medium : .semibold,design:.rounded))
                            .foregroundStyle(url==nil && !active ? secondaryInk:teal)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength:8)
                }
                .frame(maxWidth:.infinity,minHeight:65,alignment:.leading)
                .contentShape(Rectangle())
            }.buttonStyle(.plain).help(idx==1 ? value : (url?.path ?? prompt))
                .accessibilityLabel(name+"，"+value)
            if restore {
                Button { if idx==1 {state.key=nil} else {state.destination=nil}; state.reset() } label:{
                    Image(systemName:"xmark").font(.system(size:11,weight:.bold))
                        .foregroundStyle(cocoa).frame(width:26,height:26)
                }.buttonStyle(SoftButton(kind:.clear)).help("恢复默认"+name)
                    .accessibilityLabel("恢复默认"+name).padding(.trailing,15)
            }
            Button {state.choose(idx)} label:{
                HStack(spacing:10) {
                    Text(url==nil ? "选择" : "更换").font(.system(size:15,weight:.bold,design:.rounded))
                    Art("chevron")
                }.foregroundStyle(teal).frame(width:98,height:36)
            }.buttonStyle(SoftButton(kind:.pick)).accessibilityLabel("选择"+name)
        }
        .disabled(state.busy)
        .frame(width:588,height:70)
        .background {
            if active {
                RoundedRectangle(cornerRadius:27).fill(Color(ink:"eff4ce"))
                    .overlay(RoundedRectangle(cornerRadius:27).stroke(teal,style:StrokeStyle(lineWidth:2,dash:[5,5])))
                    .padding(.horizontal,-14).padding(.vertical,2)
            }
        }
    }
    private var status:some View {
        let hasSuccess=state.passed && !state.failure && !state.busy
        let text=state.message.isEmpty ? state.target.hint:state.message
        let tone=state.failure ? rust:(hasSuccess || state.busy ? moss:cocoa)
        return ZStack {
            RoundedRectangle(cornerRadius:22).fill(Color(ink:state.failure ? "ffe7db" : (hasSuccess || state.busy ? "e4f4dc":"f7efd4")))
            HStack(spacing:11){
                Art(state.failure ? "warning" : (hasSuccess ? "ok" : (state.busy ? "shoot":"note")))
                Text(text)
                    .font(.system(size:14,weight:.semibold,design:.rounded)).foregroundStyle(tone)
                    .lineLimit(2).minimumScaleFactor(0.84).frame(maxWidth:.infinity,alignment:.leading)
                    .help(text)
                if state.busy {
                    TimelineView(.periodic(from:state.started,by:1)) { timeline in
                        let seconds=max(0,Int(timeline.date.timeIntervalSince(state.started)))
                        Text(String(format:"%02d:%02d   %d%%",seconds/60,seconds%60,Int(state.fraction)))
                            .font(.system(size:14,weight:.bold,design:.rounded))
                            .monospacedDigit().foregroundStyle(teal).fixedSize()
                    }
                }
            }.padding(.horizontal,15).offset(y:state.busy ? -6:0)
            if state.busy {
                ZStack(alignment:.leading) {
                    Capsule().fill(Color(ink:"c4e3c7"))
                    Capsule().fill(Color(ink:"38b092")).frame(width:max(6,548*state.fraction/100))
                }.frame(width:548,height:7).offset(y:15)
                    .animation(reduced ? nil:.easeOut(duration:0.26),value:state.fraction)
            }
        }.frame(width:588,height:56)
        .accessibilityElement(children:.combine)
    }
    private func action(_ label:String,_ icon:String,_ kind:Taste,_ width:CGFloat,_ block:@escaping ()->Void)->some View {
        Button(action:block) {
            HStack(spacing:10) {
                Art(icon)
                Text(label).font(.system(size:kind == .build ? 19:16,weight:.bold,design:.rounded))
            }.frame(width:width,height:52).foregroundStyle(kind == .build ? cocoa:teal)
        }.buttonStyle(SoftButton(kind:kind)).accessibilityLabel(label)
    }
    var body:some View {
        ZStack(alignment:.topLeading) {
            Art("backdrop")
            heading.offset(x:42,y:96)
            VStack(spacing:1) {
                row(0,"folder","游戏文件夹",state.game,"拖入本体和 3.0.3 更新所在的文件夹")
                row(1,"key","本机密钥",state.key,"自动查找游戏文件夹中的 prod.keys")
                row(2,"parcel","保存位置",state.destination,"与游戏文件夹相同")
            }.offset(x:58,y:172)
            status.offset(x:58,y:394)
            HStack(spacing:16) {
                if let result=state.result, state.target == .mac {
                    action("重新生成","plane",.check,157) {state.run(true)}
                    action("在访达中显示","glass",.check,186) {NSWorkspace.shared.activateFileViewerSelecting([result])}
                    action("打开游戏","ok",.build,213) {state.openGame()}
                } else {
                    action(state.checking && state.busy ? "检查中…" : "检查环境","glass",.check,state.result == nil ? 202:166) {state.run(false)}
                    if let result=state.result {
                        action("在访达中显示","ok",.check,177) {
                            NSWorkspace.shared.activateFileViewerSelecting([result])
                        }
                    }
                    action(state.busy && !state.checking ? "正在生成…" : (state.result == nil ? state.target.action:"重新生成"),"plane",.build,state.result == nil ? 370:213) {
                        if state.game==nil {state.choose(0,forBuild:true)}
                        if state.game != nil {state.run(true)}
                    }.keyboardShortcut(.defaultAction)
                }
            }.disabled(state.busy).offset(x:58,y:467)
        }
        .frame(width:704,height:578,alignment:.topLeading)
        .background(Color(ink:"fff9e9"))
        .dropDestination(for:URL.self) { urls,_ in
            guard !state.busy,urls.count==1,let url=urls.first,url.isFileURL,
                  (try? url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true else{return false}
            state.game=url;state.reset();return true
        } isTargeted:{state.drop=$0 && !state.busy}
        .ignoresSafeArea()
    }
}


@MainActor private func makeIslandWindow(_ model:Model)->NSWindow {
    let box=NSRect(x:0,y:0,width:704,height:578)
    let view=NSHostingView(rootView:Panel(state:model))
    view.safeAreaRegions=[]
    view.sizingOptions=[]
    view.frame=box
    let win=NSWindow(contentRect:box,styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
    win.title="AnimalDuo 转译助手 1.4.1"
    win.titlebarAppearsTransparent=true
    win.titleVisibility = .hidden
    win.isMovableByWindowBackground=true
    win.appearance=NSAppearance(named:.aqua)
    win.contentView=view
    win.setContentSize(box.size)
    return win
}

@MainActor private final class AppDelegate:NSObject,NSApplicationDelegate {
    let model=Model()
    var panel:NSWindow?
    func applicationDidFinishLaunching(_ notification:Notification) {
        let win=makeIslandWindow(model)
        win.isReleasedWhenClosed=false
        win.delegate=model
        model.window=win; panel=win
        let bar=NSMenu()
        let menu=NSMenu()
        let root=NSMenuItem()
        bar.addItem(root);root.submenu=menu
        menu.addItem(withTitle:"隐藏转译助手",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        menu.addItem(withTitle:"退出转译助手",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=bar
        win.center();win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if model.busy {
            let alert=NSAlert()
            alert.messageText="正在处理本地文件"
            alert.informativeText="可以先最小化窗口，完成后再退出。"
            alert.runModal()
            return .terminateCancel
        }
        return .terminateNow
    }
}

@main private struct Main {
    @MainActor static func main() {
        let args=Array(CommandLine.arguments.dropFirst())
        if let a=args.first,["verify-tool","check","convert"].contains(a) {
            do {
                let task=try Launch.process(args)
                try task.run();task.waitUntilExit();exit(task.terminationStatus)
            } catch {print(error.localizedDescription);exit(1)}
        }
        let app=NSApplication.shared
        let delegate=AppDelegate()
        app.setActivationPolicy(.regular)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
