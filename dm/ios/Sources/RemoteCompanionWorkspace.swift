// SPDX-License-Identifier: GPL-3.0-or-later
#if os(iOS)
import SwiftUI
import UIKit

enum RemotePalette{
    // The authored Eden interface's paper, ink and calibrated dock colors.
    static let paper=Color(red:1,green:241.0/255,blue:195.0/255)
    static let panel=Color(red:246.0/255,green:240.0/255,blue:210.0/255)
    static let green=Color(red:4.0/255,green:85.0/255,blue:79.0/255)
    static let mint=Color(red:219.0/255,green:230.0/255,blue:200.0/255)
    static let ink=Color(red:65.0/255,green:50.0/255,blue:35.0/255)
    static let muted=Color(red:116.0/255,green:97.0/255,blue:68.0/255)
    static let amber=Color(red:130.0/255,green:97.0/255,blue:16.0/255)
}
private enum RemoteOriginalSkin{
    static let backgrounds:[Int:String]={
        let names=["map","bag","critters","diy"]
        return Dictionary(uniqueKeysWithValues:names.enumerated().compactMap{index,name in
            guard let widgets=EdenManifest.shared.pages[name]?["widgets"]as? [[String:Any]],let key=widgets.first?["src"]as? String else{return nil}
            return(index+1,key)
        })
    }()
    static func tabIcon(_ page:CompanionPage)->String{"module:acnh/ui/tabicon/\(page.rawValue-1)?s=58"}
    static let dock="module:acnh/ui/dock?w=1224&h=102"
}
@MainActor private final class RemoteWorkspaceState:ObservableObject{
    @Published var pocketQuery=""
    @Published var critterQuery=""
    @Published var recipeQuery=""
    @Published var pocketFilter=RemotePocketFilter.all
    @Published var critterFilter=RemoteCritterFilter.all
    @Published var recipeFilter=RemoteRecipeFilter.all
    @Published var recipeCategory = -1
    @Published var selectedPocket:Int?
    @Published var pocketAnchor:Int?
    @Published var critterAnchor:Int?
    @Published var recipeAnchor:Int?
    @Published var moving:RemotePocketMove?
    @Published var localNotice=""
    @Published var critterDetail:RemoteCritter?
    @Published var recipeDetail:RemoteRecipe?
    @Published var sortConfirmation=false
    @Published var mapZoom:CGFloat=1
    @Published var mapPan=CGSize.zero
}
private struct RemoteCard:ViewModifier{
    func body(content:Content)->some View{
        content.padding(16).background(RemotePalette.panel,in:RoundedRectangle(cornerRadius:22))
            .overlay(RoundedRectangle(cornerRadius:22).stroke(RemotePalette.green.opacity(0.07),lineWidth:1))
            .shadow(color:RemotePalette.ink.opacity(0.035),radius:12,y:4)
    }
}
private struct RemoteArtworkView:View{
    @ObservedObject var artwork:RemoteCompanionArtwork
    let key:String
    var symbol="leaf"
    var contentMode:ContentMode = .fit
    @State private var heldKey=""
    @State private var heldScope=0
    var body:some View{
        Group{
            if let image=artwork.image(key){Image(decorative:image,scale:1).resizable().interpolation(.high).aspectRatio(contentMode:contentMode)}
            else{Image(systemName:symbol).resizable().scaledToFit().padding(12).foregroundStyle(RemotePalette.green.opacity(0.2))}
        }.accessibilityHidden(true)
        .onAppear{hold(key)}
        .onChange(of:key){_,value in hold(value)}
        .onDisappear{artwork.release(heldKey,scope:heldScope);heldKey=""}
    }
    private func hold(_ value:String){
        if heldKey==value,heldScope==artwork.generation{return}
        if !heldKey.isEmpty{artwork.release(heldKey,scope:heldScope)}
        heldKey=value;heldScope=artwork.generation;artwork.retain(value)
    }
}
private struct RemoteOriginalBackdrop:View{
    let artwork:RemoteCompanionArtwork
    let key:String
    var body:some View{GeometryReader{g in RemoteArtworkView(artwork:artwork,key:key,contentMode:.fill).frame(width:g.size.width,height:g.size.height).clipped()}.background(RemotePalette.paper).allowsHitTesting(false).accessibilityHidden(true)}
}
private struct RemoteSearch:View{
    let title:String,id:String
    @Binding var text:String
    @FocusState private var focused:Bool
    var body:some View{
        HStack(spacing:10){Image(systemName:"magnifyingglass").foregroundStyle(RemotePalette.muted)
            TextField(remoteCompanionText(title),text:$text).textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused).submitLabel(.search).onSubmit{focused=false}.accessibilityIdentifier(id)
            if !text.isEmpty{Button{text=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(RemotePalette.muted)}.accessibilityLabel(remoteCompanionText("Clear search"))}
        }.padding(12).background(RemotePalette.panel,in:RoundedRectangle(cornerRadius:24))
    }
}
private struct RemoteBadge:View{
    let title:String,symbol:String
    var warm=false
    var body:some View{Label(remoteCompanionText(title),systemImage:symbol).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal,9).padding(.vertical,5).foregroundStyle(warm ? RemotePalette.amber:RemotePalette.green).background(warm ? Color.orange.opacity(0.1):RemotePalette.mint,in:Capsule())}
}
private struct RemoteEmpty:View{
    let title:String,subtitle:String,symbol:String
    var body:some View{VStack(spacing:12){Image(systemName:symbol).font(.system(size:32)).foregroundStyle(RemotePalette.green.opacity(0.6));Text(remoteCompanionText(title)).font(.headline);Text(remoteCompanionText(subtitle)).font(.callout).foregroundStyle(RemotePalette.muted).multilineTextAlignment(.center)}.padding(.vertical,40).frame(maxWidth:.infinity)}
}
private struct RemoteFilterStrip<T:Hashable>:View{
    let values:[T]
    @Binding var selection:T
    let title:(T)->String
    var body:some View{ScrollView(.horizontal){HStack(spacing:8){ForEach(values,id:\.self){value in
        Button{selection=value}label:{Text(remoteCompanionText(title(value))).font(.caption.weight(.semibold)).padding(.horizontal,13).frame(minHeight:44).foregroundStyle(selection==value ? .white:RemotePalette.green).background(selection==value ? RemotePalette.green:RemotePalette.panel,in:Capsule())}
            .buttonStyle(.plain).accessibilityAddTraits(selection==value ? .isSelected:[])
    }}}.scrollIndicators(.hidden)}
}

