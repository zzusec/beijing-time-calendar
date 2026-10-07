import Foundation
import AppKit
// ascii <img> <x0> <x1> <y0> <y1> <step> — classify pixels into letters and print a grid.
let a = CommandLine.arguments
guard a.count >= 6, let x0 = Int(a[2]), let x1 = Int(a[3]), let y0 = Int(a[4]), let y1 = Int(a[5]) else {
    print("usage: ascii img x0 x1 y0 y1 [step]"); exit(1) }
let step = a.count > 6 ? (Int(a[6]) ?? 3) : 3
guard let img = NSImage(contentsOfFile: a[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("load failed"); exit(1) }
let W = cg.width, H = cg.height
var buf = [UInt8](repeating: 0, count: W*H*4)
guard let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: W*4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { exit(1) }
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
func ch(_ r: Int, _ g: Int, _ b: Int) -> Character {
    let mx = max(r,max(g,b)), mn = min(r,min(g,b)), sat = mx - mn
    if sat <= 25 { return (r+g+b)/3 < 140 ? "#" : "." }
    if r > g && r > b { return b > g + 30 ? "M" : (g > 100 ? "O" : "R") }   // R red, O orange, M magenta
    if g > r && g > b { return "G" }
    return "B"
}
// sample a step x step block, take the most "interesting" pixel
var out = ""
for y in stride(from: y0, to: min(y1,H), by: step) {
    var line = ""
    for x in stride(from: x0, to: min(x1,W), by: step) {
        var best: Character = "."
        var rank = 0
        for dy in 0..<step { for dx in 0..<step {
            let yy = y+dy, xx = x+dx
            guard yy < H, xx < W else { continue }
            let i = (yy*W+xx)*4
            let c = ch(Int(buf[i]), Int(buf[i+1]), Int(buf[i+2]))
            let r: Int
            switch c { case "#": r = 1; case "R","O","M","B","G": r = 3; default: r = 0 }
            if r > rank { rank = r; best = c }
        }}
        line.append(best)
    }
    out += String(format: "%4d ", y) + line + "\n"
}
print("x from \(x0) step \(step); each char = \(step)px. R=red O=orange M=magenta G=green B=blue #=dark .=bg")
print(out)
