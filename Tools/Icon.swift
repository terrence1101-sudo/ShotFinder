import AppKit

// macOS app icon, drawn at each target scale. No third party artwork.
@main
struct DrawIcon {
    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        for size in [16,32,128,256,512] {
            for scale in [1,2] {
                let target = output.appendingPathComponent("icon_\(size)x\(size)" + (scale == 2 ? "@2x.png" : ".png"))
                let n = size*scale
                let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,
                      hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                let gc = NSGraphicsContext(bitmapImageRep:rep)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = gc
                let ctx = gc.cgContext
                ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
                func color(_ value: Int, _ a: CGFloat = 1) -> NSColor {
                    NSColor(srgbRed:CGFloat(value >> 16)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:a)
                }
                let background = NSBezierPath(roundedRect:NSRect(x:93,y:93,width:838,height:838),xRadius:202,yRadius:202)
                ctx.saveGState()
                ctx.setShadow(offset:CGSize(width:0,height:-15),blur:32,color:color(0x061115,0.32).cgColor)
                color(0x091624).setFill(); background.fill()
                ctx.restoreGState()
                NSGradient(colors:[color(0x243744),color(0x12212D),color(0x091118)])!.draw(in:background,angle:-60)
                color(0x91C8C2,0.38).setStroke(); background.lineWidth=4; background.stroke()
                let glow = NSBezierPath(ovalIn:NSRect(x:184,y:184,width:656,height:656))
                NSGradient(colors:[color(0x39E8C8,0.25),color(0x55EBC4,0)])!.draw(in:glow,relativeCenterPosition:.zero)
                let mint = color(0x77F2CA)
                ctx.saveGState()
                ctx.translateBy(x:512,y:512)
                for _ in 0..<4 {
                    let corner = NSBezierPath()
                    corner.move(to:NSPoint(x:-132,y:245))
                    corner.line(to:NSPoint(x:-169,y:245))
                    corner.curve(to:NSPoint(x:-261,y:153),controlPoint1:NSPoint(x:-233,y:245),controlPoint2:NSPoint(x:-261,y:216))
                    corner.line(to:NSPoint(x:-261,y:113))
                    corner.lineWidth=54; corner.lineCapStyle = .round
                    mint.setStroke(); corner.stroke()
                    ctx.rotate(by:.pi/2)
                }
                ctx.restoreGState()
                let play = NSBezierPath()
                play.move(to:NSPoint(x:426,y:646))
                play.curve(to:NSPoint(x:471,y:673),controlPoint1:NSPoint(x:426,y:675),controlPoint2:NSPoint(x:447,y:687))
                play.line(to:NSPoint(x:685,y:542))
                play.curve(to:NSPoint(x:685,y:482),controlPoint1:NSPoint(x:710,y:528),controlPoint2:NSPoint(x:710,y:496))
                play.line(to:NSPoint(x:471,y:351))
                play.curve(to:NSPoint(x:426,y:378),controlPoint1:NSPoint(x:447,y:337),controlPoint2:NSPoint(x:426,y:349))
                play.close()
                ctx.setShadow(offset:CGSize(width:0,height:-8),blur:18,color:color(0x61F3D3,0.2).cgColor)
                NSGradient(colors:[color(0xF6FFF5),color(0x72F4D5)])!.draw(in:play,angle:-45)
                NSGraphicsContext.restoreGraphicsState()
                try rep.representation(using:.png,properties:[:])!.write(to:target)
            }
        }
    }
}
