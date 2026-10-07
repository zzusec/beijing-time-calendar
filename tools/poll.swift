import Foundation
import CoreGraphics

// poll <pid> <seconds> — print every frame change of layer>20 windows owned by pid,
// so we can watch how the MenuBarExtra panel is sized/positioned as it appears.
let args = CommandLine.arguments
guard args.count >= 3, let pid = Int(args[1]) else { print("usage: poll pid seconds"); exit(1) }
let secs = Double(args[2]) ?? 3.0
var last: [String: String] = [:]
let deadline = Date().addingTimeInterval(secs)
while Date() < deadline {
    let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list {
        guard (w[kCGWindowOwnerPID as String] as? Int) == pid else { continue }
        let layer = (w[kCGWindowLayer as String] as? Int) ?? -1
        guard layer > 20 else { continue }
        let wid = (w[kCGWindowNumber as String] as? Int) ?? 0
        guard let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
        let x = (b["X"] as? Double) ?? 0, y = (b["Y"] as? Double) ?? 0
        let ww = (b["Width"] as? Double) ?? 0, hh = (b["Height"] as? Double) ?? 0
        let key = "\(wid)"
        let val = String(format: "x=%.1f y=%.1f w=%.1f h=%.1f  midX=%.1f", x, y, ww, hh, x + ww / 2)
        if last[key] != val {
            last[key] = val
            let t = Date().timeIntervalSince1970
            print(String(format: "%.3f layer=%-4d win=%d %@", t, layer, wid, val))
            fflush(stdout)
        }
    }
    usleep(8000)
}
