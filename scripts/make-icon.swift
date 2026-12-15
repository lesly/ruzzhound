// Draws the app icon: a hound on a shield. Run: swift scripts/make-icon.swift
import AppKit

let folder = "App/Assets.xcassets/AppIcon.appiconset"
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

func color(_ hex: Int) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

/// A bloodhound's head seen from the front: long ears, long muzzle, big nose.
func drawHound(in context: CGContext) {
    func fill(_ path: CGPath, _ hex: Int) {
        context.addPath(path)
        context.setFillColor(color(hex))
        context.fillPath()
    }
    func ellipse(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height), transform: nil)
    }
    let head = CGMutablePath()
    head.move(to: CGPoint(x: 512, y: 690))
    head.addCurve(to: CGPoint(x: 612, y: 590), control1: CGPoint(x: 580, y: 690), control2: CGPoint(x: 612, y: 650))
    head.addCurve(to: CGPoint(x: 590, y: 420), control1: CGPoint(x: 612, y: 520), control2: CGPoint(x: 596, y: 480))
    head.addCurve(to: CGPoint(x: 512, y: 350), control1: CGPoint(x: 586, y: 375), control2: CGPoint(x: 556, y: 350))
    head.addCurve(to: CGPoint(x: 434, y: 420), control1: CGPoint(x: 468, y: 350), control2: CGPoint(x: 438, y: 375))
    head.addCurve(to: CGPoint(x: 412, y: 590), control1: CGPoint(x: 428, y: 480), control2: CGPoint(x: 412, y: 520))
    head.addCurve(to: CGPoint(x: 512, y: 690), control1: CGPoint(x: 412, y: 650), control2: CGPoint(x: 444, y: 690))
    fill(head, 0x0F55BD)

    let ear = CGMutablePath()
    ear.move(to: CGPoint(x: 452, y: 672))
    ear.addCurve(to: CGPoint(x: 334, y: 560), control1: CGPoint(x: 388, y: 690), control2: CGPoint(x: 348, y: 640))
    ear.addCurve(to: CGPoint(x: 364, y: 404), control1: CGPoint(x: 322, y: 490), control2: CGPoint(x: 330, y: 412))
    ear.addCurve(to: CGPoint(x: 424, y: 540), control1: CGPoint(x: 400, y: 396), control2: CGPoint(x: 420, y: 470))
    ear.addCurve(to: CGPoint(x: 452, y: 672), control1: CGPoint(x: 426, y: 590), control2: CGPoint(x: 432, y: 640))
    fill(ear, 0x07306F)
    var mirror = CGAffineTransform(translationX: 1024, y: 0).scaledBy(x: -1, y: 1)
    fill(ear.copy(using: &mirror)!, 0x07306F)

    fill(ellipse(470, 574, 34, 40), 0xFFFFFF)
    fill(ellipse(554, 574, 34, 40), 0xFFFFFF)
    fill(ellipse(512, 426, 132, 108), 0xFFFFFF)
    fill(ellipse(512, 452, 78, 50), 0x07306F)
}

/// Drawn on a 1024 point canvas, following Apple's macOS icon grid (824 point tile, 100 point margin).
func draw(in context: CGContext) {
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.3))
    context.addPath(tile)
    context.setFillColor(color(0x0B4FA8))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tile)
    context.clip()
    let blue = CGGradient(colorsSpace: nil, colors: [color(0x2B7DE9), color(0x0A3F8F)] as CFArray, locations: nil)!
    context.drawLinearGradient(blue, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    let shield = CGMutablePath()
    shield.move(to: CGPoint(x: 512, y: 790))
    shield.addCurve(to: CGPoint(x: 740, y: 706), control1: CGPoint(x: 580, y: 738), control2: CGPoint(x: 660, y: 710))
    shield.addLine(to: CGPoint(x: 740, y: 530))
    shield.addCurve(to: CGPoint(x: 512, y: 234), control1: CGPoint(x: 740, y: 390), control2: CGPoint(x: 640, y: 286))
    shield.addCurve(to: CGPoint(x: 284, y: 530), control1: CGPoint(x: 384, y: 286), control2: CGPoint(x: 284, y: 390))
    shield.addLine(to: CGPoint(x: 284, y: 706))
    shield.addCurve(to: CGPoint(x: 512, y: 790), control1: CGPoint(x: 364, y: 710), control2: CGPoint(x: 444, y: 738))
    context.addPath(shield)
    context.setFillColor(color(0xFFD500))
    context.fillPath()

    drawHound(in: context)
}

var images: [String] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw(in: context)
        let name = "icon_\(points)@\(scale)x.png"
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: "\(folder)/\(name)"))
        images.append(#"{"filename":"\#(name)","idiom":"mac","scale":"\#(scale)x","size":"\#(points)x\#(points)"}"#)
    }
}
let info = #""info":{"author":"xcode","version":1}"#
try "{\"images\":[\(images.joined(separator: ","))],\(info)}".write(toFile: "\(folder)/Contents.json", atomically: true, encoding: .utf8)
try "{\(info)}".write(toFile: "App/Assets.xcassets/Contents.json", atomically: true, encoding: .utf8)
