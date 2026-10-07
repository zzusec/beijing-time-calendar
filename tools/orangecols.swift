import Foundation
import AppKit
let a = CommandLine.arguments
guard a.count >= 4, let img = NSImage(contentsOfFile: a[1]),
      let y0 = Int(a[2]), let y1 = Int(a[3]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("usage: orangecols img y0 y1"); exit(1) }
let W = cg.width, H = cg.height
var buf = [UInt8](repeating: 0, count: W*H*4)
guard let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: W*4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
func isOrange(_ i: Int) -> Bool {
    let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
    return r > 200 && g > 100 && g < 190 && b < 110 && r - b > 90
}
var colCount = [Int](repeating: 0, count: W)
for y in y0..<min(y1,H) { for x in 0..<W { if isOrange((y*W+x)*4) { colCount[x] += 1 } } }
print("-- cols with orange in y \(y0)..\(y1-1) --")
var x = 0
while x < W {
    if colCount[x] > 5 {
        let s = x; while x < W && colCount[x] > 5 { x += 1 }
        print("x \(s)..\(x-1)  (w=\(x-s))")
    } else { x += 1 }
}
