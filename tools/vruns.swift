import Foundation
import AppKit

// vruns <img> <x>  — print vertical runs of light (panel) vs dark (desktop) down column x.
let a = CommandLine.arguments
guard a.count >= 3, let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let x = Int(a[2]) else { print("usage: vruns img x"); exit(1) }
let w = cg.width, h = cg.height
var buf = [UInt8](repeating: 0, count: w*h*4)
let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

func light(_ y: Int) -> Bool {
    let i = (y*w + x)*4
    let r = Int(buf[i]), g = Int(buf[i+1]), b = Int(buf[i+2])
    return (r+g+b)/3 >= 150 && max(r,max(g,b)) - min(r,min(g,b)) <= 40
}
var start = 0
var cur = light(0)
for y in 1..<h {
    let l = light(y)
    if l != cur {
        if y - start >= 8 {
            print(String(format: "y %4d..%4d  %@", start, y-1, cur ? "PANEL(light)" : "dark"))
        }
        start = y; cur = l
    }
}
if h - start >= 8 { print(String(format: "y %4d..%4d  %@", start, h-1, cur ? "PANEL(light)" : "dark")) }
