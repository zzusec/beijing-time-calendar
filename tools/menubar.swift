import Foundation
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
    let y = (b["Y"] as? Double) ?? 0
    let hh = (b["Height"] as? Double) ?? 0
    if y < 60 && hh < 60 {
        let owner = (w[kCGWindowOwnerName as String] as? String) ?? "?"
        let name  = (w[kCGWindowName as String] as? String) ?? ""
        let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
        let x = (b["X"] as? Double) ?? 0, ww = (b["Width"] as? Double) ?? 0
        print(String(format: "layer=%-4d %-24@ [%@] x=%.0f y=%.0f w=%.0f h=%.0f", layer, owner as NSString, name, x, y, ww, hh))
    }
}
