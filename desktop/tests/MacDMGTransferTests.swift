// Compile with Mac/Updates.swift and Mac/Upgrade.swift. Only the two transport
// responses are fixtures. Use the production verifier, installer and AppKit launch.
import AppKit
import Foundation

private final class DownloadFixture:URLProtocol,@unchecked Sendable {
    static var responses=[URL:Data]()
    static var signature:URL!
    static var mode="normal"
    static let lock=NSLock()
    static var history=[URL]()
    static func requests()->[URL] {lock.withLock{history}}
    static func start(_ name:String) {
        lock.withLock{mode=name;history=[]}
    }
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func stopLoading() {}
    override func startLoading() {
        let url=request.url!
        let scenario=Self.lock.withLock{Self.history.append(url);return Self.mode}
        guard var data=Self.responses[url] else {fatalError("Unexpected request, including any legacy ZIP")}
        let metadata=url==Self.signature
        if scenario=="invalid metadata" && metadata {data=Data("invalid".utf8)}
        let length=scenario=="oversize" && !metadata ? BuilderUpgrade.maxBytes+1:data.count
        let status=scenario=="missing signature" && metadata ? 404:200
        let response=HTTPURLResponse(url:url,statusCode:status,httpVersion:"HTTP/1.1",
                                     headerFields:["Content-Length":String(length)])!
        client!.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        if status==200 && length==data.count {
            if scenario=="cancel" && !metadata {return}
            if scenario=="interrupted" && !metadata {
                client!.urlProtocol(self,didLoad:data.prefix(1000))
            } else {
                let size=1<<20
                for i in stride(from:0,to:data.count,by:size) {
                    client!.urlProtocol(self,didLoad:data.subdata(in:i..<min(i+size,data.count)))
                }
            }
        }
        client!.urlProtocolDidFinishLoading(self)
    }
}

@main struct MacDMGTransferTests {
    @MainActor static func main() async throws {
        let args=CommandLine.arguments
        guard args.count==6 else {fatalError("Supply target version, DMG, detached signature, previous app and scratch folder.")}
        let version=args[1],tag="v"+version
        let image=URL(fileURLWithPath:args[2]),signature=URL(fileURLWithPath:args[3])
        let old=URL(fileURLWithPath:args[4],isDirectory:true)
        let scratch=URL(fileURLWithPath:args[5],isDirectory:true).appendingPathComponent(UUID().uuidString,isDirectory:true)
        let app=scratch.appendingPathComponent("Test Builder.app",isDirectory:true)
        let fm=FileManager.default
        try fm.createDirectory(at:scratch,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:scratch)}
        try fm.copyItem(at:old,to:app)
        let info=app.appendingPathComponent("Contents/Info.plist")
        let original=try Data(contentsOf:info)
        let download=BuilderRelease.image(tag:tag)!
        let metadata=BuilderRelease.signature(tag:tag)!
        precondition(download.lastPathComponent==image.lastPathComponent)
        precondition(metadata.lastPathComponent==signature.lastPathComponent)
        DownloadFixture.signature=metadata
        DownloadFixture.responses=[metadata:try Data(contentsOf:signature),download:try Data(contentsOf:image,options:.mappedIfSafe)]
        let job=try BuilderUpgrade(version:version,url:download,installed:app,transport:DownloadFixture.self)
        let feed:[String:Any]=["tag_name":tag,"draft":false,"prerelease":false,"assets":[
            ["name":image.lastPathComponent,"state":"uploaded","browser_download_url":download.absoluteString]]]
        guard case let .new(v,_,chosen?,_)=BuilderRelease.evaluate(try JSONSerialization.data(withJSONObject:feed),status:200,current:job.current),
             chosen==download,v==version else {fatalError("A release with just one DMG must support updates")}
        func clean() {
            let remaining=try! fm.contentsOfDirectory(atPath:scratch.path)
            precondition(remaining==[app.lastPathComponent])
        }
        for mode in ["missing signature","invalid metadata","oversize","interrupted","cancel"] {
            DownloadFixture.start(mode)
            let attempt=Task { try await job.run(progress:{_ in},ready:{fatalError("Unexpected install")}) }
            if mode=="cancel" {
                for _ in 0..<150 {
                    if DownloadFixture.requests().last==download {break}
                    try await Task.sleep(nanoseconds:20_000_000)
                }
                attempt.cancel()
            }
            do {try await attempt.value;fatalError("Accepted \(mode)")}
            catch {
                if mode=="cancel" {precondition(attempt.isCancelled)}
                else if mode=="missing signature" || mode=="invalid metadata" {
                    guard case UpgradeFailure.signature=error else {throw error}
                } else {guard case UpgradeFailure.network=error else {throw error}}
            }
            let expected=mode=="missing signature" || mode=="invalid metadata" ? [metadata]:[metadata,download]
            precondition(DownloadFixture.requests()==expected)
            precondition((try? Data(contentsOf:info))==original)
            clean()
            print("PASS",mode)
        }
        DownloadFixture.start("normal")
        try await job.run(progress:{_ in},ready:{})
        precondition(DownloadFixture.requests()==[metadata,download])
        clean()
        guard let live=NSRunningApplication.runningApplications(withBundleIdentifier:BuilderUpgrade.id).first(where:{
            $0.processIdentifier != getpid() && $0.bundleURL?.standardizedFileURL.path==app.standardizedFileURL.path
        }) else {fatalError("Reopened app not found")}
        let result=try PropertyListSerialization.propertyList(from:Data(contentsOf:info),format:nil) as! [String:Any]
        let passed=live.isFinishedLaunching && !live.isTerminated && result["CFBundleShortVersionString"] as? String==version
        _=live.terminate()
        for _ in 0..<80 {
            if live.isTerminated {break}
            try await Task.sleep(nanoseconds:100_000_000)
        }
        precondition(passed && live.isTerminated)
        print("PASS a single DMG, tag-hosted metadata, verified app exchange, real AppKit relaunch and cleanup.")
    }
}
