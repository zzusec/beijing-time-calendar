import Foundation
import AppKit
// findorange <img> — bounding boxes of large solid-orange regions (today cell fill).
let a = CommandLine.arguments
guard a.count >= 2, let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load fail"); exit(1) }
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
var rowCount = [Int](repeating: 0, count: H)
for y in 0..<H { var c = 0; for x in 0..<W { if isOrange((y*W+x)*4) { c += 1 } }; rowCount[y] = c }
print("-- rows with >40 orange px --")
var y = 0
while y < H {
    if rowCount[y] > 40 {
        let s = y; while y < H && rowCount[y] > 40 { y += 1 }
        print("y \(s)..\(y-1)  (h=\(y-s))")
    } else { y += 1 }
}
