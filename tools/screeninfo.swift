import AppKit
for s in NSScreen.screens {
    print("frame=\(s.frame) visible=\(s.visibleFrame) scale=\(s.backingScaleFactor)")
}
