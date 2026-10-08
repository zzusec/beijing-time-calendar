import Foundation
import AppKit
import ApplicationServices

// axpress <pid> <label> — find a button whose title/value contains <label> and AXPress it.
let args = CommandLine.arguments
guard args.count > 2, let pid = pid_t(args[1]) else { print("usage: axpress <pid> <label>"); exit(1) }
let label = args[2]
let app = AXUIElementCreateApplication(pid)

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}
func str(_ el: AXUIElement, _ name: String) -> String? { attr(el, name) as? String }
func kids(_ el: AXUIElement) -> [AXUIElement] {
    (attr(el, kAXChildrenAttribute as String) as? [AXUIElement]) ?? []
}

var hit: AXUIElement?
func walk(_ el: AXUIElement, _ depth: Int) {
    guard depth < 40, hit == nil else { return }
    let role = str(el, kAXRoleAttribute as String) ?? ""
    let text = [kAXTitleAttribute as String, kAXValueAttribute as String, kAXDescriptionAttribute as String]
        .compactMap { str(el, $0) }.joined(separator: " ")
    if (role.contains("Button") || role.contains("MenuBarItem")) && text.contains(label) { hit = el; return }
    for c in kids(el) { walk(c, depth + 1) }
}

// 从 app 根开始走，确保状态栏项（不属于任何 window）也能找到
walk(app, 0)
if hit == nil, let windows = attr(app, kAXWindowsAttribute as String) as? [AXUIElement] {
    for w in windows { walk(w, 0) }
}

guard let button = hit else { print("未找到按钮: \(label)"); exit(2) }
let err = AXUIElementPerformAction(button, kAXPressAction as CFString)
print(err == .success ? "已按下: \(label)" : "按下失败: \(err.rawValue)")