@MainActor struct RemoteCompanionWorkspace:View{
    @ObservedObject var model:CompanionModel
    @ObservedObject var connection:RemoteCompanionConnection
    let artwork:RemoteCompanionArtwork
    @StateObject private var state=RemoteWorkspaceState()
    private var pages:[CompanionPage]{[.map,.bag,.critters,.diy].filter{connection.supportedPages.contains($0.rawValue)}}
    private var catalog:RemoteCompanionCatalog{RemoteCompanionCatalog(model.values)}
    var body:some View{
        #if DEBUG
        let _ = {RemoteCompanionDiagnostics.workspaceBodies+=1}()
        #endif
        GeometryReader{geometry in
            let wide=geometry.size.width>geometry.size.height && geometry.size.width>620
            HStack(spacing:0){
                if wide{navigation(vertical:true).frame(width:88).padding(.leading,8)}
                VStack(alignment:.leading,spacing:12){
                    HStack(alignment:.firstTextBaseline){
                        VStack(alignment:.leading,spacing:4){Text(model.page.title).font(.system(size:27,weight:.bold,design:.rounded));if !model.islandName.isEmpty{Text(model.islandName).font(.caption).foregroundStyle(RemotePalette.muted)}}
                        Spacer()
                        if !connection.snapshotIsFresh{ProgressView().controlSize(.small)}
                    }
                    if !connection.snapshotIsFresh{
                        Label(remoteCompanionText(connection.phase == .connected ? "Refreshing from the game device…":"Offline. Showing the last view."),systemImage:connection.phase == .connected ? "arrow.triangle.2.circlepath":"wifi.slash").font(.caption).foregroundStyle(RemotePalette.amber).accessibilityIdentifier("remote.stale-banner")
                    }
                    if model.number("host.unsupported") != 0 || model.number("module_error") != 0{RemoteEmpty(title:"Companion data is unavailable",subtitle:"The current game build cannot provide companion data.",symbol:"exclamationmark.circle")}
                    else if model.number("scene.title") != 0{RemoteEmpty(title:"Enter your island on the game device",subtitle:"Press A on the game device to continue.",symbol:"play.circle")}
                    else if !model.ready{loading}
                    else{pageContent(wide:wide)}
                }.padding(.horizontal,16).padding(.top,12).frame(maxWidth:1100,maxHeight:.infinity,alignment:.top).frame(maxWidth:.infinity)
            }
            .safeAreaInset(edge:.bottom,spacing:0){if !wide{navigation(vertical:false).padding(.horizontal,12).padding(.vertical,8).background(RemotePalette.paper)}}
        }.background(RemoteOriginalBackdrop(artwork:artwork,key:RemoteOriginalSkin.backgrounds[model.page.rawValue] ?? "").ignoresSafeArea()).foregroundStyle(RemotePalette.ink).tint(RemotePalette.green).fontDesign(.rounded)
        .sheet(item:$state.critterDetail){entry in critterDetail(entry)}
        .sheet(item:$state.recipeDetail){entry in recipeDetail(entry)}
        .confirmationDialog(remoteCompanionText("Sort pockets on the game device?"),isPresented:$state.sortConfirmation,titleVisibility:.visible){Button(remoteCompanionText("Sort pockets")){model.action("bag_sort",0)};Button(remoteCompanionText("Cancel"),role:.cancel){}}
        .onChange(of:connection.snapshotIsFresh){_,fresh in
            if !fresh{state.moving=nil}
            else if let entry=state.recipeDetail{requestRecipe(entry)}
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)){_ in artwork.trim()}
        .onChange(of:connection.operationStatus){_,_ in state.localNotice=""}
    }
    @ViewBuilder private func navigation(vertical:Bool)->some View{
        if vertical{VStack(spacing:12){Spacer();ForEach(pages,id:\.rawValue){page in tab(page,vertical:true)};Spacer()}}
        else{HStack(spacing:4){ForEach(pages,id:\.rawValue){page in tab(page,vertical:false)}}.background(RemoteOriginalBackdrop(artwork:artwork,key:RemoteOriginalSkin.dock).clipShape(RoundedRectangle(cornerRadius:25)))}
    }
    private func tab(_ page:CompanionPage,vertical:Bool)->some View{
        Button{state.moving=nil;model.select(page)}label:{VStack(spacing:5){RemoteArtworkView(artwork:artwork,key:RemoteOriginalSkin.tabIcon(page),symbol:page.symbol).frame(width:28,height:28);Text(page.title).font(.caption2.weight(.semibold)).lineLimit(1)}.frame(maxWidth:.infinity).frame(height:64).foregroundStyle(model.page==page ? RemotePalette.ink:RemotePalette.muted).background(model.page==page ? RemotePalette.mint:.clear,in:RoundedRectangle(cornerRadius:22))}
            .buttonStyle(.plain).disabled(connection.operationPending && connection.phase == .connected)
            .accessibilityIdentifier("remote.tab.\(page.rawValue)").accessibilityAddTraits(model.page==page ? .isSelected:[])
    }
    private var loading:some View{
        ScrollView{VStack(spacing:16){HStack{ProgressView();Text(remoteCompanionText("Waiting for the host game to load…")).font(.callout)}.padding(.vertical,20)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:90))],spacing:12){ForEach(0..<9,id:\.self){_ in RoundedRectangle(cornerRadius:18).fill(RemotePalette.mint.opacity(0.5)).frame(height:100)}}
        }}
    }
    @ViewBuilder private func pageContent(wide:Bool)->some View{
        switch model.page{
        case .map:mapPage(wide:wide)
        case .bag:pocketPage(wide:wide)
        case .critters:critterPage
        case .diy:diyPage
        default:EmptyView()
        }
    }
    private func pocketPage(wide:Bool)->some View{
        let all=catalog.pockets
        let rows=all.filter{state.moving != nil || ($0.matches(state.pocketFilter) && RemoteCompanionCatalog.matches($0.name,state.pocketQuery))}
        let canWrite=connection.snapshotIsFresh && catalog.number("bag.can_write") != 0 && catalog.number("bag.busy")==0 && !connection.operationPending
        let selected=all.first{$0.id==state.selectedPocket && !$0.empty && state.moving==nil}
        let grid=ScrollView{
            if rows.isEmpty{RemoteEmpty(title:"No matching items",subtitle:"Try another search or filter.",symbol:"magnifyingglass")}
            LazyVGrid(columns:[GridItem(.adaptive(minimum:82,maximum:125),spacing:8)],spacing:10){ForEach(rows){item in pocketCell(item,canWrite:canWrite)}}.scrollTargetLayout().padding(.bottom,16)
        }.scrollPosition(id:$state.pocketAnchor).scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
        return VStack(spacing:12){
            HStack{Text("\(all.filter{!$0.empty}.count) / \(all.count)").font(.subheadline.weight(.semibold)).foregroundStyle(RemotePalette.muted);Spacer();Button{state.sortConfirmation=true}label:{Label(remoteCompanionText("Sort pockets"),systemImage:"arrow.up.arrow.down").font(.subheadline.weight(.semibold))}.disabled(!canWrite).accessibilityIdentifier("remote.bag.sort")}
            RemoteSearch(title:"Search items",id:"remote.bag.search",text:$state.pocketQuery)
            RemoteFilterStrip(values:connection.catalogVersion>0 ? RemotePocketFilter.allCases:[.all,.favorites,.empty],selection:$state.pocketFilter,title:{$0.title})
            if let moving=state.moving{
                HStack{Text(remoteCompanionText("Choose a destination. An occupied slot swaps the items.")).font(.caption);Spacer();Button(remoteCompanionText("Cancel")){state.moving=nil}}.padding(12).background(RemotePalette.mint,in:RoundedRectangle(cornerRadius:14)).accessibilityIdentifier("remote.bag.move-hint")
                .id(moving.slot)
            }
            if wide{HStack(alignment:.top,spacing:14){grid;if let selected{pocketDetails(selected,canWrite:canWrite,wide:true).frame(width:190)}}}
            else{grid;if let selected{pocketDetails(selected,canWrite:canWrite,wide:false)}}
            let notice=state.localNotice.isEmpty ? connection.operationStatus:state.localNotice
            if !notice.isEmpty{Text(remoteCompanionText(notice)).font(.caption).foregroundStyle(RemotePalette.green).accessibilityIdentifier("remote.operation-status")}
        }.onChange(of:state.pocketQuery){_,_ in state.pocketAnchor=nil}.onChange(of:state.pocketFilter){_,_ in state.pocketAnchor=nil}
    }
    @ViewBuilder private func pocketDetails(_ item:RemotePocket,canWrite:Bool,wide:Bool)->some View{
        if wide{VStack(alignment:.leading,spacing:14){RemoteArtworkView(artwork:artwork,key:item.icon).frame(height:62).frame(maxWidth:.infinity);Text(item.name).font(.headline);Text(remoteCompanionText("Quantity")+" · \(item.count)").font(.caption).foregroundStyle(RemotePalette.muted);moveButton(item,canWrite:canWrite)}.modifier(RemoteCard())}
        else{HStack(spacing:14){RemoteArtworkView(artwork:artwork,key:item.icon).frame(width:44,height:44);VStack(alignment:.leading,spacing:5){Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2);Text(remoteCompanionText("Quantity")+" · \(item.count)").font(.caption).foregroundStyle(RemotePalette.muted)};Spacer();moveButton(item,canWrite:canWrite)}.modifier(RemoteCard())}
    }
    private func moveButton(_ item:RemotePocket,canWrite:Bool)->some View{
        Button(remoteCompanionText("Move")){state.localNotice="";state.moving=RemotePocketMove(slot:item.id,token:item.token,epoch:connection.epoch)}.buttonStyle(.borderedProminent).foregroundStyle(.white).controlSize(.large).disabled(!canWrite).accessibilityIdentifier("remote.bag.move")
    }
    private func pocketCell(_ item:RemotePocket,canWrite:Bool)->some View{
        Button{
            if let moving=state.moving{move(moving,to:item.id)}
            else{state.selectedPocket=item.empty ? nil:item.id}
        }label:{VStack(spacing:6){
            ZStack(alignment:.bottomTrailing){RemoteArtworkView(artwork:artwork,key:item.icon,symbol:item.empty ? "plus":"leaf").frame(height:48)
                if item.count>1{Text("\(item.count)").font(.caption2.bold()).padding(.horizontal,5).padding(.vertical,2).background(RemotePalette.mint,in:Capsule())}}
            Text(item.empty ? remoteCompanionText("Empty slot"):item.name).font(.system(size:12,weight:.medium)).lineLimit(2).frame(height:31)
            HStack{Text(String(format:"%02d",item.id+1));Spacer();if item.favorite{Image(systemName:"star.fill")}}.font(.system(size:9,weight:.medium)).foregroundStyle(RemotePalette.muted)
        }.padding(9).frame(maxWidth:.infinity).background(state.selectedPocket==item.id ? RemotePalette.mint:RemotePalette.panel,in:RoundedRectangle(cornerRadius:17)).overlay(RoundedRectangle(cornerRadius:17).stroke(state.moving?.slot==item.id ? RemotePalette.green:Color.clear,lineWidth:2))}
        .buttonStyle(.plain).foregroundStyle(RemotePalette.ink).accessibilityIdentifier("remote.bag.slot.\(item.id)")
        .draggable(RemotePocketMove(slot:item.id,token:item.token,epoch:connection.epoch).payload)
        .dropDestination(for:String.self){items,_ in
            guard canWrite,items.count==1,let payload=items.first,let moving=RemotePocketMove(payload:payload)else{return false}
            return move(moving,to:item.id)
        }
    }
    @discardableResult private func move(_ moving:RemotePocketMove,to slot:Int)->Bool{
        guard connection.snapshotIsFresh,!connection.operationPending,moving.epoch==connection.epoch,moving.slot != slot else{state.moving=nil;state.localNotice="Pockets changed. Select the item again.";return false}
        let accepted=model.movePocket(from:moving.slot,to:slot,expected:moving.token);state.moving=nil
        state.localNotice=accepted ? "Move sent. Waiting for the game device…":"Pockets changed. Select the item again."
        if accepted{state.selectedPocket=slot};return accepted
    }
    private var critterPage:some View{
        let all=catalog.critters
        let rows=all.filter{$0.matches(state.critterFilter) && RemoteCompanionCatalog.matches($0.name,state.critterQuery)}
        return VStack(spacing:12){
            HStack(spacing:8){ForEach(0..<3,id:\.self){kind in
                Button{state.critterAnchor=nil;model.action("crit_kind",kind)}label:{Label(remoteCompanionText(["Insects","Fish","Sea creatures"][kind]),systemImage:["ladybug","fish","water.waves"][kind]).font(.caption.weight(.semibold)).frame(maxWidth:.infinity).padding(.vertical,10).foregroundStyle(catalog.number("crit.kind")==kind ? .white:RemotePalette.green).background(catalog.number("crit.kind")==kind ? RemotePalette.green:RemotePalette.panel,in:RoundedRectangle(cornerRadius:14))}
                    .buttonStyle(.plain).disabled(!connection.snapshotIsFresh).accessibilityIdentifier("remote.crit.kind.\(kind)")
            }}
            HStack{Label("\(catalog.number("crit.caught")) / \(catalog.number("crit.total"))",systemImage:"checkmark.circle");Spacer();Label("\(catalog.number("crit.donated"))",systemImage:"building.columns")}.font(.caption).foregroundStyle(RemotePalette.muted)
            RemoteSearch(title:"Search Critterpedia",id:"remote.crit.search",text:$state.critterQuery)
            RemoteFilterStrip(values:RemoteCritterFilter.allCases,selection:$state.critterFilter,title:{$0.title})
            if connection.catalogVersion==0{Text(remoteCompanionText("Update the game device for names, availability filters and DIY.")).font(.caption).foregroundStyle(RemotePalette.amber)}
            ScrollView{LazyVGrid(columns:[GridItem(.adaptive(minimum:100,maximum:170),spacing:10,alignment:.top)],spacing:10){
                ForEach(rows){entry in Button{state.critterDetail=entry}label:{VStack(alignment:.leading,spacing:8){
                    RemoteArtworkView(artwork:artwork,key:entry.icon,symbol:"fish").frame(height:65).frame(maxWidth:.infinity)
                    Text(entry.name.isEmpty ? remoteCompanionText("Unidentified entry"):entry.name).font(.subheadline.weight(.semibold)).lineLimit(2).fixedSize(horizontal:false,vertical:true).frame(minHeight:44,alignment:.top)
                    HStack(spacing:5){Image(systemName:entry.donated ? "building.columns.fill":entry.caught ? "checkmark.circle.fill":"circle.dashed");Text(remoteCompanionText(entry.donated ? "Donated":entry.caught ? "Caught":"Not caught"))}.font(.caption2).foregroundStyle(RemotePalette.muted)
                    RemoteBadge(title:"Available now",symbol:"clock").frame(minHeight:26,alignment:.leading).opacity(entry.active ? 1:0).accessibilityHidden(!entry.active)
                }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(RemotePalette.panel,in:RoundedRectangle(cornerRadius:19))}.buttonStyle(.plain).accessibilityIdentifier("remote.crit.entry.\(entry.id)")}
            }.scrollTargetLayout().padding(.bottom,16)
                if rows.isEmpty{RemoteEmpty(title:"No matching critters",subtitle:"Try another search or filter.",symbol:"fish")}
            }.scrollPosition(id:$state.critterAnchor).scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
        }.onChange(of:state.critterQuery){_,_ in state.critterAnchor=nil}.onChange(of:state.critterFilter){_,_ in state.critterAnchor=nil}
    }
    private var diyPage:some View{
        let all=catalog.recipes
        let rows=all.filter{$0.matches(state.recipeFilter) && (state.recipeCategory<0 || $0.category==state.recipeCategory) && RemoteCompanionCatalog.matches($0.name,state.recipeQuery)}
        let categories=Array(Set(all.map(\.category))).sorted()
        return VStack(spacing:12){
            HStack{Text(remoteCompanionText("Known recipes")+" · \(catalog.number("diy.known"))").font(.caption).foregroundStyle(RemotePalette.muted);Spacer();Menu{
                Button(remoteCompanionText("All categories")){state.recipeCategory = -1}
                ForEach(categories,id:\.self){category in Button(remoteCompanionText(RemoteCompanionCatalog.categoryTitle(category))){state.recipeCategory=category}}
            }label:{Label(remoteCompanionText(state.recipeCategory<0 ? "All categories":RemoteCompanionCatalog.categoryTitle(state.recipeCategory)),systemImage:"line.3.horizontal.decrease").font(.caption.weight(.semibold))}}
            RemoteSearch(title:"Search recipes",id:"remote.diy.search",text:$state.recipeQuery)
            RemoteFilterStrip(values:RemoteRecipeFilter.allCases,selection:$state.recipeFilter,title:{$0.title})
            ScrollView{LazyVStack(spacing:10){ForEach(rows){entry in
                Button{state.recipeDetail=entry;requestRecipe(entry)}label:{HStack(spacing:14){
                    RemoteArtworkView(artwork:artwork,key:entry.icon,symbol:"hammer").frame(width:65,height:65).background(RemotePalette.paper,in:RoundedRectangle(cornerRadius:15))
                    VStack(alignment:.leading,spacing:8){Text(entry.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).lineLimit(2)
                        RemoteBadge(title:entry.craft==1 ? "Pockets ready":entry.craft==2 ? "Collect from storage":"Materials needed",symbol:entry.craft>0 ? "hammer.fill":"shippingbox",warm:entry.craft != 1)
                    };Spacer(minLength:0);if entry.favorite{Image(systemName:"star.fill").foregroundStyle(RemotePalette.amber)};Image(systemName:"chevron.right").font(.caption).foregroundStyle(RemotePalette.muted)
                }.padding(12).background(RemotePalette.panel,in:RoundedRectangle(cornerRadius:19))}.buttonStyle(.plain).accessibilityIdentifier("remote.diy.recipe.\(entry.id)")
            }}.scrollTargetLayout().padding(.bottom,16)
                if rows.isEmpty{RemoteEmpty(title:"No matching recipes",subtitle:all.isEmpty ? "Learn a DIY recipe in the game to see it here.":"Try another search or filter.",symbol:"hammer")}
            }.scrollPosition(id:$state.recipeAnchor).scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
        }.onChange(of:state.recipeQuery){_,_ in state.recipeAnchor=nil}.onChange(of:state.recipeFilter){_,_ in state.recipeAnchor=nil}.onChange(of:state.recipeCategory){_,_ in state.recipeAnchor=nil}
    }
    @ViewBuilder private func mapPage(wide:Bool)->some View{
        let island=RemoteIslandMap(model:model,artwork:artwork,zoom:$state.mapZoom,pan:$state.mapPan).clipShape(RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).stroke(RemotePalette.green.opacity(0.08)))
        if wide{HStack(alignment:.top,spacing:16){island.frame(maxWidth:.infinity,maxHeight:.infinity);ScrollView{mapFacts}.frame(width:210)}}
        else{ScrollView{VStack(alignment:.leading,spacing:16){island;mapFacts}.padding(.bottom,16)}.scrollIndicators(.hidden)}
    }
    private var mapFacts:some View{
        VStack(alignment:.leading,spacing:16){
            HStack{Label(model.text("player.name"),systemImage:"person.crop.circle");Spacer();Text(remoteCompanionText("Pinch to zoom · drag to explore"))}.font(.caption).foregroundStyle(RemotePalette.muted)
            let count=catalog.number("mres.n")
            if count>0{
                VStack(alignment:.leading,spacing:12){Text(remoteCompanionText("Island residents")).font(.headline)
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:120))],alignment:.leading,spacing:12){ForEach(0..<min(18,count),id:\.self){i in
                        HStack(spacing:9){RemoteArtworkView(artwork:artwork,key:model.text("mres.\(i).icon"),symbol:"person.crop.circle").frame(width:34,height:34);Text(model.text("mres.\(i).name")).font(.caption).lineLimit(2)}
                    }}
                }.modifier(RemoteCard())
            }
        }
    }
    private func critterDetail(_ selected:RemoteCritter)->some View{
        let entry=catalog.critters.first(where:{$0.id==selected.id}) ?? selected
        return NavigationStack{ScrollView{VStack(spacing:20){
            RemoteArtworkView(artwork:artwork,key:entry.icon,symbol:"fish").frame(width:150,height:150).padding(20).background(RemotePalette.mint,in:RoundedRectangle(cornerRadius:30))
            Text(entry.name.isEmpty ? remoteCompanionText("Unidentified entry"):entry.name).font(.title2.bold())
            HStack{RemoteBadge(title:entry.caught ? "Caught":"Not caught",symbol:"checkmark.circle");RemoteBadge(title:entry.donated ? "Donated":"Not donated",symbol:"building.columns",warm:!entry.donated)}
            VStack(alignment:.leading,spacing:12){Text(remoteCompanionText("Active hours this month")).font(.headline)
                if entry.availabilityKnown{
                    HStack(spacing:3){ForEach(0..<24,id:\.self){hour in RoundedRectangle(cornerRadius:3).fill(entry.hours & (1<<UInt32(hour)) != 0 ? RemotePalette.green:RemotePalette.mint).frame(height:27)}}
                    HStack{Text("00");Spacer();Text("06");Spacer();Text("12");Spacer();Text("18");Spacer();Text("24")}.font(.caption2.monospacedDigit()).foregroundStyle(RemotePalette.muted)
                    Text(remoteCompanionText(entry.thisMonth ? "Hours follow the island month and hemisphere.":"Not available on this island this month.")).font(.callout).foregroundStyle(RemotePalette.muted)
                }else{Text(remoteCompanionText("Availability is not loaded yet.")).foregroundStyle(RemotePalette.muted)}
            }.modifier(RemoteCard())
        }.padding(22)}.background(RemotePalette.paper).navigationTitle(remoteCompanionText("Critter details")).navigationBarTitleDisplayMode(.inline).toolbar{Button(remoteCompanionText("Done")){state.critterDetail=nil}}}
            .presentationDetents([.medium,.large]).tint(RemotePalette.green)
    }
    private func recipeDetail(_ entry:RemoteRecipe)->some View{
        NavigationStack{ScrollView{VStack(alignment:.leading,spacing:18){
            HStack(spacing:18){RemoteArtworkView(artwork:artwork,key:entry.icon,symbol:"hammer").frame(width:82,height:82);VStack(alignment:.leading,spacing:8){Text(entry.name).font(.title2.bold());Text(remoteCompanionText(RemoteCompanionCatalog.categoryTitle(entry.category))).font(.caption).foregroundStyle(RemotePalette.muted)}}
            if !connection.snapshotIsFresh{RemoteBadge(title:"Offline. Showing the last view.",symbol:"wifi.slash",warm:true)}
            if catalog.number("diy.sel.uid",-1)==entry.uid{
                HStack{Text(remoteCompanionText("Materials")).font(.headline);Spacer();Text(remoteCompanionText("Need / pockets / storage")).font(.caption2).foregroundStyle(RemotePalette.muted)}
                ForEach(catalog.materials){material in
                    HStack(spacing:12){RemoteArtworkView(artwork:artwork,key:material.icon,symbol:"shippingbox").frame(width:40,height:40)
                        VStack(alignment:.leading,spacing:5){Text(material.name).font(.subheadline.weight(.medium));Text(material.missingTotal>0 ? remoteCompanionText("Still needed")+" · \(material.missingTotal)":material.missingFromPockets>0 ? remoteCompanionText("Collect from storage"):remoteCompanionText("Pockets ready")).font(.caption).foregroundStyle(material.missingTotal>0 ? RemotePalette.amber:RemotePalette.green)}
                        Spacer();Text("\(material.need) / \(material.pockets) / \(material.storage)").font(.caption.monospacedDigit()).foregroundStyle(RemotePalette.muted)
                    }.padding(12).background(RemotePalette.panel,in:RoundedRectangle(cornerRadius:16))
                }
            }else{HStack{ProgressView();Text(remoteCompanionText("Reading recipe materials…")).font(.callout)}.padding(.vertical,20)}
            Button{requestRecipe(entry)}label:{Label(remoteCompanionText("Refresh materials"),systemImage:"arrow.clockwise")}.disabled(!connection.snapshotIsFresh).accessibilityIdentifier("remote.diy.refresh")
            Text(remoteCompanionText("Craft on the game device using these materials.")).font(.footnote).foregroundStyle(RemotePalette.muted)
        }.padding(22)}.background(RemotePalette.paper).navigationTitle(remoteCompanionText("Recipe details")).navigationBarTitleDisplayMode(.inline).toolbar{Button(remoteCompanionText("Done")){state.recipeDetail=nil}}}
            .presentationDetents([.large]).tint(RemotePalette.green)
    }
    private func requestRecipe(_ entry:RemoteRecipe){
        guard connection.snapshotIsFresh,let current=catalog.recipes.first(where:{$0.uid==entry.uid})else{return}
        model.action("diy_sel",current.index)
    }
}

