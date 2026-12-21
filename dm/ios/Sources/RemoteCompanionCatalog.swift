// SPDX-License-Identifier: GPL-3.0-or-later
// Typed, bounded projections of host snapshots. These never inspect guest memory.
import Foundation

enum RemotePocketFilter:Int,CaseIterable {
    case all,tools,wearables,furnishings,stackable,favorites,empty
    var title:String{["All items","Tools","Wearables","Furnishings","Stackable","Tool-ring favorites","Empty slots"][rawValue]}
}
enum RemoteCritterFilter:Int,CaseIterable {
    case all,undonated,uncaught,thisMonth,now
    var title:String{["All entries","Not donated","Not caught","This month","Available now"][rawValue]}
}
enum RemoteRecipeFilter:Int,CaseIterable {
    case all,pockets,storage,notMade,favorites
    var title:String{["All recipes","Pockets ready","Pockets and storage","Not crafted","Favorites"][rawValue]}
}
struct RemotePocket:Identifiable,Equatable {
    let id:Int,name:String,icon:String,count:Int,group:Int,stackMax:Int,favorite:Bool,token:String
    var empty:Bool{count==0}
    func matches(_ filter:RemotePocketFilter)->Bool{
        switch filter{
        case .all:return true
        case .tools:return !empty && group==1
        case .wearables:return !empty && group==2
        case .furnishings:return !empty && group==3
        case .stackable:return !empty && (stackMax>1 || count>1)
        case .favorites:return !empty && favorite
        case .empty:return empty
        }
    }
}
struct RemoteCritter:Identifiable,Equatable {
    let index:Int,uid:Int,kind:Int,name:String,icon:String,state:Int,hours:UInt32,availabilityKnown:Bool,hour:Int
    var id:Int{kind*10000+uid}
    var caught:Bool{state>0}
    var donated:Bool{state==2}
    var thisMonth:Bool{availabilityKnown && hours != 0}
    var active:Bool{availabilityKnown && (0..<24).contains(hour) && hours & (1<<UInt32(hour)) != 0}
    func matches(_ filter:RemoteCritterFilter)->Bool{
        switch filter{
        case .all:return true
        case .undonated:return !donated
        case .uncaught:return !caught
        case .thisMonth:return thisMonth
        case .now:return active
        }
    }
}
struct RemoteRecipe:Identifiable,Equatable {
    let index:Int,uid:Int,name:String,icon:String,category:Int,craft:Int,made:Bool,favorite:Bool
    var id:Int{uid}
    func matches(_ filter:RemoteRecipeFilter)->Bool{
        switch filter{
        case .all:return true
        case .pockets:return craft==1
        case .storage:return craft>0
        case .notMade:return !made
        case .favorites:return favorite
        }
    }
}
struct RemoteMaterial:Identifiable,Equatable {
    let id:Int,name:String,icon:String,need:Int,pockets:Int,storage:Int
    var missingFromPockets:Int{max(0,need-pockets)}
    var missingTotal:Int{max(0,need-pockets-storage)}
}
struct RemotePocketMove:Equatable {
    let slot:Int,token:String,epoch:String
    var payload:String{"animalduo.pocket|\(epoch)|\(slot)|\(token)"}
    init(slot:Int,token:String,epoch:String){self.slot=slot;self.token=token;self.epoch=epoch}
    init?(payload:String){
        guard payload.utf8.count<=160 else{return nil}
        let parts=payload.split(separator:"|",omittingEmptySubsequences:false)
        guard parts.count==4,parts[0]=="animalduo.pocket",UUID(uuidString:String(parts[1])) != nil,
              let slot=Int(parts[2]),(0..<40).contains(slot),parts[3].utf8.count==16,
              parts[3].utf8.allSatisfy({(48...57).contains($0) || (97...102).contains($0)}) else{return nil}
        self.init(slot:slot,token:String(parts[3]),epoch:String(parts[1]))
    }
}
struct RemoteCompanionCatalog {
    let values:[String:Any]
    init(_ values:[String:Any]){self.values=values}
    func number(_ key:String,_ fallback:Int=0)->Int{
        guard let value=values[key]as? NSNumber,value.doubleValue.isFinite,value.doubleValue>=Double(Int32.min),value.doubleValue<=Double(Int32.max)else{return fallback}
        return value.intValue
    }
    func text(_ key:String)->String{
        let value=values[key]as? String ?? ""
        return String(String.UnicodeScalarView(value.unicodeScalars.filter{$0.properties.generalCategory != .privateUse})).trimmingCharacters(in:.whitespacesAndNewlines)
    }
    var pockets:[RemotePocket]{
        #if os(iOS) && DEBUG
        MainActor.assumeIsolated{RemoteCompanionDiagnostics.catalogProjections+=1}
        #endif
        return (0..<min(40,max(0,number("bag.slots")))).map{i in
            let k="bag.\(i)."
            return RemotePocket(id:i,name:text(k+"name"),icon:text(k+"icon"),count:max(0,number(k+"count")),group:number(k+"group"),stackMax:max(0,number(k+"stack_max")),favorite:number(k+"fav") != 0,token:text(k+"token"))
        }
    }
    var critters:[RemoteCritter]{
        #if os(iOS) && DEBUG
        MainActor.assumeIsolated{RemoteCompanionDiagnostics.catalogProjections+=1}
        #endif
        return (0..<min(160,max(0,number("crit.n")))).map{i in
            let k="crit.\(i).",fallback=number("crit.sel",-1)==i ? text("crit.sel.name"):""
            let name=text(k+"name")
            return RemoteCritter(index:i,uid:number(k+"uid",i),kind:min(2,max(0,number("crit.kind"))),name:name.isEmpty ? fallback:name,icon:text(k+"icon"),state:min(2,max(0,number(k+"state"))),hours:UInt32(max(0,number(k+"hours"))) & 0xffffff,availabilityKnown:number("crit.availability_known") != 0,hour:number("crit.now.h",-1))
        }
    }
    var recipes:[RemoteRecipe]{
        #if os(iOS) && DEBUG
        MainActor.assumeIsolated{RemoteCompanionDiagnostics.catalogProjections+=1}
        #endif
        return (0..<min(2048,max(0,number("diy.n")))).map{i in
            let k="diy.\(i)."
            return RemoteRecipe(index:i,uid:number(k+"uid",10000+i),name:text(k+"name"),icon:text(k+"icon"),category:min(10,max(0,number(k+"category"))),craft:min(2,max(0,number(k+"craft"))),made:number(k+"made") != 0,favorite:number(k+"fav") != 0)
        }
    }
    var materials:[RemoteMaterial]{
        (0..<min(6,max(0,number("diy.sel.n")))).map{i in
            let k="diy.sel.m\(i)."
            return RemoteMaterial(id:i,name:text(k+"name"),icon:text(k+"icon"),need:max(0,number(k+"need")),pockets:max(0,number(k+"have")),storage:max(0,number(k+"stor")))
        }
    }
    static func matches(_ name:String,_ query:String)->Bool{
        let query=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return query.isEmpty || name.range(of:query,options:[.caseInsensitive,.diacriticInsensitive],locale:.current) != nil
    }
    static func categoryTitle(_ category:Int)->String{
        ["Other","Tools","Furniture","Small items","Wall mounted","Ceiling decor","Walls, floors and rugs","Wearables","Other","Cooking","Desserts"][min(10,max(0,category))]
    }
}
