import Foundation
import CoreGraphics
let id = CGMainDisplayID()
let b = CGDisplayBounds(id)
print("main display bounds (points): \(b.width) x \(b.height)")
print("pixels: \(CGDisplayPixelsWide(id)) x \(CGDisplayPixelsHigh(id))")
var count: UInt32 = 0
CGGetActiveDisplayList(0, nil, &count)
var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
CGGetActiveDisplayList(count, &ids, &count)
for d in ids { let bb = CGDisplayBounds(d); print("display \(d): \(bb.origin.x),\(bb.origin.y) \(bb.width)x\(bb.height)") }
