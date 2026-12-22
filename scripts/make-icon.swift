// Draws the placeholder app icon. Run from the repo root: swift scripts/make-icon.swift
import AppKit

let folder = "MacPowerUtils/Assets.xcassets/AppIcon.appiconset"
var images: [[String: String]] = []

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.12, green: 0.23, blue: 0.54, alpha: 1),
               ending: NSColor(srgbRed: 0.18, green: 0.55, blue: 0.86, alpha: 1))!.draw(in: tile, angle: 90)

    // Two switches: one on, one off.
    for (y, isOn) in [(CGFloat(540), true), (CGFloat(284), false)] {
        NSColor.white.withAlphaComponent(isOn ? 1 : 0.35).setFill()
        NSBezierPath(roundedRect: NSRect(x: 292, y: y, width: 440, height: 200), xRadius: 100, yRadius: 100).fill()
        (isOn ? NSColor(srgbRed: 0.15, green: 0.39, blue: 0.70, alpha: 1) : .white).setFill()
        NSBezierPath(ovalIn: NSRect(x: isOn ? 556 : 316, y: y + 24, width: 152, height: 152)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)@\(scale)x.png"
        try draw(points * scale).write(to: URL(fileURLWithPath: "\(folder)/\(name)"))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: URL(fileURLWithPath: "\(folder)/Contents.json"))
