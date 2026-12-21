// SPDX-License-Identifier: GPL-3.0-or-later
// The same client is compiled by the macOS socket integration tests. No guest,
// resource installer, save files or cloud folder are opened by this code.
import Foundation
import Network
import Security
import CryptoKit
import Combine
import CoreGraphics
import ImageIO

func remoteCompanionText(_ key: String) -> String {
    var bundle=Bundle.main
    let language=ProcessInfo.processInfo.environment["DM_LANG"] ?? (bundle.object(forInfoDictionaryKey:"DMLanguage") as? String ?? "")
    if language.hasPrefix("zh"),let path=bundle.path(forResource:"zh-Hans",ofType:"lproj"),let b=Bundle(path:path){bundle=b}
    return bundle.localizedString(forKey:key,value:key,table:"RemoteCompanion")
}
struct RemoteMac:Identifiable {let id:String;let name:String;let endpoint:NWEndpoint}
struct RemoteCredential:Codable {let host:String;let fingerprint:String;let token:String}
private enum RemoteKeychain {
    static func query(_ endpoint:String)->[String:Any]{[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"org.animalduo.phone-companion",kSecAttrAccount as String:endpoint]}
    static func load(_ endpoint:String)->RemoteCredential? {
        var q=query(endpoint);q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var item:CFTypeRef?;guard SecItemCopyMatching(q as CFDictionary,&item)==errSecSuccess,let data=item as? Data else{return nil}
        return try? JSONDecoder().decode(RemoteCredential.self,from:data)
    }
    static func save(_ value:RemoteCredential?,_ endpoint:String)->Bool {
        let q=query(endpoint)
        guard let value else {let status=SecItemDelete(q as CFDictionary);return status==errSecSuccess || status==errSecItemNotFound}
        guard let data=try? JSONEncoder().encode(value) else{return false}
        let update=[kSecValueData as String:data]
        let status=SecItemUpdate(q as CFDictionary,update as CFDictionary)
        if status==errSecSuccess{return true}
        guard status==errSecItemNotFound else{return false}
        var add=q;add[kSecValueData as String]=data;add[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary,nil)==errSecSuccess
    }
}

@MainActor final class RemoteCompanionConnection:ObservableObject {
    enum Phase:Equatable {case browsing,connecting,pairing,connected,reconnecting,paused,failed}
    @Published private(set) var macs:[RemoteMac]=[]
    @Published private(set) var phase=Phase.browsing
    @Published private(set) var status="Choose the game device"
    @Published private(set) var operationStatus=""
    @Published private(set) var renderGeneration=0
    @Published private(set) var hostKind="Mac"
    @Published private(set) var supportedPages:Set<Int>=[1,2,3]
    @Published private(set) var catalogVersion=0
    @Published private(set) var snapshotIsFresh=false
    private var pageSnapshots:[Int:[String:Any]]=[:]
    var hasSnapshot:Bool{!pageSnapshots.isEmpty}
    var deviceName:String{selected?.name ?? ""}
    var operationPending:Bool{!pendingOperations.isEmpty}
    var canPair:Bool{phase == .pairing && !nonce.isEmpty && peerFingerprint==fingerprint && wire != nil}
    private(set) var values:[String:Any]=[:]
    private(set) var epoch="",inventory="",page=1
    private var wire:NWConnection?,browser:NWBrowser?
    private var buffer=Data(),nonce="",host="",fingerprint="",peerFingerprint=""
    private var selected:RemoteMac?,credential:RemoteCredential?
    private var sessionCredentials:[String:RemoteCredential]=[:]
    private var ignoredStoredCredentials=Set<String>()
    private var active=true,stopped=false,attempt=0,wireGeneration=0
    private var retry:DispatchWorkItem?,heartbeat:Timer?,lastReceive=Date.distantPast
    private var imageRequests:[String:(Data?,Int,Int)->Void]=[:]
    private var imageDeadlines:[String:Date]=[:]
    private let decoding=DispatchQueue(label:"dm.remote.phone-images",qos:.userInitiated)
    private var pendingOperations=Set<String>()
    private var sequence:Int64=0
    private var pageRequest=""
    private struct ReadRequest{let name:String;let argument:Int64;var attempts=0}
    private var readQueue:[ReadRequest]=[]
    private var readInFlight:(String,ReadRequest)?
    private let client:String
    var changed:(()->Void)?
    // Test injection is for credentials only, never for the network/parser.
    private let loadCredential:(String)->RemoteCredential?
    private let saveCredential:(RemoteCredential?,String)->Bool
    private func trace(_ event:String){fputs("remote companion client: "+event+"\n",stderr)}

