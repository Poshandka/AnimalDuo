import Foundation
import Network
import Combine

@main struct RemoteClientCheck {
    @MainActor static func wait(_ description:String,_ predicate:()->Bool,diagnostic:(()->String)?=nil) async {
        for _ in 0..<240 {if predicate(){return};try? await Task.sleep(for:.milliseconds(50))}
        fatalError("Timed out: "+description+" "+(diagnostic?() ?? ""))
    }
    @MainActor static func main() async {
        let port=UInt16(CommandLine.arguments[1])!,code=CommandLine.arguments[2]
        var saved:[String:RemoteCredential]=[:]
        // A sideload/simulator can refuse Keychain writes. The same live session
        // must still authenticate after foregrounding, without another code.
        let connection=RemoteCompanionConnection(load:{_ in nil},save:{value,key in saved[key]=value;return false},clientID:"00000000-0000-4000-8000-000000000001")
        var publications=0
        connection.changed={publications+=1}
        connection.start();connection.connectAddress("127.0.0.1",port:port)
        await wait("TLS pairing screen"){connection.phase == .pairing}
        connection.pair(code:code)
        await wait("paired live map"){connection.phase == .connected && connection.snapshotIsFresh && connection.values["acnh.ready"] as? Int==1}
        if CommandLine.arguments.count>3{assert(connection.hostKind==CommandLine.arguments[3])}
        assert(saved.count==1)
        connection.subscribe(2)
        await wait("pockets subscription"){connection.snapshotIsFresh && connection.values["ui.page"] as? Int==2}
        var image:(Data?,Int,Int)?
        connection.image("module:acnh/fixture"){image=($0,$1,$2)}
        await wait("PNG RGBA response"){image != nil}
        assert(image!.1==2 && image!.2==2 && image!.0!.count==16)
        let pixels=[UInt8](image!.0!)
        assert(pixels[0]==255 && pixels[1]==0 && pixels[3]==255 && pixels[7]==128 && pixels[15]==64)
        let from=connection.values["bag.0.token"] as! String,to=connection.values["bag.1.token"] as! String
        connection.action("bag_move_checked_"+from+"_"+to,1)
        await wait("authoritative move result"){connection.operationStatus=="Inventory updated on game device" && connection.values["fixture.writes"] as? Int==1}
        assert(connection.values["bag.0.token"] as? String==to)
        connection.action("bag_sort",0)
        await wait("sort finishes, not just accepted"){connection.values["fixture.writes"] as? Int==2 && connection.operationStatus=="Inventory updated on game device"}
        connection.setActive(false);assert(connection.phase == .paused)
        assert(connection.values["bag.can_write"] as? Int==0)
        assert(connection.hasSnapshot && !connection.snapshotIsFresh && connection.values["bag.slots"] as? Int==20)
        connection.setActive(true)
        await wait("pinned TLS reconnection with fresh pockets"){connection.phase == .connected && connection.snapshotIsFresh && connection.values["ui.page"] as? Int==2 && connection.values["fixture.writes"] as? Int==2}
        connection.subscribe(3)
        await wait("critterpedia subscription"){connection.snapshotIsFresh && connection.values["ui.page"] as? Int==3}
        let idlePublications=publications
        try? await Task.sleep(for:.milliseconds(2200))
        assert(connection.phase == .connected && connection.snapshotIsFresh)
        assert(publications==idlePublications,"Identical host heartbeats must not republish the workspace: \(publications-idlePublications)")
        connection.action("crit_kind",1)
        await wait("changed content is still published"){connection.values["crit.kind"] as? Int==1 && publications>idlePublications}
        if CommandLine.arguments.count>4 && CommandLine.arguments[4]=="legacy"{
            assert(connection.supportedPages==[1,2,3] && connection.catalogVersion==0)
            connection.subscribe(4);assert(connection.page==3)
        }else{
            assert(connection.supportedPages==[1,2,3,4] && connection.catalogVersion==1)
            connection.action("crit_kind",1);connection.action("crit_kind",2);connection.action("crit_kind",0)
            await wait("coalesced latest critter kind"){connection.values["crit.kind"] as? Int==0 && (connection.values["fixture.crit_actions"] as? Int ?? 0)>=2}
            connection.subscribe(4)
            await wait("DIY subscription"){connection.snapshotIsFresh && connection.values["ui.page"] as? Int==4 && connection.values["diy.n"] as? Int==12}
            connection.action("diy_sel",0);connection.action("diy_sel",1);connection.action("diy_sel",2)
            await wait("latest selected recipe materials"){connection.values["diy.sel.uid"] as? Int==103 && connection.values["diy.sel.m0.need"] as? Int==5}
            connection.subscribe(2)
            assert(!connection.snapshotIsFresh && connection.values["bag.slots"] as? Int==20 && connection.values["bag.can_write"] as? Int==0)
            await wait("cached pockets become writable only after a fresh state"){connection.snapshotIsFresh && connection.values["ui.page"] as? Int==2}
        }
        if CommandLine.arguments.count>5 && CommandLine.arguments[4]=="restart"{
            let control=URL(fileURLWithPath:CommandLine.arguments[5])
            try! "pause".write(to:control,atomically:true,encoding:.utf8)
            await wait("host closes the listener"){connection.phase != .connected}
            try? await Task.sleep(for:.seconds(2))
            try! "resume".write(to:control,atomically:true,encoding:.utf8)
            await wait("reconnect after listener restart",{connection.phase == .connected && connection.snapshotIsFresh},diagnostic:{"phase=\(connection.phase) status=\(connection.status)"})
        }
        connection.stop()
        let savedCredential=saved.values.first!
        let rejected=RemoteCompanionConnection(load:{_ in RemoteCredential(host:savedCredential.host,fingerprint:"wrong-key",token:savedCredential.token)},save:{_,_ in true})
        rejected.start();rejected.connectAddress("127.0.0.1",port:port)
        await wait("changed TLS public key is rejected",{rejected.phase == .pairing && rejected.status=="Game device identity changed. Pair again on the host."},diagnostic:{"phase=\(rejected.phase) status=\(rejected.status)"})
        rejected.stop()
        print("remote client: TLS code pairing, pinned reconnect, map/pockets/critterpedia/DIY, coalesced selection, offline snapshots, PNG alpha, checked move and confirmed sort PASS")
    }
}
