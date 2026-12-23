import Foundation
import Combine

/// The only update source is the public AnimalDuo release feed. All links
/// are constructed locally from a validated numeric release tag.
struct BuilderRelease: Decodable {
    static let repository="https://github.com/Poshandka/AnimalDuo"
    static let releases=URL(string:repository+"/releases")!
    static let endpoint=URL(string:"https://api.github.com/repos/Poshandka/AnimalDuo/releases/latest")!
    struct Asset:Decodable {
        let name:String
        let browser_download_url:String
        let state:String
    }
    let tag_name:String
    let draft:Bool
    let prerelease:Bool
    let assets:[Asset]
    let body:String?

    static func numbers(_ version:String)->[Int]? {
        let bare=version.hasPrefix("v") ? String(version.dropFirst()) : version
        let parts=bare.split(separator:".",omittingEmptySubsequences:false)
        guard (2...3).contains(parts.count),parts.allSatisfy({!$0.isEmpty && $0.count<=9 && $0.utf8.allSatisfy{(48...57).contains($0)}}) else {return nil}
        let values=parts.compactMap{Int($0)}
        return values.count == 2 ? values+[0] : values
    }

    static func image(tag:String)->URL? {
        guard numbers(tag) != nil else {return nil}
        let version=tag.hasPrefix("v") ? String(tag.dropFirst()):tag
        return URL(string:repository+"/releases/download/\(tag)/AnimalDuo-Builder-\(version)-macOS-arm64.dmg")
    }

    // Pin the signature to the same immutable version path as the release.
    // It belongs in the tagged source tree, never in the list of release assets.
    static func signature(tag:String)->URL? {
        guard let file=image(tag:tag)?.lastPathComponent else {return nil}
        return URL(string:"https://raw.githubusercontent.com/Poshandka/AnimalDuo/refs/tags/\(tag)/desktop/Mac/updates/\(file).sig")
    }

    var excerpt:String {
        let lines=(body ?? "").prefix(6000).split(whereSeparator:\.isNewline)
        for line in lines {
            var text=String(line).trimmingCharacters(in:.whitespaces)
            if text.hasPrefix("#") || text.hasPrefix("|") || text.contains("://") || text.hasPrefix("<") {continue}
            text=text.replacingOccurrences(of:"**",with:"").replacingOccurrences(of:"\u{60}",with:"")
            if text.hasPrefix("- ") {text=String(text.dropFirst(2))}
            if text.count>=8 {return String(text.prefix(115))+(text.count>115 ? "…" : "")}
        }
        return ""
    }

    static func evaluate(_ data:Data, status:Int, current:String)->UpdateResult {
        switch status {
        case 403,429: return .failure("GitHub 暂时限制了请求。请稍后再试，或前往发布页查看。")
        case 404: return .failure("未找到公开的正式版本，请前往发布页查看。")
        case 200: break
        default: return .failure("GitHub 暂时不可用，请稍后再试。")
        }
        guard data.count<=1_048_576,
              let release=try? JSONDecoder().decode(Self.self,from:data),
              !release.draft,!release.prerelease,
              let remote=numbers(release.tag_name),let local=numbers(current) else {
            return .failure("无法确认正式版本信息，请前往发布页查看。")
        }
        let tag=release.tag_name
        let version=tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let page=URL(string:repository+"/releases/tag/"+tag)!
        if local==remote {return .current(version,page)}
        if remote.lexicographicallyPrecedes(local) {return .ahead(version,page)}
        guard let download=image(tag:tag) else {return .failure("发布版本无效。")}
        let hasMac=release.assets.contains{$0.state=="uploaded" && $0.name==download.lastPathComponent && $0.browser_download_url==download.absoluteString}
        return .new(version,page,hasMac ? download:nil,release.excerpt)
    }

