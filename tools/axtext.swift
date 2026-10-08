import Foundation
import AppKit
import ApplicationServices

// axtext <pid> — dump every visible text / button title in the app's AX tree.
let args = CommandLine.arguments
guard args.count > 1, let pid = pid_t(args[1]) else { print("usage: axtext <pid>"); exit(1) }
let app = AXUIElementCreateApplication(pid)

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}
func str(_ el: AXUIElement, _ name: String) -> String? { attr(el, name) as? String }
func kids(_ el: AXUIElement) -> [AXUIElement] {
    (attr(el, kAXChildrenAttribute as String) as? [AXUIElement]) ?? []
}

var found: [(String, String)] = []   // (role, text)

func walk(_ el: AXUIElement, _ depth: Int) {
    guard depth < 40 else { return }
    let role = str(el, kAXRoleAttribute as String) ?? "?"
    for key in [kAXValueAttribute as String, kAXTitleAttribute as String, kAXDescriptionAttribute as String] {
        if let t = str(el, key), !t.isEmpty {
            found.append((role, t))
            break
        }
    }
    for c in kids(el) { walk(c, depth + 1) }
}

if let windows = attr(app, kAXWindowsAttribute as String) as? [AXUIElement], !windows.isEmpty {
    for w in windows { walk(w, 0) }
} else {
    walk(app, 0)
}

print("pid \(pid) — \(found.count) text nodes")
for (role, t) in found {
    let short = role.replacingOccurrences(of: "AX", with: "")
    print("  [\(short)] \(t)")
}