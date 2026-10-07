import Foundation
import CoreGraphics
import AppKit

// burst <x> <y> <w> <h> <seconds> — capture a screen region at high rate and print,
// per frame, the y (in points, relative to region top) of the first row containing
// dark pixels. That is the top edge of the panel's text content, so a vertical jump
// of the content between frames shows up as a change in this number.
let a = CommandLine.arguments
guard a.count >= 6, let x = Double(a[1]), let y = Double(a[2]),
      let w = Double(a[3]), let h = Double(a[4]), let secs = Double(a[5]) else {
    print("usage: burst x y w h seconds"); exit(1)
}
let scale = 2.0
let rect = CGRect(x: x, y: y, width: w, height: h)   // points, top-left origin of main display
let px = CGRect(x: x * scale, y: y * scale, width: w * scale, height: h * scale)
let disp = CGMainDisplayID()
let deadline = Date().addingTimeInterval(secs)
var n = 0
while Date() < deadline {
    guard let img = CGDisplayCreateImage(disp, rect: px) else { usleep(20000); continue }
    let iw = img.width, ih = img.height
    guard iw > 0, ih > 0 else { usleep(20000); continue }
    var buf = [UInt8](repeating: 0, count: iw * ih * 4)
    guard let ctx = CGContext(data: &buf, width: iw, height: ih, bitsPerComponent: 8,
                              bytesPerRow: iw * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        usleep(20000); continue
    }
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: iw, height: ih))
    // sample every 2 px vertically and 4 px horizontally → one sample row per point
    var firstDark = -1
    var darkRows = 0
    var rowOut = 0
    var py = 0
    while py < ih {
        var dark = 0
        var pxx = 0
        while pxx < iw {
            let o = (py * iw + pxx) * 4
            let lum = (Int(buf[o]) * 299 + Int(buf[o+1]) * 587 + Int(buf[o+2]) * 114) / 1000
            if lum < 110 { dark += 1 }
            pxx += 4
        }
        if dark >= 3 {
            if firstDark < 0 { firstDark = rowOut }
            darkRows += 1
        }
        py += 2
        rowOut += 1
    }
    let t = Date().timeIntervalSince1970
    print(String(format: "%.3f  contentTop=%4d  darkRows=%4d  h=%d", t, firstDark, darkRows, ih / 2))
    fflush(stdout)
    n += 1
    _ = rect
}
FileHandle.standardError.write("frames=\(n)\n".data(using: .utf8)!)
