import Foundation
import AppKit
// stitch <out> <gapPx> <img1> <img2> — side-by-side, gap filled with mid gray
let a = CommandLine.arguments
guard a.count >= 5, let gap = Int(a[2]) else { print("usage: stitch out gap img1 img2"); exit(1) }
var imgs: [CGImage] = []
for p in a[3...] {
    guard let i = NSImage(contentsOfFile: p), let c = i.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load fail \(p)"); exit(1) }
    imgs.append(c)
}
let h = imgs.map { $0.height }.max()!
let totalW = imgs.map { $0.width }.reduce(0,+) + gap * (imgs.count - 1)
let ctx = CGContext(data: nil, width: totalW, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: h))
var x = 0
for c in imgs { ctx.draw(c, in: CGRect(x: x, y: 0, width: c.width, height: c.height)); x += c.width + gap }
guard let out = ctx.makeImage() else { exit(1) }
let url = URL(fileURLWithPath: a[1]) as CFURL
let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out, nil)
CGImageDestinationFinalize(dest)
print("wrote \(a[1]) \(totalW)x\(h)")
