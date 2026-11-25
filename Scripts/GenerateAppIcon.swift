import AppKit
import Foundation

// Run from the project directory: swift Scripts/GenerateAppIcon.swift
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("App/Resources/Assets.xcassets")
let stack = root.appendingPathComponent("AppIcon.solidimagestack")
let manager = FileManager.default
let info: [String: Any] = ["author": "xcode", "version": 1]

func json(_ value: [String: Any], at url: URL) throws {
    try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}

func drawLayer(_ name: String, draw: (CGContext) -> Void) throws {
    let folder = stack.appendingPathComponent("\(name).solidimagestacklayer")
    let content = folder.appendingPathComponent("Content.imageset")
    try manager.createDirectory(at: content, withIntermediateDirectories: true)
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
                                  space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw NSError(domain: "SoundIsle.Icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to create graphics context"])
    }
    context.setAllowsAntialiasing(true)
    draw(context)
    guard let image = context.makeImage() else { throw NSError(domain: "SoundIsle.Icon", code: 2) }
    let bitmap = NSBitmapImageRep(cgImage: image)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw NSError(domain: "SoundIsle.Icon", code: 3) }
    try png.write(to: content.appendingPathComponent("Layer.png"))
    try json(["info": info], at: folder.appendingPathComponent("Contents.json"))
    try json(["info": info, "images": [["filename": "Layer.png", "idiom": "vision", "scale": "2x"]]], at: content.appendingPathComponent("Contents.json"))
}

try json(["info": info], at: root.appendingPathComponent("Contents.json"))
try json(["info": info, "layers": [
    ["filename": "Front.solidimagestacklayer"],
    ["filename": "Middle.solidimagestacklayer"],
    ["filename": "Back.solidimagestacklayer"]
]], at: stack.appendingPathComponent("Contents.json"))
try json(["info": info, "colors": [["idiom": "universal", "color": ["color-space": "srgb", "components": ["alpha": "1.000", "red": "0.720", "green": "0.950", "blue": "0.570"]]]]], at: root.appendingPathComponent("AccentColor.colorset/Contents.json"))

try drawLayer("Back") { context in
    let colors = [CGColor(red: 0.06, green: 0.17, blue: 0.15, alpha: 1), CGColor(red: 0.25, green: 0.43, blue: 0.30, alpha: 1)]
    if let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1]) {
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1024, y: 1024), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    context.setStrokeColor(CGColor(red: 0.75, green: 0.94, blue: 0.66, alpha: 0.10))
    context.setLineWidth(2)
    for index in 0..<7 {
        let size = CGFloat(490 + index * 80)
        context.strokeEllipse(in: CGRect(x: 512 - size / 2, y: 512 - size / 2, width: size, height: size))
    }
}
try drawLayer("Middle") { context in
    context.setFillColor(CGColor(red: 0.72, green: 0.95, blue: 0.57, alpha: 1))
    let heights: [CGFloat] = [100, 210, 335, 240, 145, 285, 190]
    let barWidth: CGFloat = 39
    for (index, height) in heights.enumerated() {
        let rect = CGRect(x: 275 + CGFloat(index) * 69, y: 512 - height / 2, width: barWidth, height: height)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
        context.fillPath()
    }
}
try drawLayer("Front") { context in
    context.setStrokeColor(CGColor(red: 0.89, green: 1, blue: 0.79, alpha: 0.85))
    context.setLineWidth(6)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: 300, y: 320))
    context.addCurve(to: CGPoint(x: 725, y: 320), control1: CGPoint(x: 405, y: 255), control2: CGPoint(x: 620, y: 255))
    context.strokePath()
    context.setFillColor(CGColor(red: 0.89, green: 1, blue: 0.79, alpha: 0.9))
    context.fillEllipse(in: CGRect(x: 745, y: 305, width: 14, height: 14))
}
print("Generated three 1024 × 1024 visionOS icon layers.")
