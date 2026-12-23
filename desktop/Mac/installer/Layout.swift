import AppKit
import CoreText

@main struct Installer {
    static let w=704, h=604
    static func ink(_ hex:String) -> CGColor { Sketch.color(hex[...]) }

    static func save(_ image:CGImage, _ size:NSSize, _ name:String) throws {
        let rep=NSBitmapImageRep(cgImage:image)
        rep.size=size
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name))
    }

    // Preserve the masthead and rounded paper edges when extending the body.
    static func sheet(_ book:Sketch, height:Int, scale:Int) -> CGContext {
        let factor=CGFloat(scale)
        let background=book.raster("macBackdrop",w:w,h:578,scale:factor)
        let canvas=CGContext(data:nil,width:w*scale,height:height*scale,bitsPerComponent:8,bytesPerRow:0,
            space:Sketch.sRGB,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        canvas.scaleBy(x:factor,y:factor)
        func strip(_ top:Int,_ length:Int,_ at:Int,_ final:Int) {
            let slice=background.cropping(to:CGRect(x:0,y:top*scale,width:w*scale,height:length*scale))!
            canvas.draw(slice,in:CGRect(x:0,y:height-at-final,width:w,height:final))
        }
        strip(0,214,0,214)
        strip(214,284,214,height-294)
        strip(498,80,height-80,80)
        return canvas
    }

    // A sea-green field notebook with the same sprout as the builder's signature.
    static func cover(_ book:Sketch) -> CGImage {
        let ctx=CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,
                          space:Sketch.sRGB,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x:8,y:8)
        ctx.translateBy(x:64,y:64)
        ctx.rotate(by:0.085)
        ctx.translateBy(x:-64,y:-64)
        func rect(_ color:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat) {
            ctx.setFillColor(ink(color))
            ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),
                               cornerWidth:radius,cornerHeight:radius,transform:nil))
            ctx.fillPath()
        }
        ctx.setShadow(offset:CGSize(width:0,height:-16),blur:20,color:ink("77452556"))
        rect("155c56",18,11,92,104,13)
        ctx.setShadow(offset:.zero,blur:0,color:nil)
        rect("efc68c",21,15,86,96,10)
        rect("fff3c8",22,18,86,89,8)
        rect("d9aa6a",26,20,78,1.3,0.6)
        ctx.setFillColor(ink("f36e52"))
        ctx.addLines(between:[CGPoint(x:77,y:31),CGPoint(x:90,y:31),CGPoint(x:90,y:6),
                              CGPoint(x:83.5,y:10.5),CGPoint(x:77,y:6)])
        ctx.closePath();ctx.fillPath()
        rect("13685c",18,25,92,93,12)
        rect("39b699",19,28,90,90,11)
        rect("77daba",25,114,76,2,1)
        rect("1b8275",19,28,17,90,8)
        rect("16675d",36,29,2,87,1)
        rect("60cbac",23,34,2,76,1)
        for y in [39,99] {
            rect("b9803c",16,CGFloat(y),20,8,3)
            rect("ffcc59",16,CGFloat(y+2),20,6,3)
        }
        rect("177668",48,45,51,51,25.5)
        rect("fff3c9",48,48,51,51,25.5)
        ctx.draw(book.raster("signature",w:32,h:30,scale:14),in:CGRect(x:50,y:52,width:47,height:44))
        rect("b77037",101,61,13,23,4)
        rect("fdbc47",101,64,13,21,4)
        rect("fff6bc",104,72,7,7,3.5)
        return ctx.makeImage()!
    }

    static func main() throws {
        let args=CommandLine.arguments
        let book=try Sketch(URL(fileURLWithPath:args[1]))
        let guide=URL(fileURLWithPath:"首次打开指引.pdf")
        if args[2]=="--icon" {
            let icon=NSImage(cgImage:cover(book),size:NSSize(width:128,height:128))
            guard FileManager.default.fileExists(atPath:guide.path),
                  NSWorkspace.shared.setIcon(icon,forFile:guide.path,options:[]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return
        }
        let page=sheet(book,height:960,scale:2)
        try save(page.makeImage()!,NSSize(width:w,height:960),"GuideBackground.png")
        try save(book.raster("signature",w:32,h:30,scale:4),NSSize(width:32,height:30),"Sprout.png")
        try save(cover(book),NSSize(width:128,height:128),"Book.png")
        for n in 1...2 {
            let canvas=sheet(book,height:h,scale:n)
            func pill(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat,_ color:String) {
                let rect=CGRect(x:x,y:CGFloat(h)-y-height,width:width,height:height)
                canvas.setFillColor(ink(color))
                canvas.addPath(CGPath(roundedRect:rect,cornerWidth:height/2,cornerHeight:height/2,transform:nil))
                canvas.fillPath()
            }
            func words(_ string:String,_ sz:CGFloat,_ x:CGFloat,_ y:CGFloat,_ col:String,
                       _ weight:NSFont.Weight,center:Bool=true) {
                let font=NSFont.systemFont(ofSize:sz,weight:weight)
                let rounded=NSFont(descriptor:font.fontDescriptor.withDesign(.rounded) ?? font.fontDescriptor,size:sz) ?? font
                let line=CTLineCreateWithAttributedString(NSAttributedString(string:string,attributes:[.font:rounded,.foregroundColor:NSColor(cgColor:ink(col))!]))
                let box=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds])
                canvas.textMatrix = .identity
                canvas.textPosition=CGPoint(x:(x-(center ? box.midX:box.minX)).rounded(),y:(CGFloat(h)-y-box.midY).rounded())
                CTLineDraw(line,canvas)
            }
            pill(50,103,166,30,"24948075")
            pill(50,100,166,30,"fff9e9")
            words("Mac 转译助手   \(args[2])",14,133,115,"216d5f",.bold)
            words("将左侧的助手拖到右侧的「应用程序」",19,352,190,"674c35",.bold)
            words("Drag AnimalDuo to Applications",13,352,215,"897657",.semibold)
            canvas.setLineJoin(.round)
            canvas.setLineCap(.round)
            func arrow(_ col:String,_ width:CGFloat,_ offset:CGFloat) {
                let y=CGFloat(h-286)-offset
                canvas.setStrokeColor(ink(col))
                canvas.setLineWidth(width)
                canvas.move(to:CGPoint(x:317,y:y))
                canvas.addLine(to:CGPoint(x:399,y:y))
                canvas.move(to:CGPoint(x:376,y:y+23))
                canvas.addLine(to:CGPoint(x:399,y:y))
                canvas.addLine(to:CGPoint(x:376,y:y-23))
                canvas.strokePath()
            }
            pill(275,283,6,6,"aedbc5")
            pill(291,281,10,10,"71c8af")
            arrow("d4dfbf",14,3)
            arrow("218a72",14,0)
            arrow("38ae8a",7,-1.2)
            pill(58,383,588,1.5,"e8dbba")
            words("从「应用程序」打开助手",19,229,420,"634b36",.bold,center:false)
            words("如果提示无法验证开发者，请先关闭提示。",15,229,453,"80664e",.medium,center:false)
            words("双击左侧的绿皮书，查看首次打开步骤。",15,229,482,"197a67",.semibold,center:false)
            pill(58,524,588,1.5,"e8dbba")
            canvas.draw(book.raster("signature",w:32,h:30,scale:CGFloat(n)),in:CGRect(x:58,y:h-566,width:32,height:30))
            words("by Poshanka",14,96,551,"806e57",.semibold,center:false)
            words("macOS 14+    ·    Apple 芯片",14,550,551,"806e57",.semibold)
            // Finder may display or hide the tab strip. Extend the sea below the card.
            let bitmap=canvas.makeImage()!
            let margin=68
            let extended=CGContext(data:nil,width:w*n,height:(h+margin)*n,bitsPerComponent:8,bytesPerRow:0,
                space:Sketch.sRGB,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
            extended.draw(bitmap,in:CGRect(x:0,y:margin*n,width:w*n,height:h*n))
            let edge=bitmap.cropping(to:CGRect(x:0,y:h*n-1,width:w*n,height:1))!
            extended.draw(edge,in:CGRect(x:0,y:0,width:w*n,height:margin*n))
            try save(extended.makeImage()!,NSSize(width:w,height:h+margin),n==1 ? "Island.png":"Island@2x.png")
        }
    }
}
