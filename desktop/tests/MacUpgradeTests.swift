// Run against a signed builder ZIP and an unpacked copy. No network access.
// Only the scratch app is replaced. A simulated launch failure must restore it.
import AppKit
import Foundation

@main struct UpgradeTests {
    static let files=FileManager.default
    static func stage(_ input:URL,_ output:URL) throws {
        try files.copyItem(at:input,to:output)
    }
    static func read(_ url:URL) throws ->[String:Any] {
        try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as! [String:Any]
    }
    @MainActor static func main() async throws {
        let args=CommandLine.arguments
        guard args.count==4 else {fatalError("Supply ZIP, unpacked app, and an external scratch directory.")}
        let zip=URL(fileURLWithPath:args[1])
        let signature=zip.appendingPathExtension("sig")
        let source=URL(fileURLWithPath:args[2])
        let scratch=URL(fileURLWithPath:args[3]).appendingPathComponent(UUID().uuidString,isDirectory:true)
        try files.createDirectory(at:scratch,withIntermediateDirectories:false)
        defer {try? files.removeItem(at:scratch)}
        let app=scratch.appendingPathComponent("Test Builder.app",isDirectory:true)
        try stage(source,app)
        let plist=app.appendingPathComponent("Contents/Info.plist")
        var props=try read(plist)
        let version=props["CFBundleShortVersionString"] as! String
        let link=BuilderRelease.archive(tag:"v"+version)!
        precondition((try? BuilderUpgrade(version:version,url:link,installed:app))==nil)
        props["CFBundleShortVersionString"]="0.0.1"
        let previous=try PropertyListSerialization.data(fromPropertyList:props,format:.binary,options:0)
        try previous.write(to:plist,options:.atomic)
        let wrong=URL(string:"https://example.org/"+link.lastPathComponent)!
        precondition((try? BuilderUpgrade(version:version,url:wrong,installed:app))==nil)
        let job=try BuilderUpgrade(version:version,url:link,installed:app)
        let work=try job.makeWorkspace()
        let data=work.appendingPathComponent("release.zip")
        let sig=work.appendingPathComponent("release.sig")
        try stage(zip,data)
        func reject() throws {
            do {_=try job.prepare(in:work);fatalError("Accepted a bad signature")}
            catch UpgradeFailure.signature {}
            precondition(!files.fileExists(atPath:work.appendingPathComponent("unpacked").path))
        }
        try reject()
        try Data(Data(repeating:0,count:64).base64EncodedString().utf8).write(to:sig)
        try reject()
        try files.removeItem(at:sig)
        try stage(signature,sig)
        let fd=try FileHandle(forWritingTo:data)
        try fd.write(contentsOf:Data("BAD".utf8));try fd.close()
        try reject()
        try files.removeItem(at:data)
        try stage(zip,data)
        let different=try BuilderUpgrade(version:"99.99.99",url:BuilderRelease.archive(tag:"v99.99.99")!,installed:app)
        do {_=try different.prepare(in:work);fatalError("Accepted a mismatched version")}
        catch UpgradeFailure.invalid {}
        try files.removeItem(at:work.appendingPathComponent("unpacked"))
        let next=try job.prepare(in:work)
        let verified=try read(next.appendingPathComponent("Contents/Info.plist"))
        precondition(verified["CFBundleShortVersionString"] as? String==version)
        try (previous+Data([0])).write(to:plist,options:.atomic)
        do {try await job.install(next) {_ in fatalError("Changed target was replaced")};fatalError()}
        catch UpgradeFailure.replaced {}
        try previous.write(to:plist,options:.atomic)
        var swapped=false
        do {
            try await job.install(next) { target in
                let live=try read(target.appendingPathComponent("Contents/Info.plist"))
                swapped=live["CFBundleShortVersionString"] as? String==version
                throw UpgradeFailure.launch
            }
            fatalError("Expected rollback on launch error")
        } catch UpgradeFailure.launch {}
        let restored=try Data(contentsOf:plist)
        precondition(swapped && restored==previous)
        try await job.install(next) { target in
            let result=try read(target.appendingPathComponent("Contents/Info.plist"))
            precondition(result["CFBundleShortVersionString"] as? String==version)
        }
        let old=try Data(contentsOf:next.appendingPathComponent("Contents/Info.plist"))
        precondition(old==previous)
        print("PASS same version, foreign URL, missing or bad signature, altered ZIP, wrong version, changed target, real atomic swap, simulated failed launch, rollback, successful swap")
    }
}

