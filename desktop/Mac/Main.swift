import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let localFiles=FileManager.default
private let folderOfApp=Bundle.main.bundleURL.deletingLastPathComponent()

private enum Launch {
    static func process(_ args:[String]) throws -> Process {
        let task=Process()
        let here=Bundle.main.resourceURL!.appendingPathComponent("tools")
        let runtime=here.appendingPathComponent("runtime")
        let python=runtime.appendingPathComponent("bin/python3")
        guard localFiles.isExecutableFile(atPath:python.path) else {
            throw NSError(domain:"AnimalDuo",code:1,userInfo:[NSLocalizedDescriptionKey:"无法启动内置 Python，请在本机磁盘重新解压整个转译助手。"])
        }
        var env=ProcessInfo.processInfo.environment.filter { key,_ in
            !["PYTHON","DYLD_","DOTNET_","COMPlus_","NUGET_","MSBUILD","CAPSTONE_"].contains(where: { key.hasPrefix($0) })
        }
        env.removeValue(forKey:"ANIMALDUO_PYTHON")
        env.removeValue(forKey:"LIBCAPSTONE_PATH")
        env.removeValue(forKey:"VIRTUAL_ENV")
        env["PATH"]=[runtime.appendingPathComponent("bin").path,
                     runtime.appendingPathComponent("dotnet").path,"/usr/bin","/bin","/usr/sbin","/sbin"].joined(separator:":")
        env["PYTHONNOUSERSITE"]="1"
        env["PYTHONDONTWRITEBYTECODE"]="1"
        task.environment=env
        task.executableURL=python
        task.currentDirectoryURL=here
        task.arguments=["-I","-B","-X","utf8",here.appendingPathComponent("convert.py").path]+args
        return task
    }
}

enum OutputTarget:String,CaseIterable {
    case mac="mac-app", ios="ios"

    var title:String { self == .mac ? "Mac 原生应用" : "iPhone / iPad" }
    var symbol:String { self == .mac ? "macbook" : "ipad.and.iphone" }
    var action:String { self == .mac ? "生成 Mac 应用" : "生成完整 IPA" }
    var hint:String {
        self == .mac ? "Apple 芯片   ·   macOS 27 或更高版本   ·   预留 32 GiB 空间"
                     : "预留 32 GiB 空间   ·   IPA 需要签名后安装"
    }
}

@MainActor final class Model: NSObject,ObservableObject,NSWindowDelegate {
    @Published private(set) var target:OutputTarget = .ios
    @Published var game:URL?
    @Published var key:URL?
    @Published var destination:URL?=folderOfApp.lastPathComponent=="outputs" ? folderOfApp : nil
    let updates=UpdateChecker()
    @Published private(set) var upgrade:UpgradeStep?
    private var upgradeTask:Task<Void,Never>?
    var updating:Bool {upgrade != nil}

    func startUpgrade() {
        guard !busy,!updating,case let .new(version,_,url?,_)=updates.result else {return}
        updates.visible=false
        drop=false
        upgrade = .fetching(nil)
        window?.standardWindowButton(.closeButton)?.isEnabled=false
        upgradeTask=Task { [self] in
            do {
                let job=try BuilderUpgrade(version:version,url:url)
                try await job.run(progress:{ [weak self] change in
                    Task { @MainActor in
                        guard let self,let phase=self.upgrade else {return}
                        if case .fetching=change,!phase.canCancel {return}
                        self.upgrade=change
                    }
                },ready:{self.upgrade = .verifying})
                upgradeTask=nil
                upgrade=nil
                NSApp.terminate(nil)
            } catch {
                let cancelled=Task.isCancelled
                upgradeTask=nil
                upgrade=nil
                window?.standardWindowButton(.closeButton)?.isEnabled=true
                if cancelled {return}
                let reason=(error as? UpgradeFailure)?.errorDescription ?? "无法完成本次更新，请检查可用空间并重试。"
                updates.reportUpdateFailure(reason)
            }
        }
    }

    func cancelUpgrade() {
        guard upgrade?.canCancel==true else {return}
        upgradeTask?.cancel()
    }


