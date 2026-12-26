// Rebuild from app/ on macOS with swift tool/gifs.swift
import AppKit
import ImageIO

let captions = ["LOL", "AYYO!", "LOVE YOU", "BRUH", "YAY!", "GOOD NIGHT",
                "MASS DA!", "KEKA!", "HUG?", "NOPE", "HAPPY BDAY", "MISS YOU",
                "SERI DA", "EM RA?", "UFF!", "CHAI?", "WOW!", "SORRY",
                "HAAN JI", "PODA!", "BYE!", "OMG", "CUTIE", "THANKS"]
let colors = [0x392193,0x962144,0x781558,0x153958,0x00685D,0x262255]
func color(_ rgb:Int) -> NSColor {
  NSColor(srgbRed: CGFloat(rgb>>16)/255, green:CGFloat(rgb>>8&255)/255,
          blue: CGFloat(rgb&255)/255,alpha:1)
}
func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ c:Int){
  color(c).setFill()
  NSBezierPath(ovalIn:NSRect(x:x-w/2,y:y-h/2,width:w,height:h)).fill()
}
func stroke(_ points:[NSPoint],_ c:Int,_ width:Double){
  let p = NSBezierPath()
  p.move(to:points[0])
  for point in points.dropFirst(){p.line(to:point)}
  p.lineWidth=width
  p.lineCapStyle = .round
  p.lineJoinStyle = .round
  color(c).setStroke()
  p.stroke()
}
func heart(_ x:Double,_ y:Double,_ s:Double) {
  let p=NSBezierPath()
  for i in 0...48 {
    let t=Double(i)*Double.pi/24
    let a=x+s*pow(sin(t),3)
    let b=y+s*(13*cos(t)-5*cos(2*t)-2*cos(3*t)-cos(4*t))/16
    if i==0 {p.move(to:NSPoint(x:a,y:b))} else {p.line(to:NSPoint(x:a,y:b))}
  }
  color(0xf6235d).setFill()
  p.fill()
}
let ink=0x321737
for (i,caption) in captions.enumerated() {
  let url=URL(fileURLWithPath:"assets/gifs/\(i).gif")
  let dest=CGImageDestinationCreateWithURL(url as CFURL,"com.compuserve.gif" as CFString,20,nil)!
  CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
  for frame in 0..<20 { autoreleasepool {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:256,pixelsHigh:208,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
    color(colors[i%6]).setFill()
    NSRect(x:0,y:0,width:256,height:208).fill()
    let t=Double(frame)*Double.pi/10, wave=sin(t)
    for j in 0..<14 {
      let x=Double((j*49+i*9)%248)+4
      let y=Double((j*73+frame*10)%200)+4
      let s=3+2*sin(t+Double(j))
      stroke([.init(x:x-s,y:y),.init(x:x+s,y:y)],0xffb7cd,2)
      stroke([.init(x:x,y:y-s),.init(x:x,y:y+s)],0xffb7cd,2)
    }
    let mood=i%6, x=128+sin(t*2)*(mood==3 ? 13 : 4), y=122+abs(wave)*(mood==4 ? 21 : 9)
    let face=[0xffcc39,0xff9955,0xffc1d1,0xafddff,0xbefa85,0xcdb6ff][mood]
    if i>=12 {
      for d in [-1.0,1.0] {
        oval(x+40*d,y+39,37,37,face)
        oval(x+40*d,y+39,20,20,0xff8490)
      }
    }
    oval(x,y-5,124,110,ink)
    oval(x,y,124,110,face)
    for d in [-1.0,1.0] {
      let a=x+23*d, b=y+10
      oval(a+13*d,b-19,20,10,0xff7386)
      switch mood {
      case 0,4:
        stroke([.init(x:a-9,y:b),.init(x:a,y:b+7+wave*3),.init(x:a+9,y:b)],ink,6)
      case 2: heart(a,b,12+3*wave)
      case 5:
        stroke([.init(x:a-8,y:b),.init(x:a,y:b-4),.init(x:a+8,y:b)],ink,5)
      default:
        oval(a,b,14,frame==7 ? 3 : (mood==3 ? 10 : 24),ink)
        if frame != 7 {oval(a-2,b+2,4,4,0xffffff)}
      }
      if mood==5 || mood==1 {
        let q=Double(frame%10)
        oval(a+d*4,b-10-q*3,7,10,0x39bdff)
      }
      let hx=x+d*(66+wave*8), hy=y-15+sin(t*2+d)*16
      oval(hx,hy,27,30,ink)
      oval(hx,hy+3,24,26,face)
    }
    if mood==3 || mood==5 {
      stroke([.init(x:x-11,y:y-15),.init(x:x,y:y-12),.init(x:x+11,y:y-15)],ink,5)
    } else {
      let h=19+wave*9
      oval(x,y-16,mood==1 ? 16 : 34,h,ink)
      oval(x,y-16-h/4,13,h/3,0xfe5367)
    }
    let size=min(38,340/Double(caption.count))
    let attrs:[NSAttributedString.Key:Any]=[.font:NSFont(name:"Arial Rounded MT Bold",size:size) ?? NSFont.boldSystemFont(ofSize:size), .foregroundColor:NSColor.white]
    let chars=caption.map{String($0) as NSString}
    var left=(256-chars.reduce(0.0){$0+$1.size(withAttributes:attrs).width})/2
    for (j,c) in chars.enumerated() {
      c.draw(at:NSPoint(x:left,y:8+4*sin(t*2+Double(j)*0.65)),withAttributes:attrs)
      left+=c.size(withAttributes:attrs).width
    }
    NSGraphicsContext.restoreGraphicsState()
    CGImageDestinationAddImage(dest,bitmap.cgImage!,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.08]] as CFDictionary)
  }}
  precondition(CGImageDestinationFinalize(dest))
}
