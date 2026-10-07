import Foundation
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    let owner = (w[kCGWindowOwnerName as String] as? String) ?? "?"
    let name  = (w[kCGWindowName as String] as? String) ?? ""
    let pid   = (w[kCGWindowOwnerPID as String] as? Int) ?? 0
    let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
    guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
    let x = (b["X"] as? Double) ?? 0, y = (b["Y"] as? Double) ?? 0
    let ww = (b["Width"] as? Double) ?? 0, hh = (b["Height"] as? Double) ?? 0
    if layer != 0 || y < 40 {
        print(String(format: "layer=%-4d pid=%-6d %@ [%@] x=%.1f y=%.1f w=%.1f h=%.1f  midX=%.1f", layer, pid, owner, name, x, y, ww, hh, x + ww/2))
    }
}
