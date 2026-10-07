import Foundation
import CoreGraphics

// wins — list on-screen windows with bounds, for locating the MenuBarExtra panel.
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    let owner = (w[kCGWindowOwnerName as String] as? String) ?? "?"
    let name  = (w[kCGWindowName as String] as? String) ?? ""
    let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
    guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
    let x = (b["X"] as? Double) ?? 0, y = (b["Y"] as? Double) ?? 0
    let ww = (b["Width"] as? Double) ?? 0, hh = (b["Height"] as? Double) ?? 0
    if owner.contains("万年历") || owner.lowercased().contains("oclock") {
        print(String(format: "layer=%-4d %@ [%@]  x=%.0f y=%.0f w=%.0f h=%.0f", layer, owner, name, x, y, ww, hh))
    }
}
