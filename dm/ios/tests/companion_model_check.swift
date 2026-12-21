import Foundation
@main struct CompanionModelCheck {
    @MainActor static func main() async throws {
        var snapshot: [String: Any] = ["island.name": "Test island", "acnh.ready": 1, "kabu.now": 0, "kabu.0": 123,
            "map.ib.64.0.k0": "module:marker", "map.ib.64.0.x": 1000, "map.ib.64.0.y": 2000,
            "label": "\u{e20e}Rescue", "bag.slots": 100, "crit.n": -1]
        var sent: [(String, Int64)] = []
        let model = CompanionModel(reader: { snapshot }, sender: { sent.append(($0, $1)) }, images: { _, done in done(nil, 0, 0) })
        assert(model.ready && model.islandName == "Test island")
        assert(model.turnipPrice == 123) // Slot zero is Monday AM, not a missing price.
        assert(model.count("bag.slots", max: 40) == 40 && model.count("crit.n") == 0)
        assert(model.text("label") == "Rescue")
        assert(model.markers.count == 1 && model.markers[0].x == 100 && model.markers[0].y == 200 && model.markers[0].box == 64)
        model.select(.phone);assert(sent.last?.0 == "ui_open" && sent.last?.1 == 6)
        snapshot = ["kabu.now": 6, "kabu.6": 321, "nmp.0.miles": 150, "nmp.0.x5": 1, "nmp.1.miles": 100, "nmp.1.card": "module:quest?w=220&bonus=1&pw=110"]
        model.poll();assert(model.turnipPrice == 321 && model.islandName == "Test island")
        assert(model.questMiles(0) == 750 && model.questMiles(1) == 200)
        snapshot = ["kabu.now": -1, "kabu.sun": 97];model.poll();assert(model.turnipPrice == 97)
        snapshot = ["kabu.now": 12, "kabu.12": 999];model.poll();assert(model.turnipPrice == 0)
        snapshot = ["kabu.now": 6, "kabu.6": -1];model.poll();assert(model.turnipPrice == 0)
        snapshot = [:];model.poll();assert(model.turnipPrice == 0 && !model.ready)
        let source = "0102030405060708", target = "feff000000000000"
        snapshot = ["bag.slots": 20, "bag.can_write": 1, "bag.can_use": 1, "bag.busy": 0, "bag.0.token": source, "bag.6.token": target]
        model.poll();assert(model.movePocket(from: 0, to: 6, expected: source))
        assert(sent.last?.0 == "bag_move_checked_" + source + "_" + target && sent.last?.1 == 6)
        assert(!model.movePocket(from: 0, to: 6, expected: target))
        assert(!model.movePocket(from: 0, to: 20, expected: source))
        assert(!model.movePocket(from: 0, to: 6, expected: "malformed"))
        snapshot["bag.busy"] = 1;assert(!model.movePocket(from: 0, to: 6, expected: source));snapshot["bag.busy"] = 0
        model.usePocket(0);assert(sent.last?.0 == "bag_use_" + source && sent.last?.1 == 0)
        snapshot["bag.native.slot"] = 0;snapshot["bag.native.token"] = source;snapshot["bag.native.open"] = 1
        snapshot["bag.native.count"] = 3;snapshot["bag.native.1.id"] = 38;model.poll();model.pocketCommand(1)
        assert(sent.last?.0 == "bag_command_0_" + source && sent.last?.1 == 305)
        model.select(.bag);model.select(.map);assert(sent.suffix(2).first?.0 == "bag_cancel")
        let recipe: [String: Any] = ["derived": [
            ["name":"simple", "terms":["a","b"], "add":-1],
            ["name":"sum", "terms":[["a",2],["b",3]], "add":1],
            ["name":"choice", "expr":"a * 2 + b == 7 ? ('@sel:res' == -1 ? 8 : 9) : 0"],
            ["name":"gate", "all_nonzero":["sum","choice"]]
        ], "pages":[["id":"map","widgets":[
            ["type":"rect","rect":[0,0,20,30],"need_bind":"gate","on_tap":"hit"],
            ["type":"rect","rect":[0,40,20,30],"hide_bind":"a","hide_eq":2,"on_tap":"hidden"],
            ["type":"image","rect":[10,80,20,20],"repeat":3,"repeat_dx":30,"src_bind":"icon.{i}","payload":"{i}","on_tap":"select"],
            ["type":"rect","rect":[0,0,10,10],"anim":["bind":"missing"],"on_tap":"hidden-animation"]
        ]]]]
        let manifest=EdenManifest(data:try! JSONSerialization.data(withJSONObject:recipe))
        let bindings=EdenBindings(["a":2,"b":3],["@sel:res":-1],manifest)
        assert(bindings.number("simple")==4 && bindings.number("sum")==14 && bindings.number("choice")==8 && bindings.number("gate")==1)
        assert(EdenExpression.parse("0 && 1 / 0 || max(2, 5) >= 5").evaluate({_ in 0})==1)
        assert(!bindings.shown(["need_bind":"!gate"]))
        assert(bindings.shown(["hide_bind":"a"])) // A bare bind does not hide a widget.
        snapshot=["a":2,"b":3,"acnh.ready":1];model.poll();model.page = .map
        let frame=EdenFrame(model:model,manifest:manifest,local:["@sel:res":-1])
        assert(frame.nodes.count==4 && frame.nodes[3].rect.minX==70)
        assert(frame.hit(CGPoint(x:5,y:45))==nil && frame.hit(CGPoint(x:5,y:5))?.action=="hit")
        assert(frame.nodes[3].payload==2 && frame.source(frame.nodes[3]).isEmpty)
        assert(EdenFrame.substitution("slot.{i+2}.{i}",3)=="slot.5.3")
        let changingManifest=EdenManifest(data:try! JSONSerialization.data(withJSONObject:["pages":[["id":"map","widgets":[
            ["type":"image","rect":[0,0,20,20],"repeat":4,"repeat_bind":"total","need_bind":"show.{i}","x_bind":"shift.{i}","repeat_dx":30,"src_bind":"icon.{i+2}","on_tap":"select","payload":"{i}","nested":["label":"row.{i}"]],
            ["type":"image","rect":[0,0,1,1],"repeat":200,"src":"module:prewarm.{i}"]
        ]]]]))
        snapshot=["acnh.ready":1,"total":3,"show.0":1,"show.1":1,"show.2":0,"show.3":1,"shift.1":5,"icon.3":"module:first"]
        model.poll()
        let initial=EdenFrame(model:model,manifest:changingManifest,local:[:])
        assert(initial.nodes.count==2 && initial.nodes[1].rect.minX==35 && initial.nodes[1].payload==1)
        assert(initial.source(initial.nodes[1])=="module:first" && (initial.nodes[1].data["nested"] as? [String:String])?["label"]=="row.1")
        snapshot["total"]=99;snapshot["show.0"]=0;snapshot["show.2"]=1;snapshot["icon.3"]="module:second";model.poll()
        let changed=EdenFrame(model:model,manifest:changingManifest,local:["shift.1":11])
        assert(changed.nodes.map(\.payload)==[1,2,3] && changed.nodes[0].rect.minX==41)
        assert(changed.source(changed.nodes[0])=="module:second" && initial.source(initial.nodes[1])=="module:first")
        assert(changed.hit(CGPoint(x:42,y:5))?.payload==1 && initial.hit(CGPoint(x:1,y:5))?.payload==0)
        snapshot["total"] = -1;model.poll()
        assert(EdenFrame(model:model,manifest:changingManifest,local:[:]).nodes.isEmpty)
        let dockManifest=EdenManifest(data:try! JSONSerialization.data(withJSONObject:["pages":[["id":"map","widgets":[
            ["type":"rect","rect":[10,12,1216,948]],
            ["type":"image","rect":[742,966,450,66],"src":"module:placeholder"],
            ["type":"image","rect":[8,966,1224,102],"src":"module:acnh/ui/dock?w=1224&h=102"],
            ["type":"rect","rect":[16,970,201,102],"on_tap":"tab.map"]
        ]]]]))
        let dockFrame=EdenFrame(model:model,manifest:dockManifest,local:[:])
        let dock=dockFrame.sections(dockFrame.nodes)
        assert(dock.body.map(\.id)==[0] && dock.footer.map(\.id)==[512,768])
        assert(dock.footer.filter(\.isDockArtwork).map(\.id)==[512])
        let curved=EdenSurfaceLayout(CGSize(width:669,height:475.5),controls:true,
                                    dockInsets:.init(top:0,leading:22,bottom:34,trailing:17))
        assert(curved.footer.maxY==475.5 && curved.footer.height<72)
        let gestureEdge=curved.footer.maxY-curved.navControls.maxY
        assert(gestureEdge>=8 && gestureEdge<=11)
        assert(abs((curved.navArt.minY-curved.footer.minY)-(curved.footer.maxY-curved.navArt.maxY))<0.00001)
        assert(curved.navControls.minX>=22 && curved.navControls.maxX<=652.00001)
        assert(curved.navControls.height>=44 && !curved.body.intersects(curved.navControls))
        for x in [0.5,334.5,668.5] {
            let bottom=CGPoint(x:x,y:475)
            assert(curved.dockShape.contains(bottom) && !curved.touchShape.contains(bottom))
        }
        assert(!curved.dockShape.contains(CGPoint(x:0.5,y:curved.footer.minY+0.5)))
        assert(curved.dockShape.contains(CGPoint(x:334.5,y:curved.footer.minY+0.5)))
        assert(curved.touchShape.contains(CGPoint(x:curved.navControls.midX,y:curved.navControls.maxY-0.5)))
        assert(curved.tapPoint(CGPoint(x:curved.navControls.midX,y:curved.navControls.maxY-0.5)).y==1024)
        let bodyMask:[String:Any] = ["type":"rect","input_block":true,"bg":"#B03A2B18"]
        for height in [960.0,964.0,968.0] {
            assert(EdenNode(id:0,data:bodyMask,rect:CGRect(x:0,y:0,width:1240,height:height),clip:nil).coversBody)
        }
        for rect in [CGRect(x:1,y:0,width:1240,height:968),CGRect(x:0,y:1,width:1240,height:968),
                     CGRect(x:0,y:0,width:1239,height:968),CGRect(x:0,y:0,width:1240,height:959),
                     CGRect(x:0,y:0,width:1240,height:1080)] {
            assert(!EdenNode(id:0,data:bodyMask,rect:rect,clip:nil).coversBody)
        }
        let fullBody=CGRect(x:0,y:0,width:1240,height:968)
        for data:[String:Any] in [["type":"image","input_block":true],["type":"rect"],["type":"rect","input_block":false]] {
            assert(!EdenNode(id:0,data:data,rect:fullBody,clip:nil).coversBody)
        }
        assert(!EdenNode(id:0,data:bodyMask,rect:fullBody,clip:fullBody).coversBody)
        let wallpaper=EdenNode(id:0,data:["type":"image"],rect:CGRect(x:0,y:0,width:1240,height:1080),clip:nil)
        let panel=EdenNode(id:1,data:["type":"image"],rect:CGRect(x:12,y:12,width:1216,height:948),clip:nil)
        let scrim=EdenNode(id:2,data:bodyMask,rect:fullBody,clip:nil)
        let border=EdenNode(id:3,data:["type":"image","rect":[12,12,1216,948],
                                     "src":"module:acnh/ui/panel/map?w=1216&h=948"],
                            rect:CGRect(x:12,y:12,width:1316,height:948),clip:nil)
        let shadow=EdenNode(id:4,data:["type":"image","rect":[12,18,1216,948],
                                     "src":"module:acnh/ui/card?w=1216&h=948&r=46&c=04554f50"],
                            rect:CGRect(x:12,y:18,width:1316,height:948),clip:nil)
        for size in [CGSize(width:834,height:690),CGSize(width:1024,height:750),CGSize(width:669,height:475.5),CGSize(width:500,height:420),CGSize(width:393,height:538),CGSize(width:402,height:552),CGSize(width:430,height:597)] {
            let l=EdenSurfaceLayout(size);assert(l.body.width==size.width && l.footer.maxY==size.height)
            assert(l.footer.width==size.width && !l.body.intersects(l.footer))
            let gap=CGPoint(x:size.width/2,y:(l.body.maxY+l.footer.minY)/2)
            assert(l.footer.minY-l.body.maxY>6 && !l.touchShape.contains(gap))
            assert(l.touchShape.contains(CGPoint(x:size.width/2,y:l.footer.midY)))
            assert(l.touchShape.contains(CGPoint(x:size.width/2,y:l.body.midY)))
            let original=CGPoint(x:600,y:1010),screen=CGPoint(x:l.navOffset.x+original.x*l.navScale,y:l.navOffset.y+original.y*l.navScale)
            let roundTrip=l.point(screen);assert(abs(roundTrip.x-original.x)<0.00001 && abs(roundTrip.y-original.y)<0.00001)
            // Both edges of a physical footer cell reach its authored button;
            // tapping the original artwork alone left compact-width padding dead.
            for y in [l.footer.minY+0.5,l.footer.maxY-0.5] {
                let p=l.tapPoint(CGPoint(x:size.width/2,y:y))
                assert(abs(p.x-620)<0.00001 && p.y==1024)
            }
            let body=CGPoint(x:50,y:l.body.midY)
            assert(l.tapPoint(body)==l.point(body))
            let reserved=EdenSurfaceLayout(size,controls:true)
            let connected=EdenSurfaceLayout(size,expand:true)
            for layout in [reserved,connected] {
                let layers=layout.bodyArtwork([wallpaper,border,shadow,panel,scrim])
                assert(layers.background?.id==wallpaper.id && layers.content.map(\.id)==[panel.id,scrim.id])
            }
            assert(connected.content==connected.body && connected.footer==reserved.footer)
            assert(connected.bodyArtwork([panel]).background==nil)
            for page in ["map","critters","diy"] {
                let draw=EdenSurfaceLayout.wallpaperRect("module:acnh/bg/0/"+page,size:size)
                assert(abs(draw.minX+64*draw.width/1240)<0.00001)
                assert(abs(draw.minY+64*draw.height/1080)<0.00001)
                assert(abs(draw.minX+1176*draw.width/1240-size.width)<0.00001)
                assert(abs(draw.minY+908*draw.height/1080-size.height)<0.00001)
            }
            assert(EdenSurfaceLayout.wallpaperRect("module:acnh/bg/1/all",size:size)==CGRect(origin:.zero,size:size))
            let art=CGRect(x:reserved.bodyOffset.x,y:reserved.bodyOffset.y,width:1240*reserved.bodyScale,height:968*reserved.bodyScale)
            assert(reserved.content.insetBy(dx:-0.0001,dy:-0.0001).contains(art))
            assert(abs(art.midY-reserved.content.midY)<0.00001)
            assert(!reserved.left.intersects(reserved.content) && !reserved.right.intersects(reserved.content))
            assert(reserved.body==l.body && reserved.footer==l.footer)
            assert(reserved.left.maxY==l.body.maxY && reserved.right.maxY==l.body.maxY)
            let item=CGPoint(x:320,y:240)
            let itemOnScreen=CGPoint(x:reserved.bodyOffset.x+item.x*reserved.bodyScale,y:reserved.bodyOffset.y+item.y*reserved.bodyScale)
            let itemBack=reserved.tapPoint(itemOnScreen)
            assert(abs(itemBack.x-item.x)<0.00001 && abs(itemBack.y-item.y)<0.00001)
            let oldScale=min(size.width/1240,l.body.height/968)
            assert(abs(l.bodyScale-oldScale)<0.00001) // Desktop/full-content layout is retained.
            for layout in [l,reserved] {
                assert(abs(layout.bodyDistance(CGSize(width:3*layout.bodyScale,height:4*layout.bodyScale))-5)<0.00001)
                let cover=layout.bodyCoverRect
                let physical=CGRect(x:layout.bodyOffset.x+cover.minX*layout.bodyScale,
                                    y:layout.bodyOffset.y+cover.minY*layout.bodyScale,
                                    width:cover.width*layout.bodyScale,height:cover.height*layout.bodyScale)
                assert(abs(physical.minX-layout.body.minX)<0.00001 && abs(physical.minY-layout.body.minY)<0.00001)
                assert(abs(physical.maxX-layout.body.maxX)<0.00001 && abs(physical.maxY-layout.body.maxY)<0.00001)
                assert(physical.maxY<=layout.footer.minY+0.00001)
                assert(cover.width>=1240-0.00001 && cover.height>=968-0.00001)
            }
        }
        let scrollManifest=EdenManifest(data:try! JSONSerialization.data(withJSONObject:["pages":[["id":"diy","scrolls":[["id":"diy","rect":[0,0,200,100],"show_bind":"unblocked","count_bind":"count","row_h":80,"cols":2,"bar_w":12,"bar":"#FF112233","bar_track":"#FF445566"]],"widgets":[["type":"rect","rect":[0,0,40,40],"scroll":"diy","on_tap":"recipe"],["type":"rect","rect":[0,0,200,100],"input_block":true,"on_tap":"overlay"]]]]]))
        snapshot=["acnh.ready":1,"count":50,"unblocked":1];model.select(.diy)
        let scrolling=EdenFrame(model:model,manifest:scrollManifest,local:["@scroll:diy":99999])
        let bars=scrolling.nodes.filter{$0.data["apple_scrollbar"] as? String=="diy"}
        assert(bars.count==2 && scrolling.nodes.last?.action=="overlay")
        assert(bars.allSatisfy{$0.rect.maxY<=100 && $0.rect.minY>=0 && $0.clip != nil})
        snapshot["unblocked"]=0;model.poll()
        let covered=EdenFrame(model:model,manifest:scrollManifest,local:[:])
        assert(covered.scrolls.isEmpty && covered.nodes.count==1 && covered.nodes[0].action=="overlay")
        try checkControllerScroll(manifestURL: URL(fileURLWithPath: CommandLine.arguments[1]))
        var reads=0
        let idle=CompanionModel(reader:{reads+=1;return ["acnh.ready":1,"island.name":"Unchanged"]},sender:{_,_ in},images:{_,done in done(nil,0,0)})
        var redraws=0;let observation=idle.objectWillChange.sink{redraws+=1}
        for _ in 0..<10{idle.poll()};assert(redraws==0)
        idle.visible(false);let hiddenReads=reads;for _ in 0..<10{idle.poll()};assert(reads==hiddenReads)
        idle.visible(true);assert(reads>hiddenReads);withExtendedLifetime(observation){}
        idle.visible(false);let stoppedReads=reads
        idle.setPresentation(controlsHidden:true,physicalController:false,presented:false)
        assert(reads==stoppedReads && idle.controlsHidden && !idle.presented)
        idle.setPresentation(controlsHidden:false,physicalController:true,presented:true)
        assert(reads==stoppedReads+1 && !idle.controlsHidden && idle.externalController && idle.presented)
        for _ in 0..<100{idle.setPresentation(controlsHidden:false,physicalController:true,presented:true)}
        assert(reads==stoppedReads+1) // Controller/artwork updates do not restart polling.
        print("Companion efficiency: unchanged data emits no redraw and hidden model performs no reads; covered DIY lists and scrollbar layering passed")
        print("Eden manifest: expression precedence, lazy derived values, visibility, repeats and hit testing passed")
        var pushReads=0,remoteActions:[Int64]=[]
        let remote=CompanionModel(reader:{pushReads+=1;return ["acnh.ready":1]},sender:{name,value in if name=="ui_open"{remoteActions.append(value)}},images:{_,done in done(nil,0,0)},polling:false)
        remote.remoteMode=true
        let initialReads=pushReads
        try await Task.sleep(for:.milliseconds(450))
        assert(pushReads==initialReads,"Remote snapshots are pushed; an idle companion must not poll again")
        remote.poll();assert(pushReads==initialReads+1 && remote.ready)
        remote.select(.critters);remote.select(.phone)
        assert(remote.page == .critters && remoteActions==[3],"The remote dock exposes only supported pages")
        remote.remotePages=[1,2,3,4];remote.select(.diy)
        assert(remote.page == .diy && remoteActions==[3,4])
        remote.select(.phone);assert(remote.page == .diy && remoteActions==[3,4])
        remote.visible(false)
        print("companion model: live pages, map coordinates, price slots, rewards, native text and pushed remote snapshots passed")
    }

