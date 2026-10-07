import AppKit

// 纯状态栏应用（LSUIElement）：没有主窗口，也不需要 SwiftUI App/Scene。
// 自己建立 NSApplication 才能完全控制状态栏项与弹窗位置。
@MainActor
func runApp() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}

MainActor.assumeIsolated { runApp() }
