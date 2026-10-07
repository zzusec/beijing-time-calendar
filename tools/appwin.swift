import Foundation
import CoreGraphics
// appwin <pid> — every window owned by pid, all layers
let a = CommandLine.arguments
guard a.count > 1, let want = Int(a[1]) else { print("usage: appwin <pid>"); exit(1) }
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    let pid = (w[kCGWindowOwnerPID as String] as? Int) ?? 0
    guard pid == want else { continue }
    let name  = (w[kCGWindowName as String] as? String) ?? ""
    let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
    let onscr = (w[kCGWindowIsOnscreen as String] as? Bool) ?? false
    guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
    let x = (b["X"] as? Double) ?? 0, y = (b["Y"] as? Double) ?? 0
    let ww = (b["Width"] as? Double) ?? 0, hh = (b["Height"] as? Double) ?? 0
    print(String(format: "layer=%-12d onscreen=%-5@ x=%.1f y=%.1f w=%.1f h=%.1f midX=%.1f [%@]",
                 layer, onscr ? "Y":"N", x, y, ww, hh, x + ww/2, name))
}
