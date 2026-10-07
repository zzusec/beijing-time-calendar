import Foundation
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
    guard layer > 20, let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
    let owner = (w[kCGWindowOwnerName as String] as? String) ?? "?"
    let name  = (w[kCGWindowName as String] as? String) ?? ""
    let pid   = (w[kCGWindowOwnerPID as String] as? Int) ?? 0
    let x = (b["X"] as? Double) ?? 0, y = (b["Y"] as? Double) ?? 0
    let ww = (b["Width"] as? Double) ?? 0, hh = (b["Height"] as? Double) ?? 0
    print(String(format: "layer=%-4d pid=%-7d %@ [%@] x=%.0f y=%.0f w=%.0f h=%.0f", layer, pid, owner, name, x, y, ww, hh))
}