    @Published var guide=GuideState()
    var xcodeURL:URL?
    var fontURL:URL?
    var downloadTask:Process?
    @Published var busy=false
    @Published var checking=false
    @Published var result:URL?
    @Published var message=""
    @Published var fraction:Double=0
    @Published var failure=false
    @Published var passed=false
    @Published var drop=false
    @Published var editingFiles=false
    weak var window:NSWindow?
    private var activity:NSObjectProtocol?
    private(set) var started=Date()
    func windowShouldClose(_ sender:NSWindow)->Bool { !busy && !updating }
    func reset() {
        result=nil; fraction=0; failure=false; passed=false
        message=""
    }
    func select(_ value:OutputTarget) {
        guard !busy,!updating,!guide.visible, target != value else {return}
        target=value
        reset()
    }
    func openGame() {
        guard !busy,!updating, target == .mac, let app=result, app.pathExtension=="app" else {return}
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
        guard !busy,!updating else {return}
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
        guide.consume(j)
        if let msg=j["message"] as? String {message=msg}
        if let progress=j["percent"] as? NSNumber {fraction=max(fraction,min(100,progress.doubleValue))}
        if let f=j["file"] as? String, state=="done", j["target"] as? String == target.rawValue,
           localFiles.fileExists(atPath:f) {result=URL(fileURLWithPath:f)}
        if state=="failed" {failure=true}
        if state=="checked" || (state=="done" && result != nil) {passed=true}
    }
    func run(_ build:Bool,guideOnly:Bool=false,notice:String="") {
        guard !busy,!updating,!build || game != nil,!guide.visible || guideOnly else {return}
        editingFiles=false
        let useInputs = !guideOnly && game != nil
        let testVolume = !guideOnly || guide.issue == .sign
        let output = (testVolume ? (destination ?? game) : nil) ?? localFiles.temporaryDirectory
        let selectedResult = guideOnly ? result : nil
        reset()
        result=selectedResult
        guide=GuideState(visible:guideOnly,notice:notice)
        checking = !build
        var args=[build ? "convert" : (useInputs ? "check":"verify-tool"),"--target",target.rawValue,"--output",output.path]
        if useInputs,let game { args+=["--input",game.path] }
        if useInputs,let key { args+=["--keys",key.path] }
        do {
            let process=try Launch.process(args)
            var environment=process.environment ?? [:]
            environment["ANIMALDUO_GUIDE"]="1"
            environment["ANIMALDUO_XCODE_HINT"]=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.dt.Xcode")?.path
            if let xcodeURL {environment["DEVELOPER_DIR"]=xcodeURL.appendingPathComponent("Contents/Developer").path}
            if let fontURL {environment["ANIMALDUO_FONT"]=fontURL.path}
            process.environment=environment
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
            message="正在检查内置组件、Xcode 和 Metal…"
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
                        if !self.failure {self.message="未完成。请检查输出盘空间、Xcode 和 Metal 工具链。"}
                        self.failure=true; self.passed=false
                    } else {
                        self.fraction=100
                        self.guide.notice=""
                    }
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
            "repository":(22,22),"journal":(22,22),
            "plane":(30,30),"signature":(32,30),"ok":(26,26),"warning":(26,26)]
        return Dictionary(uniqueKeysWithValues:frames.map { key,size in
            (key,book.raster(key=="backdrop" ? "macBackdrop":key,w:size.0,h:size.1,scale:2))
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
    case pick, build, clear, sea
    var colors:(String,String,String) {
        switch self {
        case .sea:return ("d3f3e9","a5dcca","baf0de")
        case .pick:return ("d7f1df","b9e1c8","bcebd3")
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
        let depth: CGFloat = kind == .build ? 4 : 2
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
private struct GuidePanel:View {
    @ObservedObject var state:Model
    private var guide:GuideState {state.guide}

    private func row(_ key:String,_ title:String,_ icon:String,_ note:String,
                     _ button:String?,_ action:@escaping ()->Void)->some View {
        let issue=guide.issue?.component==key ? guide.issue : nil
        let ready=guide.ready[key]
        let active=guide.downloading && key=="metal"
        let tint=active ? teal : (issue != nil ? rust : (ready != nil ? moss : secondaryInk))
        return HStack(spacing:16) {
            Image(systemName:active ? "arrow.down" : (issue != nil ? "exclamationmark" : (ready != nil ? "checkmark":icon)))
                .font(.system(size:18,weight:.bold)).foregroundStyle(tint).frame(width:37,height:37)
                .background(Circle().fill(Color(ink:issue != nil && !active ? "ffe7db" : (active || ready != nil ? "dbf0df":"f7efd4"))))
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.system(size:17,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                if active {
                    HStack(spacing:10) {
                        if let n=guide.percent {
                            ZStack(alignment:.leading) {
                                Capsule().fill(Color(ink:"c4e3c7"))
                                Capsule().fill(teal).frame(width:1.7*CGFloat(n))
                            }.frame(width:170,height:8)
                            Text("\(n)%").monospacedDigit()
                        } else {
                            ProgressView().controlSize(.small)
                            Text(guide.stopping ? "正在停止…" : "正在连接 Apple 并安装组件…")
                        }
                    }.foregroundStyle(teal)
                } else {
                    Text(issue?.summary ?? ready ?? (state.busy && !guide.downloading ? "正在检测…" : note))
                        .font(.system(size:14,weight:.semibold,design:.rounded)).foregroundStyle(tint)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            Spacer(minLength:4)
            if let button {
                Button(action:action) {
                    Text(button).font(.system(size:14,weight:.bold,design:.rounded))
                        .foregroundStyle(teal).frame(width:108,height:36)
                }.buttonStyle(QuietButton()).disabled(state.busy)
            }
        }.frame(width:588,height:70)
    }

    private var message:String {
        if guide.downloading {
            return guide.stopping ? "正在取消下载，完成后会重新检测。" : "由 Xcode 下载并安装 Metal 工具链。安装完成后会自动试编译。"
        }
        if state.busy {return "正在检查转译环境并试编译，请稍候。"}
        if !guide.notice.isEmpty {return guide.notice}
        if state.passed && !state.failure {return "组件已就绪，可以返回继续转译。"}
        return state.message
    }

    var body:some View {
        let problem=state.failure && !state.busy
        let ready=state.passed && !problem && !state.busy
        let main=guide.downloading ? (guide.stopping ? "正在取消…" : "取消下载") :
            (state.busy ? "检测中…" : (guide.issue?.action ?? "返回转译"))
        ZStack(alignment:.topLeading) {
            HStack(spacing:12) {
                Button {state.leaveGuide()} label:{
                    Label("返回",systemImage:"chevron.left").font(.system(size:14,weight:.bold,design:.rounded))
                        .foregroundStyle(.white).frame(width:80,height:32)
                        .background(Capsule().fill(teal)).contentShape(Capsule())
                }.buttonStyle(.plain).disabled(state.busy).keyboardShortcut(.cancelAction)
                Text("安装向导").font(.system(size:16,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                Spacer(minLength:0)
                Text(state.target.title).font(.system(size:13,weight:.semibold,design:.rounded))
                    .foregroundStyle(secondaryInk).padding(.trailing,13)
            }.frame(width:288,alignment:.leading).padding(4).background(Capsule().fill(Color(ink:"fff9e9")).shadow(color:teal.opacity(0.32),radius:0,y:3))
                .offset(x:42,y:96)
            VStack(spacing:1) {
                row("xcode","Xcode 与开发工具","hammer.fill","包含平台 SDK 和编译工具","选择 Xcode") {
                    state.chooseComponent(font:false)
                }
                row("metal","Metal 工具链","square.3.layers.3d","用于编译游戏着色器",
                    guide.application != nil && guide.issue?.component=="metal" && !guide.downloading ? "打开 Xcode" : nil) {
                    state.openXcode()
                }
                row("font","打包字体","character.book.closed.fill","支持本机 TTF / TTC 文件",
                    guide.issue == .font ? "打开字体册" : "选择字体") {
                    if guide.issue == .font {state.openFontBook()} else {state.chooseComponent(font:true)}
                }
            }.offset(x:58,y:172)
            HStack(spacing:11) {
                if problem {Art("warning")}
                Text(message).font(.system(size:14,weight:.semibold,design:.rounded))
                    .foregroundStyle(problem ? rust : (ready ? moss : cocoa))
                    .lineLimit(2).minimumScaleFactor(0.82).multilineTextAlignment(.center).help(message)
            }.padding(.horizontal,15).frame(width:588,height:48)
                .background(RoundedRectangle(cornerRadius:22).fill(problem ? Color(ink:"ffe7db"):.clear))
                .offset(x:58,y:382)
            HStack(spacing:16) {
                Button {state.inspect()} label:{
                    HStack(spacing:10) {
                        Image(systemName:"arrow.clockwise").font(.system(size:14,weight:.semibold))
                        Text("重新检测").font(.system(size:15,weight:.semibold,design:.rounded))
                    }.foregroundStyle(teal).frame(width:202,height:46)
                }.buttonStyle(QuietButton()).disabled(state.busy)
                Button {
                    if guide.downloading {state.cancelMetal()} else {state.guideAction()}
                } label:{
                    HStack(spacing:10) {
                        Image(systemName:guide.downloading ? "stop.circle" : (guide.issue == nil ? "checkmark.circle" : "arrow.down.circle.fill"))
                        Text(main)
                    }.font(.system(size:18,weight:.bold,design:.rounded)).foregroundStyle(cocoa).frame(width:370,height:46)
                }.buttonStyle(SoftButton(kind:.build)).disabled(guide.stopping || (state.busy && !guide.downloading))
            }.offset(x:58,y:436)
        }.frame(width:704,height:578,alignment:.topLeading)
    }
}


private enum ProjectSite:String,CaseIterable {
    case github="GitHub", redbook="小红书"

    var icon:String { self == .github ? "repository":"journal" }

    var url:URL {
        switch self {
        case .github: return URL(string:BuilderRelease.repository)!
        case .redbook: return URL(string:"https://xhslink.com/o/3VwQf1aEJ3h")!
        }
    }
}

private struct QuietButton:ButtonStyle {
    var tint=teal
    @State private var hovering=false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .foregroundStyle(hovering && enabled ? teal:tint)
            .background {
                Capsule().fill(teal.opacity(!enabled ? 0 : (configuration.isPressed ? 0.15 : (hovering ? 0.08 : 0))))
            }
            .contentShape(Rectangle())
            .opacity(enabled ? 1:0.55)
            .onHover {hovering=$0}
    }
}

private struct ProjectFooter:View {
    var body:some View {
        HStack(spacing:2) {
            HStack(spacing:5) {
                Art("signature").scaleEffect(0.82)
                Text("by Poshanka").font(.system(size:14,weight:.semibold,design:.rounded)).foregroundStyle(secondaryInk)
            }.accessibilityElement(children:.combine)
            Spacer()
            ForEach(ProjectSite.allCases,id:\.self) { site in
                Link(destination:site.url) {
                    HStack(spacing:6) {
                        Art(site.icon)
                        Text(site.rawValue).font(.system(size:13,weight:.semibold,design:.rounded))
                    }.frame(width:94,height:32)
                }.buttonStyle(QuietButton(tint:secondaryInk))
                    .accessibilityLabel(site == .github ? "打开 AnimalDuo 的 GitHub 仓库" : "打开 Poshanka 的小红书主页")
                    .help(site.url.absoluteString)
            }
        }.frame(width:588,height:32)
    }
}


private struct UpdatePanel:View {
    let result:UpdateResult
    let version:String
    let retry:()->Void
    let close:()->Void
    var install:(()->Void)?=nil
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:9) {
                if result == .checking {
                    ProgressView().controlSize(.small).frame(width:26,height:26)
                } else if case .failure=result { Art("warning") }
                else if case .installFailure=result { Art("warning") }
                else if case .new=result { Art("signature") }
                else { Art("ok") }
                Text(result.title).font(.system(size:17,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                Spacer()
                Button(action:close) {
                    Image(systemName:"xmark").font(.system(size:11,weight:.bold)).frame(width:25,height:25).foregroundStyle(cocoa)
                }.buttonStyle(SoftButton(kind:.clear)).accessibilityLabel("关闭更新提示")
            }
            Text("AnimalDuo 转译助手  ·  本机 v"+version)
                .font(.system(size:13,weight:.bold,design:.rounded)).foregroundStyle(teal)
            Text(verbatim:result.message).font(.system(size:14,weight:.medium,design:.rounded))
                .foregroundStyle(cocoa).lineLimit(5).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            if case .new(_,_,.some,_)=result {
                Text(install == nil ? "当前任务结束后即可更新。":"更新后会重新打开助手，需重新选择文件。游戏和存档会保留。")
                    .font(.system(size:13,weight:.medium,design:.rounded)).foregroundStyle(secondaryInk)
                    .fixedSize(horizontal:false,vertical:true)
            }
            if result != .checking {
                HStack(spacing:10) {
                    Link(destination:result.details) {
                        Label("查看发布页",systemImage:"arrow.up.right").font(.system(size:13,weight:.bold,design:.rounded))
                            .foregroundStyle(teal).frame(width:124,height:32)
                    }.buttonStyle(SoftButton(kind:.sea))
                    Spacer()
                    if case .new(_,_,.some,_)=result {
                        Button {install?()} label:{
                            Text("下载并更新").font(.system(size:13,weight:.bold,design:.rounded))
                                .foregroundStyle(cocoa).frame(width:126,height:32)
                        }.buttonStyle(SoftButton(kind:.build)).disabled(install==nil)
                    } else {
                        Button(action:retry) {
                            Text("重新检查").font(.system(size:13,weight:.bold,design:.rounded))
                                .foregroundStyle(cocoa).frame(width:104,height:32)
                        }.buttonStyle(SoftButton(kind:.clear))
                    }
                }
            }
        }.padding(20).frame(width:345,alignment:.leading)
            .background(Color(ink:"fff9e9").ignoresSafeArea())
    }
}

private struct UpdateBadge:View {
    @ObservedObject var state:Model
    @ObservedObject var checker:UpdateChecker
    private var installAction:(()->Void)? {
        if state.busy || state.updating {return nil}
        return {state.startUpgrade()}
    }
    @State private var hovering=false
    var body:some View {
        Button {checker.check()} label:{
            HStack(spacing:3) {
                if hovering {Text("检查更新")}
                else {
                    Text("v"+checker.version)
                    Image(systemName:"arrow.clockwise").font(.system(size:10,weight:.bold))
                }
            }.font(.system(size:11,weight:.heavy,design:.rounded)).foregroundStyle(teal)
                .lineLimit(1).minimumScaleFactor(0.8).frame(width:64,height:24)
                .background(Capsule().fill(Color(ink:hovering ? "fff2bb":"fff9e9").opacity(hovering ? 1:0.86)))
                .contentShape(Capsule())
        }.buttonStyle(.plain).onHover {hovering=$0}
            .accessibilityLabel("检查更新，当前版本 "+checker.version)
            .help("检查转译助手更新 ⌘U")
            .popover(isPresented:$checker.visible,arrowEdge:.bottom) {
                UpdatePanel(result:checker.result,version:checker.version,retry:checker.check,close:{checker.visible=false},
                            install:installAction)
            }
    }
}


private struct UpgradePanel:View {
    let step:UpgradeStep
    let cancel:()->Void
    var body:some View {
        VStack(spacing:18) {
            Art("parcel")
            Text("正在更新转译助手").font(.system(size:21,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
            Text(step.message).font(.system(size:15,weight:.medium,design:.rounded)).foregroundStyle(teal)
            if case .fetching(let percent?)=step,percent>0 {
                ProgressView(value:Double(percent),total:100).tint(teal).frame(width:364)
            } else {
                ProgressView().controlSize(.small)
            }
            if step.canCancel {
                Button(action:cancel) {
                    Text("取消下载").font(.system(size:14,weight:.bold,design:.rounded)).frame(width:120,height:34)
                }.buttonStyle(QuietButton()).keyboardShortcut(.cancelAction)
            }
        }.frame(width:588,height:316)
    }
}


private struct FileOptions:View {
    @ObservedObject var state:Model
    let close:()->Void

    private func row(_ kind:Int,_ icon:String,_ label:String,_ url:URL?,_ prompt:String)->some View {
        let value=url?.path ?? prompt
        return HStack(spacing:12) {
            Button {state.choose(kind)} label:{
                HStack(spacing:18) {
                    Art(icon)
                    VStack(alignment:.leading,spacing:5) {
                        Text(label).font(.system(size:17,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                        Text(verbatim:value).font(.system(size:14,weight:.medium,design:.rounded))
                            .foregroundStyle(url==nil ? secondaryInk:teal).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength:4)
                }.frame(maxWidth:.infinity,minHeight:68,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(value).accessibilityLabel("选择"+label+"，"+value)
            if url != nil {
                Button {
                    if kind==1 {state.key=nil} else {state.destination=nil}
                    state.reset()
                } label:{
                    Text("恢复默认").font(.system(size:13,weight:.semibold)).frame(width:76,height:32)
                }.buttonStyle(QuietButton(tint:secondaryInk)).accessibilityLabel("恢复默认"+label)
            }
            Button {state.choose(kind)} label:{
                Text(url==nil ? "选择":"更换").font(.system(size:14,weight:.bold,design:.rounded))
                    .foregroundStyle(teal).frame(width:82,height:34)
            }.buttonStyle(SoftButton(kind:.pick)).accessibilityLabel("选择"+label)
        }.frame(height:80)
    }

    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Text("文件设置").font(.system(size:21,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                Spacer()
                Button(action:close) {
                    Image(systemName:"xmark").font(.system(size:14,weight:.semibold)).frame(width:32,height:32)
                }.buttonStyle(QuietButton(tint:secondaryInk)).keyboardShortcut(.cancelAction).accessibilityLabel("关闭文件设置")
            }.frame(height:34)
            Text("设置会立即生效，切换平台时保留。").font(.system(size:14)).foregroundStyle(secondaryInk)
                .padding(.top,4).padding(.bottom,14)
            row(1,"key","本机密钥",state.key,"自动查找游戏文件夹中的 prod.keys")
            Rectangle().fill(Color(ink:"e9dfc9")).frame(height:1)
            row(2,"parcel","保存位置",state.destination,"与游戏文件夹相同")
            Spacer()
            Button(action:close) {
                Text("完成").font(.system(size:18,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                    .frame(width:588,height:44)
            }.buttonStyle(SoftButton(kind:.build)).keyboardShortcut(.defaultAction)
        }.frame(width:588,height:291)
    }
}

private struct GameFolder:View {
    @ObservedObject var state:Model
    @State private var hovering=false
    private var label:String {
        if state.drop {return "松开以选择文件夹"}
        guard let folder=state.game else {return "选择或拖入游戏文件夹"}
        return folder.lastPathComponent.isEmpty ? folder.path:folder.lastPathComponent
    }
    private var detail:String {
        if state.game == nil || state.drop {return "请把游戏本体和 3.0.3 更新放在同一个文件夹里"}
        let destination=state.destination?.lastPathComponent ?? "游戏文件夹"
        return "保存到 " + destination + "   ·   点击更换游戏文件夹"
    }
    var body:some View {
        let active=state.drop || hovering
        let area=RoundedRectangle(cornerRadius:24,style:.continuous)
        Button {state.choose(0)} label:{
            VStack(spacing:5) {
                Art("folder")
                Text(verbatim:label).font(.system(size:20,weight:.bold,design:.rounded))
                    .foregroundStyle(active ? teal:cocoa)
                Text(verbatim:detail).font(.system(size:14,weight:.medium,design:.rounded)).foregroundStyle(secondaryInk)
            }
            .lineLimit(1).truncationMode(.middle)
            .padding(.horizontal,24).frame(width:588,height:151)
            .background(area.fill(Color(ink:active ? "e9f7e6":"fffdf4")))
            .overlay(area.strokeBorder(Color(ink:active ? "36937c":"a6c9b2"),
                                        style:StrokeStyle(lineWidth:1.6,lineCap:.round,dash:[5,5])))
            .contentShape(area)
        }.buttonStyle(.plain).onHover {hovering=$0}
            .accessibilityLabel(state.game == nil ? label:"更换游戏文件夹，"+label)
            .help(state.game?.path ?? "点击选择，或拖入一个含本体和更新的文件夹")
    }
}

private struct BuildProgress:View {
    @ObservedObject var state:Model
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body:some View {
        VStack(spacing:0) {
            Art(state.checking ? "folder":"parcel")
            Text(state.checking ? "正在检查环境":"正在"+state.target.action)
                .font(.system(size:21,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
                .padding(.top,11)
            if let name=state.game?.lastPathComponent {
                Text(verbatim:name).font(.system(size:14,weight:.medium,design:.rounded))
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(secondaryInk).padding(.top,6)
            }
            Spacer().frame(height:26)
            HStack(alignment:.bottom,spacing:14) {
                Text(verbatim:state.message).font(.system(size:15,weight:.semibold,design:.rounded))
                    .foregroundStyle(teal).lineLimit(3).minimumScaleFactor(0.84).help(state.message)
                    .frame(maxWidth:.infinity,alignment:.leading)
                if state.fraction>0 {
                    Text("\(Int(state.fraction))%").font(.system(size:17,weight:.bold,design:.rounded))
                        .monospacedDigit().foregroundStyle(teal).fixedSize()
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            ZStack(alignment:.leading) {
                Capsule().fill(Color(ink:"d7eadb"))
                Capsule().fill(Color(ink:"38b092")).frame(width:500*state.fraction/100)
            }.frame(width:500,height:10).padding(.top,12)
                .animation(reduced ? nil:.easeOut(duration:0.26),value:state.fraction)
            TimelineView(.periodic(from:state.started,by:1)) { timeline in
                let seconds=max(0,Int(timeline.date.timeIntervalSince(state.started)))
                Text(String(format:"已用时  %02d:%02d",seconds/60,seconds%60))
                    .font(.system(size:14,weight:.medium,design:.rounded))
                    .monospacedDigit().foregroundStyle(secondaryInk)
            }.padding(.top,16)
        }.frame(width:500,height:316)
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
    private func shortcut(_ title:String,_ icon:String,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            HStack(spacing:7) {
                Image(systemName:icon).font(.system(size:14,weight:.medium))
                Text(title).font(.system(size:14,weight:.semibold,design:.rounded))
            }.frame(width:132,height:36)
        }.buttonStyle(QuietButton()).accessibilityLabel(title)
    }

    private var shortcuts:some View {
        HStack(spacing:13) {
            shortcut("文件设置","slider.horizontal.3") {state.editingFiles=true}
                .help("更改本机密钥与保存位置")
            Divider().frame(height:14)
            shortcut("检查环境","magnifyingglass") {state.run(false)}
                .help("检查转译组件、已选文件和保存位置")
            Divider().frame(height:14)
            shortcut("安装向导","wrench.and.screwdriver") {state.inspect()}
                .help("检查并安装转译组件，无需选择游戏文件")
        }.frame(width:588,height:36)
    }
    private var status:some View {
        let ready=state.passed && !state.failure
        let text=state.message.isEmpty ? state.target.hint:state.message
        let tone=state.failure ? rust : (ready ? moss:secondaryInk)
        return HStack(spacing:8) {
            if state.failure || ready {Art(state.failure ? "warning":"ok").scaleEffect(0.83)}
            Text(verbatim:text)
                .font(.system(size:state.message.isEmpty ? 13:14,weight:.medium,design:.rounded)).foregroundStyle(tone)
                .lineLimit(2).minimumScaleFactor(0.84).help(text)
        }.frame(width:568,height:44)
            .accessibilityElement(children:.combine)
    }

    private func primary(_ label:String,_ icon:String,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            HStack(spacing:10) {
                Art(icon)
                Text(label).font(.system(size:19,weight:.bold,design:.rounded))
            }.frame(width:588,height:46).foregroundStyle(cocoa)
        }.buttonStyle(SoftButton(kind:.build)).accessibilityLabel(label)
    }

    @ViewBuilder private func finished(_ result:URL)->some View {
        let reveal={NSWorkspace.shared.activateFileViewerSelecting([result])}
        VStack(spacing:6) {
            Art("parcel")
            Text(verbatim:result.lastPathComponent).font(.system(size:20,weight:.bold,design:.rounded)).foregroundStyle(cocoa)
            Text(verbatim:result.deletingLastPathComponent().path)
                .font(.system(size:14,weight:.medium,design:.rounded)).foregroundStyle(secondaryInk)
        }.lineLimit(1).truncationMode(.middle).frame(width:556,height:151).help(result.path).offset(x:74,y:181)
        HStack(spacing:13) {
            shortcut("返回转译","chevron.left") {state.reset()}
            Divider().frame(height:14)
            shortcut("重新生成","arrow.clockwise") {state.run(true)}
            if state.target == .mac {
                Divider().frame(height:14)
                shortcut("在访达中显示","folder",reveal)
            }
        }.frame(width:588,height:36).offset(x:58,y:344)
        if state.target == .mac {
            primary("打开游戏","ok") {state.openGame()}.offset(x:58,y:393)
        } else {
            primary("在访达中显示","ok",reveal).offset(x:58,y:393)
        }
    }

    var body:some View {
        ZStack(alignment:.topLeading) {
            Art("backdrop")
            UpdateBadge(state:state,checker:state.updates).disabled(state.updating).offset(x:319,y:54)
            if let step=state.upgrade {
                heading.disabled(true).offset(x:42,y:96)
                UpgradePanel(step:step,cancel:state.cancelUpgrade).offset(x:58,y:168)
            } else if state.guide.visible {
                GuidePanel(state:state)
            } else {
                heading.offset(x:42,y:96)
                if state.editingFiles {
                    FileOptions(state:state) {state.editingFiles=false}.offset(x:58,y:187)
                } else if state.busy {
                    BuildProgress(state:state).offset(x:102,y:168)
                } else {
                    if let result=state.result,!state.drop {
                        finished(result)
                    } else {
                        GameFolder(state:state).offset(x:58,y:181)
                        shortcuts.offset(x:58,y:344)
                        primary(state.target.action,"plane") {
                            if state.game==nil {state.choose(0,forBuild:true)}
                            if state.game != nil {state.run(true)}
                        }.keyboardShortcut(.defaultAction).offset(x:58,y:393)
                    }
                    status.offset(x:68,y:449)
                }
            }
            Rectangle().fill(Color(ink:"eae1cb")).frame(width:588,height:1).offset(x:58,y:496)
            ProjectFooter().offset(x:58,y:504)
        }

        .frame(width:704,height:578,alignment:.topLeading)
        .background(Color(ink:"fff9e9"))
        .dropDestination(for:URL.self) { urls,_ in
            guard !state.busy,!state.updating,!state.guide.visible,!state.editingFiles,urls.count==1,let url=urls.first,url.isFileURL,
                  (try? url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true else{return false}
            state.game=url;state.reset();return true
        } isTargeted:{state.drop=$0 && !state.busy && !state.updating && !state.guide.visible && !state.editingFiles}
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
    let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    win.title="AnimalDuo 转译助手 "+version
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
        let update=menu.addItem(withTitle:"检查更新…",action:#selector(checkUpdates),keyEquivalent:"u")
        update.target=self
        let guide=menu.addItem(withTitle:"安装向导…",action:#selector(showGuide),keyEquivalent:",")
        guide.target=self
        menu.addItem(.separator())
        menu.addItem(withTitle:"隐藏转译助手",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        menu.addItem(withTitle:"退出转译助手",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=bar
        win.center();win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    @objc func checkUpdates() {
        guard !model.updating else {return}
        panel?.makeKeyAndOrderFront(nil)
        model.updates.check()
    }
    @objc func showGuide() {if !model.updating {model.inspect()}}
    func applicationDidBecomeActive(_ notification:Notification) { model.recheckOnReturn() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if model.updating {return .terminateCancel}
        if model.busy {
            let alert=NSAlert()
            alert.messageText=model.guide.downloading ? "正在安装 Metal 工具链" : "正在处理本地文件"
            alert.informativeText=model.guide.downloading ? "等安装结束，或在安装向导中取消下载后再退出。" : "可以先最小化窗口，完成后再退出。"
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
