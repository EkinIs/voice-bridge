import AppKit
import Foundation
let build=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let iconset=build.appendingPathComponent("AppIcon.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:iconset,withIntermediateDirectories:true)
let variants:[(String,Int)]=[("icon_16x16",16),("icon_16x16@2x",32),("icon_32x32",32),("icon_32x32@2x",64),("icon_128x128",128),("icon_128x128@2x",256),("icon_256x256",256),("icon_256x256@2x",512),("icon_512x512",512),("icon_512x512@2x",1024)]
for (name,size) in variants {
 let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState()
 let ctx=NSGraphicsContext(bitmapImageRep:rep)!
 NSGraphicsContext.current=ctx;ctx.cgContext.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
 let blue = NSColor(red:0.082,green:0.345,blue:0.867,alpha:1)
 let ice = NSColor(red:0.573,green:0.937,blue:1,alpha:1)
 blue.setFill()
 NSBezierPath(roundedRect:NSRect(x:90,y:90,width:844,height:844),xRadius:198,yRadius:198).fill()
 let unit: CGFloat = 844 / 128
 func point(_ x:CGFloat,_ y:CGFloat) -> NSPoint {
  NSPoint(x:90+x*unit,y:934-y*unit)
 }
 for (x,y,end) in [(19,73,82),(34,51,88),(49,40,64),(64,36,55),(79,40,64),(94,51,88),(109,73,82)] {
  let bar = NSBezierPath()
  bar.move(to:point(CGFloat(x),CGFloat(y)))
  bar.line(to:point(CGFloat(x),CGFloat(end)))
  bar.lineWidth=9*unit
  bar.lineCapStyle = .round
  (x == 64 ? ice : NSColor.white).setStroke()
  bar.stroke()
 }
 ice.setFill()
 NSBezierPath(ovalIn:NSRect(origin:point(57,91),size:NSSize(width:14*unit,height:14*unit))).fill()
 NSGraphicsContext.restoreGraphicsState()
 try rep.representation(using:.png,properties:[:])!.write(to:iconset.appendingPathComponent(name+".png"))
}
let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/iconutil");p.arguments=["-c","icns",iconset.path,"-o",build.appendingPathComponent("AppIcon.icns").path];try p.run();p.waitUntilExit();guard p.terminationStatus==0 else {exit(1)}
try FileManager.default.removeItem(at:iconset)
