import Foundation
import AppKit

// colscan <image> <y0> <y1> [minSat] — per-column count of "colored" pixels in a horizontal band,
// printed as runs, so badges (colored 休/班 chips) can be located without OCR geometry guesswork.
let a = CommandLine.arguments
guard a.count >= 4, let y0 = Int(a[2]), let y1 = Int(a[3]) else { print("usage: colscan img y0 y1 [minSat]"); exit(1) }
let minSat = a.count > 4 ? (Int(a[4]) ?? 60) : 60
guard let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load failed"); exit(1) }
let W = cg.width, H = cg.height
var buf = [UInt8](repeating: 0, count: W * H * 4)
guard let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { print("ctx failed"); exit(1) }
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))

var counts = [Int](repeating: 0, count: W)
var sumR = [Int](repeating: 0, count: W), sumG = [Int](repeating: 0, count: W), sumB = [Int](repeating: 0, count: W)
for y in max(0,y0)..<min(H,y1) {
    for x in 0..<W {
        let i = (y * W + x) * 4
        let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
        if max(r,max(g,b)) - min(r,min(g,b)) > minSat {
            counts[x] += 1; sumR[x] += r; sumG[x] += g; sumB[x] += b
        }
    }
}
print("band y \(y0)..\(y1)  (image \(W)x\(H))")
var x = 0
while x < W {
    if counts[x] > 0 {
        var end = x
        while end + 1 < W && counts[end+1] > 0 { end += 1 }
        let n = (x...end).reduce(0) { $0 + counts[$1] }
        let r = (x...end).reduce(0) { $0 + sumR[$1] } / max(n,1)
        let g = (x...end).reduce(0) { $0 + sumG[$1] } / max(n,1)
        let b = (x...end).reduce(0) { $0 + sumB[$1] } / max(n,1)
        if end - x >= 2 { print(String(format: "x %4d..%4d (w=%2d) px=%3d  avg rgb(%3d,%3d,%3d)", x, end, end-x+1, n, r, g, b)) }
        x = end + 1
    } else { x += 1 }
}