@MainActor private struct RemoteIslandMap:View{
    @ObservedObject var model:CompanionModel
    let artwork:RemoteCompanionArtwork
    @Binding var zoom:CGFloat
    @Binding var pan:CGSize
    @State private var zoomStart:CGFloat=1
    @State private var panStart=CGSize.zero
    private var bounds:CGRect{
        guard let areas=(EdenManifest.shared.root["map"]as? [String:Any])?["areas"]as? [String:[String:Any]],let island=areas["island"],let lo=island["min"]as? [Double],let hi=island["max"]as? [Double],lo.count==2,hi.count==2,hi[0]>lo[0],hi[1]>lo[1]else{return CGRect(x:0,y:0,width:1,height:1)}
        return CGRect(x:lo[0],y:lo[1],width:hi[0]-lo[0],height:hi[1]-lo[1])
    }
    var body:some View{
        GeometryReader{g in
            let rect=bounds
            ZStack{
                Color(red:0.83,green:0.91,blue:0.88)
                ZStack(alignment:.topLeading){
                    RemoteArtworkView(artwork:artwork,key:model.text("map.base.key"),symbol:"map").frame(width:g.size.width,height:g.size.height)
                    ForEach(model.markers){marker in
                        RemoteArtworkView(artwork:artwork,key:marker.key).frame(width:max(8,marker.box*g.size.width/rect.width),height:max(8,marker.box*g.size.width/rect.width)).position(point(x:marker.x,z:marker.y,size:g.size,rect:rect))
                    }
                    if model.values["player.x"] != nil,model.values["player.z"] != nil{
                        RemoteArtworkView(artwork:artwork,key:model.text("map.pin.key"),symbol:"location.fill").frame(width:20,height:27).position(point(x:model.decimal("player.x"),z:model.decimal("player.z"),size:g.size,rect:rect)).offset(y:-10)
                    }
                }.scaleEffect(zoom).offset(pan)
            }.clipped().contentShape(Rectangle())
            .gesture(MagnificationGesture().onChanged{value in zoom=min(3,max(1,zoomStart*value));pan=clamp(pan,g.size)}.onEnded{_ in zoomStart=zoom;panStart=pan})
            .simultaneousGesture(DragGesture(minimumDistance:6).onChanged{value in pan=clamp(CGSize(width:panStart.width+value.translation.width,height:panStart.height+value.translation.height),g.size)}.onEnded{_ in panStart=pan})
            .overlay(alignment:.bottomTrailing){Button{zoom=1;zoomStart=1;pan = .zero;panStart = .zero}label:{Image(systemName:"arrow.counterclockwise").font(.subheadline.weight(.semibold)).padding(12).background(.regularMaterial,in:Circle())}.padding(12).accessibilityLabel(remoteCompanionText("Reset map view"))}
        }.aspectRatio(bounds.width/bounds.height,contentMode:.fit)
    }
    private func point(x:Double,z:Double,size:CGSize,rect:CGRect)->CGPoint{CGPoint(x:(x-rect.minX)/rect.width*size.width,y:(rect.maxY+z)/rect.height*size.height)}
    private func clamp(_ value:CGSize,_ size:CGSize)->CGSize{CGSize(width:min(size.width*(zoom-1)/2,max(-size.width*(zoom-1)/2,value.width)),height:min(size.height*(zoom-1)/2,max(-size.height*(zoom-1)/2,value.height)))}
}
#endif
