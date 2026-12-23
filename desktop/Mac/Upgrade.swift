import AppKit
import CryptoKit
import Darwin
import Foundation

enum UpgradeFailure: Error, LocalizedError {
    case unavailable, network, signature, invalid, replaced, launch, recovery(String)
    var errorDescription:String? {
        switch self {
        case .unavailable: return "无法在此位置更新。请将助手移到可写的本机文件夹，确认磁盘空间充足后再试。"
        case .network: return "下载中断或发布包不完整。请稍后重试，或打开发布页查看。"
        case .signature: return "缺少有效的发布签名，已停止更新。请在发布页查看 Mac 版说明。"
        case .invalid: return "安装包不完整、版本不匹配或不支持本机系统，已停止更新。"
        case .replaced: return "助手位置或版本已变化，请重新打开助手后检查更新。"
        case .launch: return "新版未能正常启动，已恢复原版。"
        case .recovery(let location): return "无法自动恢复，请在访达中检查备份。\n"+location
        }
    }
}

enum UpgradeStep:Equatable {
    case fetching(Int?), verifying, replacing
    var canCancel:Bool { if case .fetching=self {return true}; return false }
    var message:String {
        switch self {
        case .fetching(nil):return "正在获取发布签名…"
        case .fetching(let n?):return n>0 ? "正在下载更新  \(n)%":"正在下载更新…"
        case .verifying:return "正在验证签名、应用和版本…"
        case .replacing:return "正在替换并重新打开转译助手…"
        }
    }
}

// URLSession calls the delegate on one serial queue. A separate session is
// used for each file, and no request inherits cookies or GitHub credentials.
private final class ReleaseTransfer:NSObject, URLSessionDataDelegate, @unchecked Sendable {
    let limit:Int
    let progress:@Sendable (Int)->Void
    let source:URL
    let destination:URL
    private var output:FileHandle?
    private var bytes=0
    private var lastPercent=0
    private var expected:Int64 = -1
    private var continuation:CheckedContinuation<Void,Error>?
    private var invalid=false

    init(_ url:URL,to:URL,limit:Int,progress:@escaping @Sendable (Int)->Void) {
        self.source=url; self.destination=to; self.limit=limit; self.progress=progress
    }
    static func allowed(_ url:URL?,source:URL)->Bool {
        guard let url,url.scheme=="https",url.user==nil,url.password==nil,url.port==nil else {return false}
        return url==source || ["release-assets.githubusercontent.com","objects.githubusercontent.com","github-releases.githubusercontent.com"].contains(url.host ?? "")
    }
    func fetch() async throws {
        try Task.checkCancellation()
        let config=URLSessionConfiguration.ephemeral
        config.urlCache=nil; config.httpCookieStorage=nil; config.urlCredentialStorage=nil
        config.timeoutIntervalForRequest=25; config.timeoutIntervalForResource=360
        let session=URLSession(configuration:config,delegate:self,delegateQueue:nil)
        defer {session.invalidateAndCancel();try? output?.close()}
        try Data().write(to:destination,options:.withoutOverwriting)
        output=try FileHandle(forWritingTo:destination)
        var request=URLRequest(url:source,cachePolicy:.reloadIgnoringLocalCacheData)
        request.setValue("AnimalDuo-Builder",forHTTPHeaderField:"User-Agent")
        let task=session.dataTask(with:request)
        try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation { cont in
                continuation=cont
                task.resume()
            }
        },onCancel:{task.cancel()})
        try Task.checkCancellation()
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void) {
        completionHandler(Self.allowed(request.url,source:source) ? request:nil)
    }
    func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive response:URLResponse,
                    completionHandler:@escaping (URLSession.ResponseDisposition)->Void) {
        expected=response.expectedContentLength
        guard let http=response as? HTTPURLResponse,http.statusCode==200,
              Self.allowed(http.url,source:source),expected<=limit,bytes==0 else {
            invalid=true;completionHandler(.cancel);return
        }
        completionHandler(.allow)
    }
    func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive data:Data) {
        guard !invalid,bytes+data.count<=limit,let output else {invalid=true; dataTask.cancel();return}
        do {try output.write(contentsOf:data)} catch {invalid=true;dataTask.cancel();return}
        bytes+=data.count
        guard expected>0 else {return}
        let percent=min(100,bytes*100/Int(expected))
        if percent>lastPercent {lastPercent=percent; progress(percent)}
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError error:Error?) {
        if invalid || error != nil || bytes==0 || (expected>=0 && expected != bytes) {
            continuation?.resume(throwing:UpgradeFailure.network)
        } else {continuation?.resume()}
        continuation=nil
    }
}

