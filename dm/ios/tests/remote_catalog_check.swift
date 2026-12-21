import Foundation
import CoreGraphics

@main struct RemoteCatalogCheck{
    @MainActor static func main()async{
        var values:[String:Any]=["bag.slots":80,"bag.0.name":"\u{e100}Oak wood","bag.0.count":30,"bag.0.stack_max":30,"bag.0.group":0,"bag.0.token":"0123456789abcdef","bag.1.name":"Fishing rod","bag.1.count":1,"bag.1.group":1,"bag.1.fav":1]
        var data=RemoteCompanionCatalog(values)
        assert(data.pockets.count==40 && data.pockets[0].name=="Oak wood")
        assert(data.pockets.filter{$0.matches(.stackable)}.count==1 && data.pockets.filter{$0.matches(.tools)}.count==1)
        assert(data.pockets.filter{$0.matches(.favorites)}.count==1 && data.pockets.filter{$0.matches(.empty)}.count==38)
        assert(RemoteCompanionCatalog.matches("Pêche", "PECHE") && RemoteCompanionCatalog.matches("oak wood", "  WOOD  "))
        assert(!RemoteCompanionCatalog.matches("oak wood", "iron"))
        values=["crit.n":2,"crit.kind":1,"crit.availability_known":1,"crit.now.h":0,"crit.0.uid":8,"crit.0.name":"Night fish","crit.0.state":1,"crit.0.hours":1,"crit.1.uid":9,"crit.1.name":"Day fish","crit.1.state":2,"crit.1.hours":1<<12]
        data=RemoteCompanionCatalog(values)
        assert(data.critters[0].active && data.critters[0].thisMonth && data.critters[0].id==10008)
        assert(data.critters.filter{$0.matches(.undonated)}.count==1 && data.critters.filter{$0.matches(.uncaught)}.isEmpty)
        values["crit.availability_known"]=0;data=RemoteCompanionCatalog(values);assert(!data.critters[0].active && !data.critters[0].thisMonth)
        values=["diy.n":2,"diy.0.uid":100,"diy.0.name":"Wooden chair","diy.0.craft":1,"diy.1.uid":7,"diy.1.name":"Leaf crown","diy.1.craft":2,"diy.sel.n":1,"diy.sel.m0.need":7,"diy.sel.m0.have":2,"diy.sel.m0.stor":4]
        data=RemoteCompanionCatalog(values)
        let filtered=data.recipes.filter{RemoteCompanionCatalog.matches($0.name,"crown")};assert(filtered.count==1 && filtered[0].index==1 && filtered[0].id==7)
        assert(data.recipes.filter{$0.matches(.pockets)}.count==1 && data.recipes.filter{$0.matches(.storage)}.count==2)
        assert(data.materials[0].missingFromPockets==5 && data.materials[0].missingTotal==1)
        values["diy.sel.m0.stor"]=9;assert(RemoteCompanionCatalog(values).materials[0].missingTotal==0)
        let epoch=UUID().uuidString,drag=RemotePocketMove(slot:4,token:"0123456789abcdef",epoch:epoch)
        assert(RemotePocketMove(payload:drag.payload)==drag)
        assert(RemotePocketMove(payload:"animalduo.pocket|\(epoch)|40|0123456789abcdef")==nil)
        assert(RemotePocketMove(payload:"animalduo.pocket|\(epoch)|4|invalid")==nil)
        assert(RemotePocketMove(payload:"animalduo.pocket|not-an-epoch|4|0123456789abcdef")==nil)
        values=["diy.n":999999,"crit.n":999999,"diy.sel.n":999999]
        data=RemoteCompanionCatalog(values);assert(data.recipes.count==2048 && data.critters.count==160 && data.materials.count==6)
        var requests:[(String,(Data?,Int,Int)->Void)]=[]
        let art=RemoteCompanionArtwork(loader:{requests.append(($0,$1))})
        art.setScope(1,online:true)
        for i in 0..<40{art.retain("module:acnh/owned/\(i)")}
        assert(requests.count==2,"Only two visible-image requests may be in flight")
        let old=requests[0].1
        art.setScope(2,online:true)
        art.retain("module:acnh/owned/0");art.release("module:acnh/owned/0",scope:1)
        let current=requests.last!.1
        old(Data([255,0,0,255]),1,1)
        for _ in 0..<3{await Task.yield()}
        assert(art.image("module:acnh/owned/0")==nil,"An old host cannot populate the new host's cache")
        current(Data([0,255,0,255]),1,1)
        for _ in 0..<3{await Task.yield()}
        assert(art.image("module:acnh/owned/0") != nil,"Old view releases cannot release the new host's visible image")
        art.setScope(2,online:false);let stopped=requests.count;art.retain("module:acnh/owned/new");assert(requests.count==stopped)
        art.setScope(2,online:true);assert(requests.count==stopped+1)
        art.setScope(3,online:false)
        let backgroundBytes=Data(repeating:255,count:1280*1080*4)
        let theme=RemoteCompanionArtwork(loader:{_,done in done(backgroundBytes,1280,1080)})
        theme.setScope(1,online:true);theme.retain("module:acnh/bg/0/owned")
        theme.retain("module:acnh/owned/map")
        for _ in 0..<20{await Task.yield()}
        assert(theme.image("module:acnh/bg/0/owned")?.width==1024)
        assert(theme.image("module:acnh/bg/0/owned")?.height==864)
        assert(theme.image("module:acnh/owned/map")?.width==1280,"Primary map art keeps its original detail")
        theme.setScope(2,online:false)
        print("remote catalog: bounded fields, search, collection/time filters, recipe/material counts, scoped drag tokens and bounded host image lifetimes PASS")
    }
}
