import AppKit
import UniformTypeIdentifiers

/// Only stable codes emitted by the packaged preflight can enable installation.
enum SetupIssue:String {
    case xcode, select, firstLaunch, upgrade, iosSDK, tools, system, macOS, metal, metalBuild, font, sign

    var component:String {
        switch self {
        case .metal, .metalBuild: return "metal"
        case .font: return "font"
        default: return "xcode"
        }
    }
    var summary:String {
        switch self {
        case .xcode: return "还没有安装完整的 Xcode"
        case .select: return "当前开发工具路径不可用"
        case .firstLaunch: return "需完成初始化或确认许可"
        case .upgrade: return "请更新 Xcode 和 macOS SDK"
        case .iosSDK: return "需要 iOS 平台支持"
        case .tools: return "编译工具不完整"
        case .system: return "系统工具不可用"
        case .macOS: return "系统版本过低"
        case .sign: return "请检查编译器和保存位置"
        case .metal: return "缺少编译组件"
        case .metalBuild: return "试编译未通过"
        case .font: return "请选择支持中文的 TrueType 字体"
        }
    }
    var action:String {
        switch self {
        case .xcode, .select, .tools, .upgrade: return "前往 App Store"
        case .firstLaunch, .iosSDK, .sign: return "打开 Xcode"
        case .system, .macOS: return "打开软件更新"
        case .metal, .metalBuild: return "下载并安装 Metal"
        case .font: return "选择本机字体"
        }
    }
}

struct GuideState {
    var visible = false
    var ready = [String:String]()
    var issue:SetupIssue?
    var application:URL?
    var onReturn = false
    var downloading = false
    var stopping = false
    var percent:Int?
    var notice = ""

    mutating func consume(_ row:[String:Any]) {
        if row["stage"] as? String == "developer",
           let path=row["application"] as? String, path.hasPrefix("/"), path.hasSuffix(".app") {
            application=URL(fileURLWithPath:path,isDirectory:true)
        } else if row["stage"] as? String == "dependency",
                  let component=row["component"] as? String, let detail=row["detail"] as? String {
            ready[component]=detail
        } else if row["stage"] as? String == "failed", let key=row["issue"] as? String,
                  let failure=SetupIssue(rawValue:key) {
            issue=failure
            visible=true
        }
    }

    // Xcode can emit progress with CR instead of LF, or emit no percentages.
    // Only show a numeric value when supplied by the downloader.
    private static let percentPattern = try! NSRegularExpression(pattern:#"(?<![0-9.,])\d{1,3}(?:[.,]\d+)?\s*%"#)
    static func progress(_ text:String)->Int? {
        let scope=NSRange(text.startIndex...,in:text)
        guard let match=percentPattern.matches(in:text,range:scope).last,let r=Range(match.range,in:text),
              let value=Int(text[r].prefix(while: { $0.isNumber })), value<=100 else {return nil}
        return value
    }
}

extension Model {
    func inspect(_ notice:String="") {
        guard !busy else {return}
        run(false,guideOnly:true,notice:notice)
    }

    func leaveGuide() {
        guard !busy else {return}
        guide.visible=false
        guide.onReturn=false
    }

    func chooseComponent(font:Bool) {
        guard !busy else {return}
        let picker=NSOpenPanel()
        picker.canChooseDirectories=false
        picker.canChooseFiles=true
        picker.allowsMultipleSelection=false
        picker.treatsFilePackagesAsDirectories=false
        picker.title=font ? "选择支持中文的 TrueType 字体" : "选择已安装的 Xcode"
        picker.prompt="选择并检测"
        picker.message=font ? "请选择本机 TTF 或 TTC 文件。助手会检查字体能否用于打包。"
                            : "仅为本次转译助手会话选择 Xcode，不会修改系统默认设置。"
        picker.directoryURL=URL(fileURLWithPath:font ? "/System/Library/Fonts/Supplemental" : "/Applications")
        picker.allowedContentTypes=font ? ["ttf","ttc"].compactMap{ UTType(filenameExtension:$0) } : [.application]
        guard picker.runModal() == .OK, let url=picker.url else {return}
        if font {fontURL=url} else {xcodeURL=url}
        inspect()
    }