    @MainActor static func checkControllerScroll(manifestURL: URL) throws {
        let manifest = EdenManifest(data: try Data(contentsOf: manifestURL))
        let pages: [(page: CompanionPage, list: String, action: String, count: Int)] = [
            (.critters, "crit", "crit_sel", 80), (.diy, "diy", "diy_sel", 96)
        ]
        let sizes = [CGSize(width: 1024, height: 683), CGSize(width: 669, height: 475.5)]
        for (page, list, action, count) in pages {
            var snapshot: [String: Any] = ["acnh.ready": 1, "\(list).n": count]
            if page == .critters {
                for slot in 0..<count { snapshot["crit.\(slot).state"] = 2 }
            }
            let model = CompanionModel(reader: { snapshot }, sender: { _, _ in })
            model.select(page)
            model.setPresentation(controlsHidden: true, physicalController: true, presented: true)
            for size in sizes {
                let layout = EdenSurfaceLayout(size, expand: model.externalController)
                assert(layout.extraWidth > 0)
                snapshot["\(list).sel"] = 0
                model.poll()
                let initial = EdenFrame(model: model, manifest: manifest, local: [:], extraWidth: layout.extraWidth)
                let spec = initial.scrolls.first!
                let viewport = initial.scrollRect(spec)
                let columns = Int(initial.bindings.value(spec["cols"]))
                let rowHeight = initial.bindings.value(spec["row_h"])
                let limit = EdenFrame.scrollLimit(spec, initial.bindings)
                let firstRow = initial.nodes.filter { $0.data["scroll"] as? String == list && $0.id % 256 < columns }
                let columnX = Dictionary(uniqueKeysWithValues: firstRow.map { ($0.id, $0.rect.minX) })
                assert(firstRow.filter { $0.action == action }.count == columns && limit > rowHeight)

                let scrollOffsets = Array(stride(from: 0.0, to: limit, by: rowHeight / 2)) + [limit, limit / 4, 0]
                for offset in scrollOffsets {
                    let lastFullRow = min((count - 1) / columns, Int((offset + viewport.height) / rowHeight) - 1)
                    snapshot["\(list).sel"] = lastFullRow * columns
                    model.poll()
                    let local = ["@scroll:" + list: offset / initial.scrollScale(list)]
                    let frame = EdenFrame(model: model, manifest: manifest, local: local, extraWidth: layout.extraWidth)
                    let rows = frame.nodes.filter { $0.data["scroll"] as? String == list }
                    for node in rows {
                        let column = (node.id % 256) % columns
                        let firstRowID = (node.id / 256) * 256 + column
                        assert(node.clip == viewport)
                        assert(abs(node.rect.minX - columnX[firstRowID]!) < 0.001,
                               "\(page) item \(node.id % 256) shifted sideways at scroll offset \(offset)")
                    }
                    let cells = rows.filter { $0.action == action }
                    assert(!cells.isEmpty)
                    if offset == limit { assert(cells.last?.payload == count - 1) }
                    let bars = frame.nodes.filter { $0.data["apple_scrollbar"] as? String == list }
                    assert(bars.count == 2 && bars.allSatisfy { $0.clip == viewport && $0.rect.maxX == viewport.maxX })
                    if offset == limit { assert(abs(bars[1].rect.maxY - viewport.maxY) < 0.001) }
                    for cell in cells {
                        let visible = cell.rect.intersection(viewport)
                        let point = CGPoint(x: layout.bodyOffset.x + visible.midX * layout.bodyScale,
                                            y: layout.bodyOffset.y + visible.midY * layout.bodyScale)
                        assert(frame.hit(layout.tapPoint(point))?.id == cell.id)
                    }
                }
            }
        }
        print("Controller scroll: Critterpedia and DIY keep artwork and touch targets aligned through every row")
    }
}
