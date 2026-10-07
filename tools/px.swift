import Foundation
import AppKit
// px <img> <x0> <y0> <x1> <y1>  — top colours in region, saturated ones flagged
let a = CommandLine.arguments
guard a.count >= 6, let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let x0 = Int(a[2]), let y0 = Int(a[3]), let x1 = Int(a[4]), let y1 = Int(a[5]) else {
    print("usage: px img x0 y0 x1 y1"); exit(1)
}
let w = cg.width, h = cg.height
var buf = [UInt8](repeating: 0, count: w*h*4)
let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
var hist: [Int: Int] = [:]
for y in max(0,y0)..<min(h,y1) {
    for x in max(0,x0)..<min(w,x1) {
        let i = (y*w + x)*4
        let r = Int(buf[i])/16, g = Int(buf[i+1])/16, b = Int(buf[i+2])/16
        hist[(r<<8)|(g<<4)|b, default: 0] += 1
    }
}
let total = (min(h,y1)-max(0,y0)) * (min(w,x1)-max(0,x0))
print("region \(x0),\(y0)-\(x1),\(y1)  px=\(total)")
for (k, c) in hist.sorted(by: { $0.value > $1.value }).prefix(10) {
    let r = ((k>>8)&15)*16, g = ((k>>4)&15)*16, b = (k&15)*16
    let mx = max(r,max(g,b)), mn = min(r,min(g,b))
    let sat = mx - mn
    print(String(format: "  #%02X%02X%02X  %6d  %5.1f%%  sat=%3d", r, g, b, c, Double(c)*100/Double(total), sat))
}
