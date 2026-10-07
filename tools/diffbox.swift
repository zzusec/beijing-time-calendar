import Foundation
import AppKit

// diffbox <a.png> <b.png> [threshold]
// Prints the bounding box of changed pixels plus a coarse row histogram,
// so a popup panel can be located without guessing coordinates.

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: diffbox a.png b.png [threshold]"); exit(1) }
let threshold = args.count > 3 ? (Int(args[3]) ?? 12) : 12

func load(_ p: String) -> (CGImage, [UInt8])? {
    guard let img = NSImage(contentsOfFile: p),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let w = cg.width, h = cg.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    guard let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8,
                              bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (cg, buf)
}

guard let (cgA, a) = load(args[1]), let (cgB, b) = load(args[2]) else { print("load failed"); exit(1) }
guard cgA.width == cgB.width, cgA.height == cgB.height else { print("size mismatch"); exit(1) }
let w = cgA.width, h = cgA.height

var minX = w, maxX = -1, minY = h, maxY = -1
var rowCounts = [Int](repeating: 0, count: h)
var colCounts = [Int](repeating: 0, count: w)
var total = 0
for y in 0..<h {
    for x in 0..<w {
        let i = (y * w + x) * 4
        let d = max(abs(Int(a[i]) - Int(b[i])),
                    max(abs(Int(a[i+1]) - Int(b[i+1])), abs(Int(a[i+2]) - Int(b[i+2]))))
        if d > threshold {
            total += 1
            rowCounts[y] += 1; colCounts[x] += 1
            if x < minX { minX = x }; if x > maxX { maxX = x }
            if y < minY { minY = y }; if y > maxY { maxY = y }
        }
    }
}
print("size \(w)x\(h)  changed px: \(total)")
if total > 0 {
    print(String(format: "bbox x:%d..%d (w=%d)  y:%d..%d (h=%d)", minX, maxX, maxX - minX + 1, minY, maxY, maxY - minY + 1))
}
// Coarse row histogram (bands of 50 px), only bands with changes
print("-- row bands (50px) --")
for band in stride(from: 0, to: h, by: 50) {
    let s = rowCounts[band..<min(band + 50, h)].reduce(0, +)
    if s > 200 { print(String(format: "y %4d-%4d : %6d", band, band + 49, s)) }
}
// Coarse col histogram (bands of 50 px)
print("-- col bands (50px) --")
for band in stride(from: 0, to: w, by: 50) {
    let s = colCounts[band..<min(band + 50, w)].reduce(0, +)
    if s > 200 { print(String(format: "x %4d-%4d : %6d", band, band + 49, s)) }
}
