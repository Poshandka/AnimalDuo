import Foundation
import ImageIO
import UniformTypeIdentifiers

@main struct IconBuild {
    static func main() throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1])
        let sketch=try Sketch(root.appendingPathComponent("Island/theme.json"))
        let folder=root.appendingPathComponent("temp/Helper.iconset")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        func render(_ edge:Int) -> Data {
            let output=NSMutableData()
            let sink=CGImageDestinationCreateWithData(output,UTType.png.identifier as CFString,1,nil)!
            CGImageDestinationAddImage(sink,sketch.raster("app",w:128,h:128,scale:CGFloat(edge)/128),nil)
            precondition(CGImageDestinationFinalize(sink))
            return output as Data
        }
        for edge in [16,32,128,256,512] {
            for scale in [1,2] {
                let file="icon_\(edge)x\(edge)"+(scale==1 ? "" : "@2x")+".png"
                try render(edge*scale).write(to:folder.appendingPathComponent(file))
            }
        }
        let sizes=[16,20,24,32,40,48,64,96,128,256]
        var table=Data([0,0,1,0,UInt8(sizes.count),0]), pixels=Data()
        func le32(_ n:Int)->[UInt8] { [0,8,16,24].map{UInt8(truncatingIfNeeded:n >> $0)} }
        for size in sizes {
            let item=render(size),v=UInt8(truncatingIfNeeded:size)
            table.append(contentsOf:[v,v,0,0,1,0,32,0])
            table.append(contentsOf:le32(item.count))
            table.append(contentsOf:le32(6+16*sizes.count+pixels.count))
            pixels.append(item)
        }
        try (table+pixels).write(to:root.appendingPathComponent("Island/Helper.ico"))
    }
}
