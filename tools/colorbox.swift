import Foundation
import AppKit

// colorbox <image> <x> <y> <w> <h>  — report the most saturated and darkest pixel in a rect.
let a = CommandLine.arguments
guard a.count >= 7, let x0 = Int(a[2]), let y0 = Int(a[3]), let w = Int(a[4]), let h = Int(a[5]) else {
    print("usage: colorbox img x y w h"); exit(1)
}
guard let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load failed"); exit(1) }
let W = cg.width, H = cg.height
var buf = [UInt8](repeating: 0, count: W * H * 4)
guard let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { print("ctx failed"); exit(1) }
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))

var bestSat = -1, bestSatPx = (0,0,0), bestSatAt = (0,0)
var bestDark = 999, bestDarkPx = (0,0,0), bestDarkAt = (0,0)
var reds = 0, total = 0
for y in max(0,y0)..<min(H, y0+h) {
    for x in max(0,x0)..<min(W, x0+w) {
        let i = (y * W + x) * 4
        let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
        let mx = max(r, max(g, b)), mn = min(r, min(g, b))
        let sat = mx - mn
        total += 1
        if sat > bestSat { bestSat = sat; bestSatPx = (r,g,b); bestSatAt = (x,y) }
        let lum = (r*299 + g*587 + b*114) / 1000
        if lum < bestDark { bestDark = lum; bestDarkPx = (r,g,b); bestDarkAt = (x,y) }
        // reddish: clearly more red than green/blue
        if r > 110 && r - g > 45 && r - b > 45 { reds += 1 }
    }
}
print("rect \(x0),\(y0) \(w)x\(h)  pixels \(total)")
print("  most saturated: rgb\(bestSatPx) sat=\(bestSat) at \(bestSatAt)")
print("  darkest:        rgb\(bestDarkPx) lum=\(bestDark) at \(bestDarkAt)")
print("  reddish px:     \(reds)  (\(total > 0 ? reds*100/total : 0)%)")
