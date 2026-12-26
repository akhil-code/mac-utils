// Draws the "su" logo as the app icon and the menu bar icon.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

let assets = "SudoBar/Assets.xcassets"

/// The logo: a rounded tile with "su" cut out of it, 22 x 16 points, origin at the bottom left.
let logoSize = CGSize(width: 22, height: 16)
let logo: CGPath = {
    let system = NSFont.systemFont(ofSize: 13, weight: .bold)
    let font = NSFont(descriptor: system.fontDescriptor.withDesign(.rounded)!, size: 13)!
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "su", attributes: [.font: font]))

    let letters = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        for index in 0..<CTRunGetGlyphCount(run) {
            var glyph = CGGlyph()
            var position = CGPoint.zero
            CTRunGetGlyphs(run, CFRange(location: index, length: 1), &glyph)
            CTRunGetPositions(run, CFRange(location: index, length: 1), &position)
            let outline = CTFontCreatePathForGlyph(font, glyph, nil)!
            letters.addPath(outline, transform: CGAffineTransform(translationX: position.x, y: position.y))
        }
    }
    let box = letters.boundingBoxOfPath
    var center = CGAffineTransform(translationX: logoSize.width / 2 - box.midX, y: logoSize.height / 2 - box.midY)
    return CGPath(roundedRect: CGRect(origin: .zero, size: logoSize), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
        .subtracting(letters.copy(using: &center)!)
}()

func writeContents(_ contents: [String: Any], to folder: String) throws {
    var contents = contents
    contents["info"] = ["author": "xcode", "version": 1]
    try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
        .write(to: URL(fileURLWithPath: "\(folder)/Contents.json"))
}

// MARK: Menu bar icon

/// SVG path data. SVG counts y from the top, so y is flipped.
func svgData(_ path: CGPath) -> String {
    var data = ""
    path.applyWithBlock { element in
        let (command, count) = switch element.pointee.type {
        case .moveToPoint: ("M", 1)
        case .addLineToPoint: ("L", 1)
        case .addQuadCurveToPoint: ("Q", 2)
        case .addCurveToPoint: ("C", 3)
        case .closeSubpath: ("Z", 0)
        @unknown default: fatalError("Unknown path element")
        }
        let points = (0..<count).map { index in
            let point = element.pointee.points[index]
            return String(format: "%.3f %.3f", point.x, logoSize.height - point.y)
        }
        data += command + points.joined(separator: " ")
    }
    return data
}

let menuBarFolder = "\(assets)/MenuBarIcon.imageset"
try FileManager.default.createDirectory(atPath: menuBarFolder, withIntermediateDirectories: true)
try """
<svg xmlns="http://www.w3.org/2000/svg" width="22" height="16" viewBox="0 0 22 16"><path d="\(svgData(logo))"/></svg>

""".write(toFile: "\(menuBarFolder)/su.svg", atomically: true, encoding: .utf8)
// A template image: macOS colors it to suit the menu bar.
try writeContents([
    "images": [["idiom": "universal", "filename": "su.svg"]],
    "properties": ["preserves-vector-representation": true, "template-rendering-intent": "template"],
], to: menuBarFolder)

// MARK: App icon

func drawAppIcon(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    let background = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.12, green: 0.23, blue: 0.54, alpha: 1),
               ending: NSColor(srgbRed: 0.18, green: 0.55, blue: 0.86, alpha: 1))!.draw(in: background, angle: 90)

    let logoScale = 616 / logoSize.width
    context.translateBy(x: 512 - logoSize.width * logoScale / 2, y: 512 - logoSize.height * logoScale / 2)
    context.scaleBy(x: logoScale, y: logoScale)
    context.addPath(logo)
    context.setFillColor(.white)
    context.fillPath()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let appIconFolder = "\(assets)/AppIcon.appiconset"
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)@\(scale)x.png"
        try drawAppIcon(points * scale).write(to: URL(fileURLWithPath: "\(appIconFolder)/\(name)"))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
try writeContents(["images": images], to: appIconFolder)