    private func openTool(_ app:URL?) {
        guard let app else {
            guide.notice="找不到应用。请重新检测，或选择本机已安装的版本。"
            return
        }
        guide.onReturn=true
        NSWorkspace.shared.openApplication(at:app,configuration:NSWorkspace.OpenConfiguration()) { _, error in
            if error != nil {
                DispatchQueue.main.async {
                    self.guide.onReturn=false
                    self.guide.notice="无法打开应用，请检查安装位置或选择其他版本。"
                }
            }
        }
    }

    func openXcode() { openTool(guide.application) }

    func openFontBook() {
        fontURL=nil
        openTool(NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.FontBook"))
    }

    func guideAction() {
        guard !busy,guide.visible else {return}
        guide.notice=""
        switch guide.issue {
        case .xcode, .select, .tools, .upgrade:
            xcodeURL=nil
            guide.onReturn=NSWorkspace.shared.open(URL(string:"macappstore://itunes.apple.com/app/id497799835")!)
                || NSWorkspace.shared.open(URL(string:"https://apps.apple.com/app/xcode/id497799835")!)
            if !guide.onReturn {guide.notice="请在 App Store 中搜索 Xcode，安装完成后重新检测。"}
        case .firstLaunch, .iosSDK, .sign: openXcode()
        case .system, .macOS:
            guide.onReturn=NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Software-Update-Settings.extension")!)
            if !guide.onReturn {guide.notice="请在「系统设置 → 通用 → 软件更新」中检查更新。"}
        case .font: chooseComponent(font:true)
        case .metal, .metalBuild: installMetal()
        case nil: leaveGuide()
        }
    }

    func recheckOnReturn() {
        guard guide.visible,guide.onReturn,!busy else {return}
        guide.onReturn=false
        inspect()
    }

    func cancelMetal() {
        guard guide.downloading,!guide.stopping,let task=downloadTask,task.isRunning else {return}
        guide.stopping=true
        task.terminate()
    }

    static func metalDownload(for app:URL) -> Process {
        let task=Process()
        task.executableURL=URL(fileURLWithPath:"/usr/bin/xcodebuild")
        task.arguments=["-downloadComponent","metalToolchain"]
        var env=ProcessInfo.processInfo.environment.filter { key,_ in
            ["HOME","USER","LOGNAME","TMPDIR","LANG","CFFIXED_USER_HOME"].contains(key)
        }
        env["PATH"]="/usr/bin:/bin:/usr/sbin:/sbin"
        env["DEVELOPER_DIR"]=app.appendingPathComponent("Contents/Developer").path
        task.environment=env
        task.standardInput=FileHandle.nullDevice
        return task
    }

    private func installMetal() {
        guard !busy,guide.issue?.component=="metal",let app=guide.application else {return}
        runDownload(Self.metalDownload(for:app))
    }

    func runDownload(_ task:Process) {
        guard !busy,guide.visible,guide.issue?.component=="metal" else {return}
        let pipe=Pipe()
        task.standardOutput=pipe
        task.standardError=pipe
        do {try task.run()} catch {
            guide.notice="下载未能启动。请打开 Xcode，在「设置 → 组件」中安装 Metal 工具链。"
            return
        }
        downloadTask=task
        busy=true
        guide.onReturn=false
        guide.downloading=true
        guide.percent=nil
        window?.standardWindowButton(.closeButton)?.isEnabled=false
        DispatchQueue.global(qos:.utility).async {
            var tail=""
            while true {
                let bytes=pipe.fileHandleForReading.availableData
                if bytes.isEmpty {break}
                tail=String((tail+String(decoding:bytes,as:UTF8.self)).suffix(512))
                if let progress=GuideState.progress(tail) {
                    DispatchQueue.main.async {self.guide.percent=progress}
                }
            }
            task.waitUntilExit()
            DispatchQueue.main.async {
                let cancelled=self.guide.stopping
                self.downloadTask=nil
                self.busy=false
                self.window?.standardWindowButton(.closeButton)?.isEnabled=true
                // Success means that the real shader probes pass, not just exit 0.
                let notice=cancelled ? "已停止下载。可以重试，或在 Xcode 的「设置 → 组件」中安装。" :
                    (task.terminationStatus==0 ? "" : "下载未完成。请检查网络和可用空间，或在 Xcode 的「设置 → 组件」中安装。")
                self.inspect(notice)
            }
        }
    }
}

