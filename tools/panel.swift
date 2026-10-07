import Foundation
import AppKit

// panel <img> <x0> <x1>  — rows where the x-window is mostly light (panel bg) → vertical extent.
let a = CommandLine.arguments
guard a.count >= 4, let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let x0 = Int(a[2]), let x1 = Int(a[3]) else { print("usage: panel img x0 x1"); exit(1) }
let w = cg.width, h = cg.height
var buf = [UInt8](repeating: 0, count: w*h*4)
let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

let lo = max(0, x0), hi = min(w, x1)
let n = hi - lo
func frac(_ y: Int) -> Double {
    var c = 0
    for x in lo..<hi {
        let i = (y*w + x)*4
        let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
        if (r+g+b)/3 >= 150 && max(r,max(g,b)) - min(r,min(g,b)) <= 40 { c += 1 }
    }
    return Double(c)/Double(n)
}
var start = -1
for y in 0..<h {
    let isPanel = frac(y) > 0.70
    if isPanel && start < 0 { start = y }
    if !isPanel && start >= 0 {
        if y - start >= 10 { print(String(format: "PANEL y %4d..%4d  (h=%d px, %.0f logical)", start, y-1, y-start, Double(y-start)/2)) }
        start = -1
    }
}
if start >= 0 { print(String(format: "PANEL y %4d..%4d  (h=%d px)", start, h-1, h-start)) }
