import Foundation
import AppKit
// palette <img> <x0> <y0> <x1> <y1> — full colour histogram, top N
let a = CommandLine.arguments
guard a.count >= 6, let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let x0 = Int(a[2]), let y0 = Int(a[3]), let x1 = Int(a[4]), let y1 = Int(a[5]) else { print("usage"); exit(1) }
let w = cg.width, h = cg.height
var buf = [UInt8](repeating: 0, count: w*h*4)
let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
var hist: [Int: Int] = [:]
var total = 0
for y in max(0,y0)..<min(h,y1) { for x in max(0,x0)..<min(w,x1) {
    let i = (y*w+x)*4
    let key = (Int(buf[i])/8)<<10 | (Int(buf[i+1])/8)<<5 | (Int(buf[i+2])/8)
    hist[key, default: 0] += 1; total += 1
} }
let sorted = hist.sorted { $0.value > $1.value }.prefix(14)
for (k, c) in sorted {
    let r = ((k>>10)&31)*8+4, g = ((k>>5)&31)*8+4, b = (k&31)*8+4
    print(String(format: "  #%02X%02X%02X  %6d  %5.1f%%", r, g, b, c, Double(c)*100/Double(total)))
}