    init(load:((String)->RemoteCredential?)?=nil,save:((RemoteCredential?,String)->Bool)?=nil,clientID:String?=nil){
        let defaults=UserDefaults.standard
        let saved=defaults.string(forKey:"DmRemoteClientID")
        client=clientID ?? saved ?? UUID().uuidString
        if clientID==nil && saved==nil{defaults.set(client,forKey:"DmRemoteClientID")}
        loadCredential=load ?? RemoteKeychain.load;saveCredential=save ?? RemoteKeychain.save
    }
    func start(){
        stopped=false;active=true
        if browser==nil {
            let p=NWParameters.tcp;p.includePeerToPeer=false
            let b=NWBrowser(for:.bonjour(type:"_animalduo._tcp",domain:"local."),using:p)
            b.browseResultsChangedHandler={[weak self] results,_ in
                MainActor.assumeIsolated {
                guard let self else{return}
                self.macs=results.map { r in
                    let name:String;if case let .service(n,_,_,_)=r.endpoint{name=n}else{name=r.endpoint.debugDescription}
                    return RemoteMac(id:r.endpoint.debugDescription,name:name,endpoint:r.endpoint)
                }.sorted{$0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending}
                if self.selected==nil,let last=UserDefaults.standard.string(forKey:"DmRemoteLastMac"),let match=self.macs.first(where:{$0.name==last}){self.connect(match)}
                }
            }
            b.stateUpdateHandler={[weak self] state in MainActor.assumeIsolated {if case .failed=state {self?.status="Discovery unavailable. Allow Local Network access or enter the game device address."}}}
            browser=b;b.start(queue:.main)
        }
        heartbeat?.invalidate();heartbeat=Timer.scheduledTimer(withTimeInterval:1,repeats:true){[weak self] _ in MainActor.assumeIsolated {self?.tick()}}
    }
    func stop(){stopped=true;active=false;retry?.cancel();retry=nil;heartbeat?.invalidate();heartbeat=nil;browser?.cancel();browser=nil;disconnect();selected=nil;phase = .browsing;status="Choose the game device"}
    func setActive(_ value:Bool){
        guard active != value else{return};active=value
        if !value {retry?.cancel();retry=nil;disconnect();phase = .paused;status="Companion paused"}
        else if let selected {connect(selected)}
    }
    func connectAddress(_ address:String,port:UInt16){
        guard !address.isEmpty,address.count<=253,port>0 else{return}
        let mac=RemoteMac(id:"manual:\(address):\(port)",name:address,endpoint:.hostPort(host:NWEndpoint.Host(address),port:NWEndpoint.Port(rawValue:port)!));connect(mac)
    }
    func connect(_ mac:RemoteMac){
        retry?.cancel();retry=nil;disconnect()
        if selected?.id != mac.id {
            pageSnapshots.removeAll();values=[:];epoch="";inventory="";supportedPages=[1,2,3];catalogVersion=0;renderGeneration+=1;changed?()
        }
        selected=mac
        credential=sessionCredentials[mac.name] ?? (ignoredStoredCredentials.contains(mac.name) ? nil:loadCredential(mac.name))
        status="Connecting to game device…";phase = .connecting
        let tls=NWProtocolTLS.Options();let options=tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(options,.TLSv12)
        // A resumed TLS session may omit certificate verification. Every channel
        // must establish peerFingerprint again before accepting its greeting.
        sec_protocol_options_set_tls_resumption_enabled(options,false)
        sec_protocol_options_set_tls_tickets_enabled(options,false)
        let generation=wireGeneration
        sec_protocol_options_set_verify_block(options,{[weak self] _,trust,complete in
            guard let self,self.wireGeneration==generation else{complete(false);return}
            let secTrust=sec_trust_copy_ref(trust).takeRetainedValue()
            guard let key=SecTrustCopyKey(secTrust),let point=SecKeyCopyExternalRepresentation(key,nil) as Data? else{complete(false);return}
            let fp=Data(SHA256.hash(data:point)).base64EncodedString()
            if let saved=self.credential,saved.fingerprint != fp {self.status="Game device identity changed. Pair again on the host.";self.phase = .pairing;complete(false);return}
            self.peerFingerprint=fp;complete(true)
        },.main)
        let parameters=NWParameters(tls:tls,tcp:NWProtocolTCP.Options());parameters.includePeerToPeer=false
        let c=NWConnection(to:mac.endpoint,using:parameters);wire=c
        c.stateUpdateHandler={[weak self] state in
            MainActor.assumeIsolated {
            guard let self,self.wireGeneration==generation else{return}
            switch state {
            case .ready:self.trace("TLS ready");self.lastReceive=Date();self.receive(generation)
            case .failed(let error):self.trace("connection failed: \(error)");self.lost(generation)
            case .cancelled:self.lost(generation)
            case .waiting(let error):
                self.trace("connection waiting: \(error)")
                // Network.framework keeps a refused port in waiting without
                // observing that its listener returned. Retire that attempt;
                // the existing bounded retry establishes a new TCP/TLS channel.
                if case .posix(.ECONNREFUSED)=error{self.lost(generation)}
                else if self.phase != .pairing && self.phase != .failed{self.status="Waiting for the game device on your local network…"}
            default:break
            }
            }
        };c.start(queue:.main)
    }
    private func disconnect(){
        wireGeneration+=1;wire?.stateUpdateHandler=nil;wire?.cancel();wire=nil;buffer.removeAll(keepingCapacity:false);nonce="";peerFingerprint=""
        let pending=imageRequests;imageRequests.removeAll();imageDeadlines.removeAll();for callback in pending.values{callback(nil,0,0)}
        readQueue.removeAll();readInFlight=nil
        snapshotIsFresh=false;inventory="";values["bag.can_write"]=0;values["bag.can_use"]=0;changed?()
    }
    private func lost(_ generation:Int){
        guard generation==wireGeneration,!stopped else{return}
        let needsPair=phase == .pairing
        disconnect()
        if needsPair {phase = .pairing;return}
        guard active,let selected else{return}
        phase = .reconnecting;status="Disconnected. Reconnecting…"
        trace("reconnecting")
        let delay=min(5,pow(2,Double(min(3,attempt))));attempt+=1
        let work=DispatchWorkItem{[weak self] in guard let self,self.active,!self.stopped else{return};self.connect(selected)};retry=work;DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:work)
    }
    func pair(code:String){
        guard code.count==6,code.utf8.allSatisfy({(48...57).contains($0)}),canPair else{return}
        let data=Data("\(nonce)|\(client)|\(fingerprint)".utf8)
        let proof=Data(HMAC<SHA256>.authenticationCode(for:data,using:SymmetricKey(data:Data(code.utf8)))).base64EncodedString()
        send(["type":"pair","client":client,"proof":proof]);status="Pairing…"
    }
    func pairAgain(){
        guard let selected else{return};_ = saveCredential(nil,selected.name);sessionCredentials.removeValue(forKey:selected.name);ignoredStoredCredentials.insert(selected.name);credential=nil;phase = .connecting;connect(selected)
    }
    private func send(_ message:[String:Any]){
        guard let wire,let body=try? JSONSerialization.data(withJSONObject:message),body.count<=16<<10 else{return}
        var n=UInt32(body.count).bigEndian;var frame=Data(bytes:&n,count:4);frame.append(body)
        let generation=wireGeneration;wire.send(content:frame,completion:.contentProcessed{[weak self] error in MainActor.assumeIsolated {if error != nil{self?.lost(generation)}}})
    }
    private func receive(_ generation:Int){
        wire?.receive(minimumIncompleteLength:1,maximumLength:64<<10){[weak self] data,_,complete,error in
            MainActor.assumeIsolated {
            guard let self,self.wireGeneration==generation else{return}
            if let data{self.buffer.append(data)}
            while self.buffer.count>=4 {
                let size=self.buffer.prefix(4).reduce(0){($0<<8)|Int($1)}
                guard size>0,size<=12<<20 else{self.lost(generation);return}
                guard self.buffer.count>=size+4 else{break}
                let bytes=Data(self.buffer.dropFirst(4).prefix(size));self.buffer.removeFirst(size+4)
                guard let message=(try? JSONSerialization.jsonObject(with:bytes)) as? [String:Any] else{self.lost(generation);return}
                self.lastReceive=Date();self.handle(message)
                if self.wireGeneration != generation{return}
            }
            if complete || error != nil{self.lost(generation)}else{self.receive(generation)}
            }
        }
    }
    private func handle(_ m:[String:Any]){
        switch m["type"] as? String {
        case "hello":
            guard (m["version"] as? Int)==1,let fp=m["fingerprint"] as? String,fp==peerFingerprint,let host=m["host"] as? String,UUID(uuidString:host) != nil,let nonce=m["nonce"] as? String,nonce.count<=128 else{status="Unsupported companion host version";phase = .failed;disconnect();return}
            self.host=host;self.nonce=nonce;fingerprint=fp
            trace("host greeting accepted")
            hostKind=(m["device"] as? String)=="iPad" ? "iPad":"Mac"
            supportedPages=Set((m["pages"] as? [Int] ?? [1,2,3]).filter{(1...4).contains($0)}).union([1,2,3])
            catalogVersion=(m["catalog"] as? Int)==1 ? 1:0
            if !supportedPages.contains(page){page=1}
            changed?()
            if let c=credential,c.host==host{send(["type":"auth","client":client,"token":c.token])}
            else{phase = .pairing;status="Enter the code shown on the game device"}
        case "paired":
            guard let token=m["token"] as? String,token.count==44,let selected,m["host"] as? String==host,m["fingerprint"] as? String==fingerprint else{return}
            let c=RemoteCredential(host:host,fingerprint:fingerprint,token:token);credential=c
            sessionCredentials[selected.name]=c
            if !saveCredential(c,selected.name){ignoredStoredCredentials.insert(selected.name);operationStatus="Connected for this session. Pairing could not be saved."}
            else {ignoredStoredCredentials.remove(selected.name)}
            UserDefaults.standard.set(selected.name,forKey:"DmRemoteLastMac")
        case "ready":
            guard m["host"] as? String==host,m["client"] as? String==client,let next=m["epoch"] as? String else{return}
            if next != epoch{epoch=next;renderGeneration+=1;pageSnapshots.removeAll();values=[:];pendingOperations.removeAll();sequence=0;operationStatus=""}
            if let high=m["sequence"] as? Int64{sequence=max(sequence,high)}
            phase = .connected;status="Connected to game device";attempt=0;lastReceive=Date();subscribe(page)
            trace("authenticated")
            for id in pendingOperations{send(["type":"operation","id":id])}
        case "state":
            guard phase == .connected,m["epoch"] as? String==epoch,(m["page"] as? Int)==page,let next=m["values"] as? [String:Any],next.count<=20000 else{return}
            let nextInventory=m["inventory"] as? String ?? ""
            let refreshing = !snapshotIsFresh
            // Identical state frames keep transport liveness without rebuilding
            // every visible catalog row. A fresh page or inventory change must
            // still reach the model, including after cached offline display.
            let contentChanged=inventory != nextInventory || !(values as NSDictionary).isEqual(to:next)
            if contentChanged || refreshing{values=next;pageSnapshots[page]=next}
            inventory=nextInventory
            if refreshing{snapshotIsFresh=true;trace("fresh page \(page)")}
            if contentChanged || refreshing{changed?()}
            sendNextRead()
        case "result":
            guard let id=m["id"] as? String,pendingOperations.contains(id),let result=m["status"] as? String else{return}
            if ["completed","refused"].contains(result){pendingOperations.remove(id)}
            operationStatus=result=="completed" ? "Inventory updated on game device":result=="refused" ? "The game device refused the change. Refresh and try again.":"Organizing on game device…"
            sendNextRead()
        case "image":
            guard let id=m["id"] as? String,let callback=imageRequests.removeValue(forKey:id),let base64=m["png"] as? String,base64.count<=12<<20,let png=Data(base64Encoded:base64) else{return}
            imageDeadlines.removeValue(forKey:id)
            decoding.async {
                let decoded=Self.decode(png)
                DispatchQueue.main.async{callback(decoded?.0,decoded?.1 ?? 0,decoded?.2 ?? 0)}
            }
        case "reply":
            guard let id=m["id"] as? String,let result=m["status"] as? String else{return}
            if let (current,request)=readInFlight,current==id{
                readInFlight=nil
                if result=="busy",request.attempts<8{
                    var retry=request;retry.attempts+=1
                    if !readQueue.contains(where:{$0.name==retry.name}){readQueue.insert(retry,at:0)}
                }else{
                    if result != "ok"{operationStatus="The game device is busy. Select the item again."}
                    sendNextRead()
                }
            }
            if id==pageRequest && result=="busy" {
                let desired=page,generation=wireGeneration
                DispatchQueue.main.asyncAfter(deadline:.now()+0.2){[weak self] in guard let self,self.wireGeneration==generation,self.page==desired,self.phase == .connected else{return};self.requestPage()}
            }
            if let callback=imageRequests.removeValue(forKey:id){imageDeadlines.removeValue(forKey:id);callback(nil,0,0)}
            if pendingOperations.contains(id),result != "ok" {pendingOperations.remove(id);operationStatus=result=="unknown_operation" ? "Change could not be confirmed. Check the refreshed inventory.":"Inventory changed or the game device is busy. Try again."}
        case "error":phase = .pairing;status="Pairing failed or expired. Show a new code on the game device."
        default:break
        }
    }
    private func requestPage(){pageRequest=UUID().uuidString;send(["type":"page","id":pageRequest,"page":page])}
    func subscribe(_ next:Int){
        guard supportedPages.contains(next) else{return}
        page=next;snapshotIsFresh=false;inventory="";readQueue.removeAll();readInFlight=nil;values=pageSnapshots[next] ?? [:]
        values["bag.can_write"]=0;values["bag.can_use"]=0;changed?()
        if phase == .connected{requestPage()}
    }
    func action(_ name:String,_ argument:Int64){
        if name=="ui_open"{subscribe(Int(argument));return}
        guard phase == .connected,snapshotIsFresh,lastReceive.timeIntervalSinceNow > -3 else{return}
        let mutating=name=="bag_sort" || name.hasPrefix("bag_move_checked_")
        if mutating && (!pendingOperations.isEmpty || inventory.isEmpty){return}
        if !mutating{
            readQueue.removeAll{$0.name==name};readQueue.append(ReadRequest(name:name,argument:argument));sendNextRead();return
        }
        let id=UUID().uuidString;sequence+=1
        if mutating{pendingOperations.insert(id);operationStatus="Organizing on game device…"}
        send(["type":"action","id":id,"sequence":sequence,"epoch":epoch,"inventory":inventory,"action":name,"argument":argument])
    }
    private func sendNextRead(){
        guard readInFlight==nil,!readQueue.isEmpty,pendingOperations.isEmpty,phase == .connected,snapshotIsFresh else{return}
        let request=readQueue.removeFirst(),id=UUID().uuidString;readInFlight=(id,request);sequence+=1
        send(["type":"action","id":id,"sequence":sequence,"epoch":epoch,"inventory":inventory,"action":request.name,"argument":request.argument])
    }
    func image(_ key:String,completion:@escaping(Data?,Int,Int)->Void){
        guard phase == .connected,imageRequests.count<2,key.hasPrefix("module:acnh/"),key.count<=2048 else{completion(nil,0,0);return}
        let id=UUID().uuidString;imageRequests[id]=completion;imageDeadlines[id]=Date().addingTimeInterval(12);send(["type":"image","id":id,"key":key])
    }
    private func tick(){
        guard active,phase == .connected else{return}
        if Date().timeIntervalSince(lastReceive)>12{lost(wireGeneration);return}
        send(["type":"ping","id":UUID().uuidString])
        sendNextRead()
        for (id,date) in imageDeadlines where date<Date(){imageDeadlines.removeValue(forKey:id);imageRequests.removeValue(forKey:id)?(nil,0,0)}
    }
    nonisolated static func decode(_ png:Data)->(Data,Int,Int)? {
        guard let source=CGImageSourceCreateWithData(png as CFData,nil),let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int,w>0,h>0,w<=4096,h<=4096,w*h<=8*1024*1024,let image=CGImageSourceCreateImageAtIndex(source,0,nil) else{return nil}
        var bytes=Data(count:w*h*4)
        let ok=bytes.withUnsafeMutableBytes{raw->Bool in
            guard let context=CGContext(data:raw.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue|CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
            context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
            // Eden's loader contract is straight RGBA, including translucent art.
            let p=raw.bindMemory(to:UInt8.self);for i in stride(from:0,to:p.count,by:4){let a=Int(p[i+3]);if a>0 && a<255{for c in 0..<3{p[i+c]=UInt8(min(255,(Int(p[i+c])*255+a/2)/a))}}}
            return true
        };return ok ? (bytes,w,h):nil
    }
}
