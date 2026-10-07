import Foundation
import Vision
import AppKit

let args = CommandLine.arguments
guard args.count > 1 else { print("usage: ocr <image>"); exit(1) }
let url = URL(fileURLWithPath: args[1])
guard let img = NSImage(contentsOf: url),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("cannot load image"); exit(1)
}
let req = VNRecognizeTextRequest()
req.recognitionLevel = .accurate
req.recognitionLanguages = ["zh-Hans", "en-US"]
req.usesLanguageCorrection = false
let handler = VNImageRequestHandler(cgImage: cg, options: [:])
do { try handler.perform([req]) } catch { print("ocr failed: \(error)"); exit(1) }
guard let obs = req.results else { print("no results"); exit(0) }

struct Line { let text: String; let x: Double; let y: Double }
var lines: [Line] = []
for o in obs {
    guard let c = o.topCandidates(1).first else { continue }
    let bb = o.boundingBox
    lines.append(Line(text: c.string, x: Double(bb.minX), y: Double(1 - bb.maxY)))
}
lines.sort { a, b in
    if abs(a.y - b.y) < 0.012 { return a.x < b.x }
    return a.y < b.y
}
for l in lines { print(String(format: "%.3f %.3f\t%@", l.y, l.x, l.text)) }
