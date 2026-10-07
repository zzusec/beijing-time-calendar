import Foundation
import ApplicationServices

// axbar <pid> — status item frames via the Accessibility API
guard CommandLine.arguments.count > 1, let pid = Int32(CommandLine.arguments[1]) else {
    print("usage: axbar <pid>"); exit(1)
}
let app = AXUIElementCreateApplication(pid)
var extras: CFTypeRef?
let e = AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute as CFString, &extras)
guard e == .success, let bar = extras else { print("no extras menubar (err \(e.rawValue))"); exit(0) }
var kids: CFTypeRef?
AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &kids)
guard let items = kids as? [AXUIElement] else { print("no children"); exit(0) }
print("status items: \(items.count)")
for (i, it) in items.enumerated() {
    func attr(_ k: String) -> CFTypeRef? {
        var v: CFTypeRef?; AXUIElementCopyAttributeValue(it, k as CFString, &v); return v
    }
    var pos = CGPoint.zero, size = CGSize.zero
    if let p = attr(kAXPositionAttribute) { AXValueGetValue(p as! AXValue, .cgPoint, &pos) }
    if let s = attr(kAXSizeAttribute) { AXValueGetValue(s as! AXValue, .cgSize, &size) }
    let title = (attr(kAXTitleAttribute) as? String) ?? ""
    let desc  = (attr(kAXDescriptionAttribute) as? String) ?? ""
    print(String(format: "[%d] x=%.1f y=%.1f w=%.1f h=%.1f  centerX=%.1f  title=%@ desc=%@",
                 i, pos.x, pos.y, size.width, size.height, pos.x + size.width/2, title, desc))
}
