// SPDX-License-Identifier: GPL-3.0-or-later
// One bounded visible-image queue per phone session; images come from its host.
import Foundation
import Combine
import CoreGraphics

@MainActor final class RemoteCompanionArtwork:ObservableObject{
    typealias Loader=(String,@escaping(Data?,Int,Int)->Void)->Void
    @Published private(set)var revision=0
    private let load:Loader
    private let cache=NSCache<NSString,CGImage>()
    private var visible:[String:CGImage]=[:],references:[String:Int]=[:]
    private var pending=Set<String>(),queue:[String]=[],attempts:[String:Int]=[:]
    private var scope=0,enabled=false
    var generation:Int{scope}
    #if DEBUG
    private var started=0,completed=0,failed=0
    var diagnostics:[String:Int]{["pending":pending.count,"queued":queue.count,"visible":visible.count,"references":references.count,"pinnedBytes":visible.values.reduce(0){$0+$1.bytesPerRow*$1.height},"started":started,"completed":completed,"failed":failed]}
    #endif
    init(loader:@escaping Loader){load=loader;cache.totalCostLimit=24<<20;cache.countLimit=256}
    func image(_ key:String)->CGImage?{visible[key] ?? cache.object(forKey:key as NSString)}
    func retain(_ key:String){
        guard key.hasPrefix("module:acnh/"),key.utf8.count<=2048 else{return}
        references[key,default:0]+=1
        if let image=cache.object(forKey:key as NSString){visible[key]=image;revision+=1}
        enqueue(key);pump()
    }
    func release(_ key:String,scope generation:Int){
        guard generation==scope else{return}
        if let count=references[key],count>1{references[key]=count-1;return}
        references.removeValue(forKey:key);visible.removeValue(forKey:key);attempts.removeValue(forKey:key);queue.removeAll{$0==key}
    }
    func setScope(_ value:Int,online:Bool){
        if value != scope{scope=value;cache.removeAllObjects();visible.removeAll();references.removeAll();pending.removeAll();queue.removeAll();attempts.removeAll();revision+=1}
        let resumed=online && !enabled;enabled=online
        if resumed{attempts.removeAll();for key in references.keys{enqueue(key)}}
        pump()
    }
    func trim(){cache.removeAllObjects();attempts.removeAll();for key in references.keys{enqueue(key)};pump()}
    private func enqueue(_ key:String){if image(key)==nil,!pending.contains(key),!queue.contains(key),references[key] != nil{queue.append(key)}}
    private func pump(){
        guard enabled else{return}
        while pending.count<2,!queue.isEmpty{
            let key=queue.removeFirst();guard references[key] != nil,image(key)==nil else{continue}
            pending.insert(key);let generation=scope
            #if DEBUG
            started+=1
            #endif
            load(key){[weak self]data,w,h in
                var result:CGImage?
                if let data,w>0,h>0,w<=4096,h<=4096,w*h<=8*1024*1024,data.count==w*h*4,let provider=CGDataProvider(data:data as CFData){
                    result=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGBitmapInfo.byteOrder32Big.rawValue|CGImageAlphaInfo.last.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
                    // Decorative page textures do not need a full canvas-sized
                    // backing store on the phone. Keep map and item detail art
                    // at their supplied resolution; only theme backgrounds use
                    // this bounded working size across the four cached pages.
                    if key.hasPrefix("module:acnh/bg/"),max(w,h)>1024,let original=result{
                        let factor=1024.0/Double(max(w,h)),nw=max(1,Int((Double(w)*factor).rounded())),nh=max(1,Int((Double(h)*factor).rounded()))
                        if let context=CGContext(data:nil,width:nw,height:nh,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue|CGImageAlphaInfo.premultipliedLast.rawValue){
                            context.interpolationQuality = .high;context.draw(original,in:CGRect(x:0,y:0,width:nw,height:nh));result=context.makeImage() ?? original
                        }
                    }
                }
                let image=result
                Task{@MainActor in
                    guard let self,self.scope==generation else{return}
                    self.pending.remove(key)
                    #if DEBUG
                    self.completed+=1;if image==nil{self.failed+=1}
                    #endif
                    if let image{
                        self.cache.setObject(image,forKey:key as NSString,cost:image.bytesPerRow*image.height)
                        if self.references[key] != nil{self.visible[key]=image;self.revision+=1}
                    }else if self.references[key] != nil{
                        let count=self.attempts[key,default:0]+1;self.attempts[key]=count
                        if self.enabled,count<=2{
                            Task{@MainActor [weak self] in
                                try? await Task.sleep(for:.seconds(count==1 ? 1:4))
                                guard let self,self.scope==generation,self.enabled,self.references[key] != nil else{return}
                                self.enqueue(key);self.pump()
                            }
                        }
                    }
                    self.pump()
                }
            }
        }
    }
}
