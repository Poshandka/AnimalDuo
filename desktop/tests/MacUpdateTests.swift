// Compile alongside Mac/Updates.swift. The public network check is opt-in.
import Foundation

@main struct UpdateTests {
    static func main() async {
        let repo="https://github.com/Poshandka/AnimalDuo"
        func decode(_ tag:String="v1.4.4",local:String="1.4.3",draft:Bool=false,beta:Bool=false,asset:String?=nil,name:String?=nil,status:Int=200,uploaded:Bool=true)->UpdateResult {
            let bare=tag.hasPrefix("v") ? String(tag.dropFirst()):tag
            let file=name ?? "AnimalDuo-Builder-\(bare)-macOS-arm64.dmg"
            let url=asset ?? "\(repo)/releases/download/\(tag)/\(file)"
            let fields:[String:Any]=["tag_name":tag,"prerelease":beta,"draft":draft,"assets":[["name":file,"browser_download_url":url,"state":uploaded ? "uploaded":"new"]],"body":"## Test\nhttps://invalid.test/ignored\n- **可用的版本更新说明**"]
            let data=try! JSONSerialization.data(withJSONObject:fields)
            return BuilderRelease.evaluate(data,status:status,current:local)
        }
        var count=0
        func expect(_ value:Bool){precondition(value); count+=1}
        func fails(_ state:UpdateResult)->Bool {if case .failure=state {return true};return false}
        func noDownload(_ state:UpdateResult)->Bool {if case .new(_,_,nil,_)=state {return true};return false}
        func canDownload(_ state:UpdateResult)->Bool {if case .new(_,_,.some,_)=state {return true};return false}
        let known=decode()
        if case .new(let version,let page,let link,let excerpt)=known {
            expect(version=="1.4.4")
            expect(page.absoluteString=="https://github.com/Poshandka/AnimalDuo/releases/tag/v1.4.4")
            expect(link?.absoluteString=="https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-macOS-arm64.dmg")
            expect(excerpt=="可用的版本更新说明")
        } else {fatalError("New release missing")}
        expect(BuilderRelease.signature(tag:"v1.4.4")?.absoluteString=="https://raw.githubusercontent.com/Poshandka/AnimalDuo/refs/tags/v1.4.4/desktop/Mac/updates/AnimalDuo-Builder-1.4.4-macOS-arm64.dmg.sig")
        expect(BuilderRelease.signature(tag:"v1.4.4/../../main")==nil)
        expect(noDownload(decode(name:"AnimalDuo-Builder-1.4.4-macOS-arm64.zip")))
        expect(noDownload(decode(name:"AnimalDuo-Builder-1.4.4-macOS-arm64.dmg.sig")))
        expect(canDownload(decode("v1.4.10")))
        expect(canDownload(decode("1.10")))
        expect(canDownload(decode("2.0")))
        if case .ahead=decode("v1.4.2"){count+=1}else{fatalError("bad downgrade decision")}
        if case .current=decode("v1.4.3"){count+=1}else{fatalError("same version")}
        if case .current=decode("v1.4",local:"1.4.0"){count+=1}else{fatalError("short version")}
        for tag in ["v1.2.3-rc1","nightly","v1../..","v1..4","1.4.5.6","1.4.5?host","v2.0/xx","", "vv1.2"] {expect(fails(decode(tag)))}
        expect(fails(decode(draft:true)))
        expect(fails(decode(beta:true)))
        for code in [403,429,404,500,301] {expect(fails(decode(status:code)))}
        expect(fails(BuilderRelease.evaluate(Data("invalid".utf8),status:200,current:"1.4.3")))
        expect(noDownload(decode(asset:"https://example.org/test.dmg")))
        expect(noDownload(decode(name:"AnimalDuo-Builder-1.4.4-Windows-x64-Preview.zip")))
        expect(noDownload(decode(uploaded:false)))
        let root=BuilderRelease.releases.absoluteString+"/tag/"
        for path in ["https://example.org/Poshandka/AnimalDuo/releases/tag/v1.8",root+"beta",root+"v1.4.4-rc",root+"v1.5.0/?bad=1"] {
            expect(BuilderRelease.redirected(URL(string:path),status:200,current:"1.4.3")==nil)
        }
        expect(BuilderRelease.redirected(URL(string:root+"v1.4.3"),status:503,current:"1.4.3")==nil)
        if case .ahead=BuilderRelease.redirected(URL(string:root+"v1.4.2"),status:200,current:"1.4.3"){count+=1}else{fatalError("fallback downgrade")}
        if case .current=BuilderRelease.redirected(URL(string:root+"v1.4.3"),status:200,current:"1.4.3"){count+=1}else{fatalError("fallback equal")}
        if case .new(_,_,let image?,_)=BuilderRelease.redirected(URL(string:root+"v1.5.2"),status:200,current:"1.4.3"){
            expect(image.absoluteString==repo+"/releases/download/v1.5.2/AnimalDuo-Builder-1.5.2-macOS-arm64.dmg")
        }else{fatalError("fallback new")}
        print("Update policy checks passed",count)
        if CommandLine.arguments.contains("--live") {
            let result=await BuilderRelease.latest(current:"1.4.3")
            print("Live",result.title,result.details.absoluteString,result.message.prefix(105))
            if fails(result){exit(2)}
        }
    }
}
