import Foundation
import AppKit
// cols <img> <y0> <y1> <x0> <x1> — group non-background pixels into columns within a window.
let a = CommandLine.arguments
guard a.count >= 6, let y0 = Int(a[2]), let y1 = Int(a[3]), let x0 = Int(a[4]), let x1 = Int(a[5]) else {
    print("usage: cols img y0 y1 x0 x1"); exit(1) }
guard let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load failed"); exit(1) }
let W = cg.width, H = cg.height
var buf = [UInt8](repeating: 0, count: W*H*4)
guard let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: W*4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
let X0 = max(0,x0), X1 = min(W,x1)
var hist: [Int:Int] = [:]
for y in y0..<min(H,y1) { for x in X0..<X1 {
    let i = (y*W+x)*4; hist[Int(buf[i])/8*10000 + Int(buf[i+1])/8*100 + Int(buf[i+2])/8, default: 0] += 1 } }
let bg = hist.max { $0.value < $1.value }!.key
var counts = [Int](repeating: 0, count: W)
var colored = [Int](repeating: 0, count: W)
for y in y0..<min(H,y1) { for x in X0..<X1 {
    let i = (y*W+x)*4
    let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
    if r/8*10000 + g/8*100 + b/8 == bg { continue }
    counts[x] += 1
    if max(r,max(g,b)) - min(r,min(g,b)) > 50 { colored[x] += 1 }
}}
print("bg key \(bg) -> rgb(\((bg/10000)*8),\(((bg/100)%100)*8),\(((bg%100))*8))   window x \(X0)..\(X1-1)")
var x = X0
while x < X1 {
    if counts[x] > 1 {
        var end = x
        while end+1 < X1 && counts[end+1] > 1 { end += 1 }
        if end-x >= 2 {
            let p = (x...end).reduce(0){$0+counts[$1]}, c = (x...end).reduce(0){$0+colored[$1]}
            print(String(format: "x %4d..%4d  w=%3d  px=%4d  colored=%4d  center=%.0f", x, end, end-x+1, p, c, Double(x+end)/2))
        }
        x = end+1
    } else { x += 1 }
}
