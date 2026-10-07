import Foundation
import CoreGraphics
import AppKit

// clickat <x> <y>  — post a real mouse click at global display coordinates (points).
let args = CommandLine.arguments
guard args.count >= 3, let x = Double(args[1]), let y = Double(args[2]) else {
    print("usage: clickat x y"); exit(1)
}
let pt = CGPoint(x: x, y: y)
let src = CGEventSource(stateID: .hidSystemState)
guard let move = CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: pt, mouseButton: .left),
      let down = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: pt, mouseButton: .left),
      let up = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: pt, mouseButton: .left) else {
    print("event create failed"); exit(1)
}
move.post(tap: .cghidEventTap)
usleep(120_000)
down.post(tap: .cghidEventTap)
usleep(60_000)
up.post(tap: .cghidEventTap)
print("clicked at \(x),\(y)")