struct BuilderUpgrade {
    static let id="local.animalduo.standalone-builder"
    static let executable="AnimalDuoHelper"
    static let appName="AnimalDuo 转译助手.app"
    static let maxBytes=150_000_000
    typealias ProgressSink = @Sendable (UpgradeStep) -> Void
    let version:String
    let url:URL
    let current:String
    let installed:URL
    let publicKey:Curve25519.Signing.PublicKey
    private let folderID:Data

    private static func identity(_ app:URL) throws -> Data {
        let info=app.appendingPathComponent("Contents/Info.plist")
        let meta=try FileManager.default.attributesOfItem(atPath:app.path)
        guard meta[.type] as? FileAttributeType == .typeDirectory,let inode=meta[.systemFileNumber] as? NSNumber else {
            throw UpgradeFailure.replaced
        }
        return Data(inode.stringValue.utf8)+Data(SHA256.hash(data:try Data(contentsOf:info)))
    }
    init(version:String,url:URL,installed:URL=Bundle.main.bundleURL) throws {
        let target=installed.standardizedFileURL
        guard target.pathExtension=="app",!target.path.contains("/AppTranslocation/"),
              target.resolvingSymlinksInPath().path==target.path,
              FileManager.default.isWritableFile(atPath:target.deletingLastPathComponent().path) else {throw UpgradeFailure.unavailable}
        let props=try Self.properties(target)
        guard let current=props["CFBundleShortVersionString"] as? String,
              let local=BuilderRelease.numbers(current),let next=BuilderRelease.numbers(version),
              local.lexicographicallyPrecedes(next),!version.hasPrefix("v"),
              url==BuilderRelease.archive(tag:"v"+version) || url==BuilderRelease.archive(tag:version),
              let pin=props["AnimalDuoUpdateKey"] as? String,let bytes=Data(base64Encoded:pin),
              let key=try? Curve25519.Signing.PublicKey(rawRepresentation:bytes) else {throw UpgradeFailure.invalid}
        self.current=current;self.version=version; self.url=url;self.installed=target;publicKey=key
        folderID=try Self.identity(target)
    }
    private static func properties(_ app:URL) throws ->[String:Any] {
        let data=try Data(contentsOf:app.appendingPathComponent("Contents/Info.plist"))
        guard let properties=try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
              properties["CFBundleIdentifier"] as? String==id,properties["CFBundleExecutable"] as? String==executable,
              properties["CFBundlePackageType"] as? String=="APPL" else {throw UpgradeFailure.invalid}
        return properties
    }

    func makeWorkspace() throws ->URL {
        let work=installed.deletingLastPathComponent().appendingPathComponent(".AnimalDuo-Update-"+UUID().uuidString,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:work,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        } catch {throw UpgradeFailure.unavailable}
        return work
    }

    func download(to work:URL, progress:@escaping ProgressSink) async throws {
        let signature=work.appendingPathComponent("release.sig")
        do {
            try await ReleaseTransfer(url.appendingPathExtension("sig"),to:signature,limit:256,progress:{_ in}).fetch()
        } catch {throw UpgradeFailure.signature}
        guard Self.readSignature(signature) != nil else {throw UpgradeFailure.signature}
        progress(.fetching(0))
        try await ReleaseTransfer(url,to:work.appendingPathComponent("release.zip"),limit:Self.maxBytes,
                                  progress:{progress(.fetching($0))}).fetch()
    }
    private static func readSignature(_ url:URL)->Data? {
        guard let encoded=try? String(contentsOf:url,encoding:.utf8),
              let signature=Data(base64Encoded:encoded.trimmingCharacters(in:.whitespacesAndNewlines)),
              signature.count==64 else {return nil}
        return signature
    }

