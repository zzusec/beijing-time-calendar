import Foundation
import CoreGraphics
let a = CommandLine.arguments
guard a.count > 1, let pid = Int(a[1]) else { print("usage: allw2 pid"); exit(1) }
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    guard (w[kCGWindowOwnerPID as String] as? Int) == pid else { continue }
    let name = (w[kCGWindowName as String] as? String) ?? ""
    let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
    guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
    let x = (b["X"] as? Double) ?? 0, y = (b["Y"] as? Double) ?? 0
    let ww = (b["Width"] as? Double) ?? 0, hh = (b["Height"] as? Double) ?? 0
    print(String(format: "layer=%-4d win=%-6d x=%.1f y=%.1f w=%.1f h=%.1f  [%@]",
                 layer, (w[kCGWindowNumber as String] as? Int) ?? 0, x, y, ww, hh, name))
}