    // Shared networks can exhaust GitHub's anonymous API quota. Resolve the
    // public latest-release redirect without fetching a page or any binaries.
    static func redirected(_ url:URL?,status:Int,current:String)->UpdateResult? {
        let prefix=releases.absoluteString+"/tag/"
        guard status==200,let url,url.absoluteString.hasPrefix(prefix),
              let local=numbers(current) else{return nil}
        let tag=String(url.absoluteString.dropFirst(prefix.count))
        guard let remote=numbers(tag) else{return nil}
        let version=tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        if local==remote {return .current(version,url)}
        if remote.lexicographicallyPrecedes(local) {return .ahead(version,url)}
        // The installer requests a valid detached signature from the matching source tag before downloading the DMG.
        return .new(version,url,image(tag:tag),"")
    }

    static func latest(current:String) async -> UpdateResult {
        let config=URLSessionConfiguration.ephemeral
        config.httpCookieStorage=nil
        config.urlCredentialStorage=nil
        config.urlCache=nil
        config.timeoutIntervalForRequest=7
        config.timeoutIntervalForResource=11
        let session=URLSession(configuration:config)
        defer {session.invalidateAndCancel()}
        var request=URLRequest(url:endpoint,cachePolicy:.reloadIgnoringLocalCacheData)
        request.setValue("AnimalDuo-Builder",forHTTPHeaderField:"User-Agent")
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        var problem=UpdateResult.failure("暂时连不上 GitHub。请检查网络后重试，仍可继续本地转译。")
        if let (data,response)=try? await session.data(for:request),
           let http=response as? HTTPURLResponse,http.url==endpoint {
            let answer=evaluate(data,status:http.statusCode,current:current)
            if case .failure=answer {
                if http.statusCode==200 {return answer}
                problem=answer
            } else {return answer}
        }
        var fallback=URLRequest(url:releases.appendingPathComponent("latest"),cachePolicy:.reloadIgnoringLocalCacheData)
        fallback.httpMethod="HEAD"
        fallback.setValue("AnimalDuo-Builder",forHTTPHeaderField:"User-Agent")
        if let (_,response)=try? await session.data(for:fallback),
           let http=response as? HTTPURLResponse,
           let result=redirected(http.url,status:http.statusCode,current:current) {return result}
        return problem
    }
}

enum UpdateResult:Equatable {
    case checking
    case failure(String)
    case installFailure(String,URL)
    case current(String,URL)
    case ahead(String,URL)
    case new(String,URL,URL?,String)

    var title:String {
        switch self {
        case .checking: return "正在检查更新…"
        case .failure: return "暂时无法检查更新"
        case .installFailure: return "更新未完成"
        case .current: return "已是最新正式版"
        case .ahead: return "本机版本高于公开版"
        case let .new(version,_,_,_): return "发现新版 v"+version
        }
    }
    var message:String {
        switch self {
        case .checking: return "正在查询 AnimalDuo 的 GitHub 发布页。"
        case let .failure(reason),let .installFailure(reason,_): return reason
        case .current: return "转译助手与 GitHub 最新正式版一致。"
        case let .ahead(remote,_): return "GitHub 最新正式版为 v\(remote)，无需降级。"
        case let .new(_,_,download,notes):
            if download==nil {return "请在 GitHub 发布页查看更新说明和可用的 Mac 安装包。"}
            return notes.isEmpty ? "可以更新这台 Mac 上的转译助手。":notes
        }
    }
    var details:URL {
        switch self {
        case let .installFailure(_,url),let .new(_,url,_,_),let .ahead(_,url),let .current(_,url):return url
        default:return BuilderRelease.releases
        }
    }
}

@MainActor final class UpdateChecker:ObservableObject {
    let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "–"
    @Published var visible=false
    @Published private(set) var result=UpdateResult.checking
    private var pending:Task<Void,Never>?

    func reportUpdateFailure(_ text:String) {
        result = .installFailure(text,result.details)
        visible=true
    }

    func check() {
        visible=true
        guard pending==nil else{return}
        result = .checking
        pending=Task {
            result=await BuilderRelease.latest(current:version)
            pending=nil
        }
    }
}

