import Foundation
import AppKit
// colcolor <img> <x0> <x1> <y0> <y1> — list the distinct saturated colors in a rect with counts.
let a = CommandLine.arguments
guard a.count >= 6, let x0 = Int(a[2]), let x1 = Int(a[3]), let y0 = Int(a[4]), let y1 = Int(a[5]) else {
    print("usage: colcolor img x0 x1 y0 y1"); exit(1) }
guard let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load failed"); exit(1) }
let W = cg.width, H = cg.height
var buf = [UInt8](repeating: 0, count: W*H*4)
guard let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: W*4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
var hist: [Int:Int] = [:]
for y in max(0,y0)..<min(H,y1) { for x in max(0,x0)..<min(W,x1) {
    let i = (y*W+x)*4
    let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
    if max(r,max(g,b)) - min(r,min(g,b)) <= 25 { continue }   // ignore greys
    hist[r/12*10000 + g/12*100 + b/12, default: 0] += 1
}}
for (k,v) in hist.sorted(by: { $0.value > $1.value }).prefix(8) {
    print(String(format: "  rgb(%3d,%3d,%3d)  x%5d", (k/10000)*12, ((k/100)%100)*12, (k%100)*12, v))
}
// also darkest pixel (text color)
var dark = 999, dp = (0,0,0)
for y in max(0,y0)..<min(H,y1) { for x in max(0,x0)..<min(W,x1) {
    let i = (y*W+x)*4
    let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
    let l = (r*299+g*587+b*114)/1000
    if l < dark { dark = l; dp = (r,g,b) }
}}
print("  darkest text rgb\(dp) lum=\(dark)")
