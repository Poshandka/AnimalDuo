import Foundation
import CoreGraphics

// These paths describe only the stationery in the desktop helper.
struct Sketch {
    struct Paint: Decodable {
        let c: String
        let w: CGFloat
        let p: [CGFloat]
    }
    let shapes: [String:[Paint]]
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    init(_ url: URL) throws {
        let data=try Data(contentsOf:url)
        shapes=try JSONDecoder().decode([String:[Paint]].self,from:data)
    }
    static func color(_ hex:Substring) -> CGColor {
        let v=UInt64(hex,radix:16)!
        let rgba=hex.count==8 ? v : v << 8 | 255
        let components=[24,16,8,0].map { CGFloat((rgba >> $0) & 255)/255 }
        return CGColor(colorSpace:sRGB,components:components)!
    }
    func raster(_ name:String, w:Int,h:Int,scale:CGFloat) -> CGImage {
        let height=Int(CGFloat(h)*scale), width=Int(CGFloat(w)*scale)
        let cg=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,space:Self.sRGB,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.setAllowsAntialiasing(true)
        cg.translateBy(x:0,y:CGFloat(height))
        cg.scaleBy(x:scale,y:-scale)
        cg.setLineCap(.round); cg.setLineJoin(.round)
        for shape in shapes[name]! {
            let path=CGMutablePath()
            let a=shape.p
            var i=0
            func point()->CGPoint {
                defer{i+=2}
                return CGPoint(x:a[i],y:a[i+1])
            }
            while i<a.count {
                let op=Int(a[i]); i+=1
                switch op {
                case 0: path.move(to:point())
                case 1: path.addLine(to:point())
                case 2: let u=point(),v=point(),t=point();path.addCurve(to:t,control1:u,control2:v)
                default: path.closeSubpath()
                }
            }
            cg.addPath(path)
            let colors=shape.c.split(separator:"/").map(Self.color)
            if shape.w>0 {
                cg.setLineWidth(shape.w);cg.setStrokeColor(colors[0]);cg.strokePath()
            } else if colors.count==2 {
                let box=path.boundingBoxOfPath
                cg.saveGState();cg.clip()
                let g=CGGradient(colorsSpace:Self.sRGB,colors:colors as CFArray,locations:[0,1])!
                cg.drawLinearGradient(g,start:CGPoint(x:0,y:box.minY),end:CGPoint(x:0,y:box.maxY),options:[])
                cg.restoreGState()
            } else {
                cg.setFillColor(colors[0]);cg.fillPath()
            }
        }
        return cg.makeImage()!
    }
}
