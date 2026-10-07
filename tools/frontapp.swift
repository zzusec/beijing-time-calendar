import AppKit
// frontapp — print the frontmost app and whether our app is active
let ws = NSWorkspace.shared
if let f = ws.frontmostApplication {
    print("frontmost: \(f.localizedName ?? "?") pid=\(f.processIdentifier) active=\(f.isActive)")
}
print("NSApp active (this tool): \(NSApp.isActive)")