    // Check the signed bytes before invoking any archive parser. Extraction uses
    // only the currently running builder's isolated interpreter and trusted tool.
    func prepare(in work:URL) throws ->URL {
        let archive=work.appendingPathComponent("release.zip")
        let unpacked=work.appendingPathComponent("unpacked",isDirectory:true)
        let bundle=unpacked.appendingPathComponent(Self.appName,isDirectory:true)
        let zip=try Data(contentsOf:archive,options:.mappedIfSafe)
        guard zip.count<=Self.maxBytes,let sig=Self.readSignature(work.appendingPathComponent("release.sig")),
              publicKey.isValidSignature(sig,for:zip) else {throw UpgradeFailure.signature}
        let digest=SHA256.hash(data:zip).map{String(format:"%02x",$0)}.joined()
        try FileManager.default.createDirectory(at:unpacked,withIntermediateDirectories:false)
        let tools=installed.appendingPathComponent("Contents/Resources/tools")
        try Self.tool(tools.appendingPathComponent("runtime/bin/python3"),
                      ["-I","-B",tools.appendingPathComponent("unpack_update.py").path,archive.path,unpacked.path,digest])
        let props=try Self.properties(bundle)
        guard props["CFBundleShortVersionString"] as? String==version,
              props["AnimalDuoUpdateKey"] as? String==publicKey.rawRepresentation.base64EncodedString(),
              let minimum=props["LSMinimumSystemVersion"] as? String,let parts=BuilderRelease.numbers(minimum),
              ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion:parts[0],minorVersion:parts[1],patchVersion:parts[2])),
              FileManager.default.isExecutableFile(atPath:bundle.appendingPathComponent("Contents/MacOS/"+Self.executable).path)
        else {throw UpgradeFailure.invalid}
        try Self.tool(URL(fileURLWithPath:"/usr/bin/codesign"),["--verify","--deep","--strict",bundle.path])
        return bundle
    }

    private static func tool(_ executable:URL,_ arguments:[String]) throws {
        let process=Process()
        process.executableURL=executable;process.arguments=arguments
        process.environment=["PATH":"/usr/bin:/bin:/usr/sbin:/sbin","LANG":"en_US.UTF-8"]
        process.standardOutput=FileHandle.nullDevice;process.standardError=FileHandle.nullDevice
        try process.run();process.waitUntilExit()
        guard process.terminationStatus==0 else {throw UpgradeFailure.invalid}
    }

    // Exchange two sibling-volume directories in one operation. The old app
    // remains at the staging path until Launch Services confirms startup.
    private func swap(_ other:URL) throws {
        guard renamex_np(installed.path,other.path,UInt32(RENAME_SWAP))==0 else {throw UpgradeFailure.unavailable}
    }

    @MainActor func install(_ prepared:URL,launch:(URL) async throws ->Void) async throws {
        guard try Self.identity(installed)==folderID else {throw UpgradeFailure.replaced}
        let replacementID=try Self.identity(prepared)
        try swap(prepared)
        do {
            try await launch(installed)
        } catch {
            do {
                guard try Self.identity(installed)==replacementID,try Self.identity(prepared)==folderID else {throw UpgradeFailure.replaced}
                try swap(prepared)
            } catch {throw UpgradeFailure.recovery(prepared.path)}
            throw UpgradeFailure.launch
        }
    }

    @MainActor static func reopen(_ app:URL) async throws {
        let config=NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance=true
        let instance=try await NSWorkspace.shared.openApplication(at:app,configuration:config)
        guard instance.processIdentifier != getpid(),instance.bundleIdentifier==id,
              instance.bundleURL?.standardizedFileURL.path==app.standardizedFileURL.path else {throw UpgradeFailure.launch}
        for _ in 0..<150 {
            if instance.isTerminated {throw UpgradeFailure.launch}
            if instance.isFinishedLaunching {return}
            try await Task.sleep(nanoseconds:100_000_000)
        }
        throw UpgradeFailure.launch
    }

    @MainActor func run(progress:@escaping ProgressSink,ready:()->Void) async throws {
        let work=try makeWorkspace()
        var cleanup=true
        defer {if cleanup {try? FileManager.default.removeItem(at:work)}}
        do {
            try await download(to:work,progress:progress)
            try Task.checkCancellation()
            ready()
            let prepared=try await Task.detached(priority:.userInitiated) {try self.prepare(in:work)}.value
            try Task.checkCancellation()
            progress(.replacing)
            try await install(prepared,launch:Self.reopen)
        } catch UpgradeFailure.recovery(let path) {
            cleanup=false
            throw UpgradeFailure.recovery(path)
        }
    }
}

