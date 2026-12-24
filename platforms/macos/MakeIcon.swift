// SPDX-License-Identifier: AGPL-3.0-only
// Run from the repository root with: swift platforms/macos/MakeIcon.swift
import AppKit

let folder = URL(fileURLWithPath: "platforms/macos/Veazy/Assets.xcassets/AppIcon.appiconset")
var icons = [[String: String]]()
func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func draw(_ c: CGContext) {
    let square = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                        cornerWidth: 188, cornerHeight: 188, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -18), blur: 26, color: color(0).copy(alpha: 0.28))
    c.addPath(square)
    c.fillPath()
    c.restoreGState()
    c.addPath(square)
    c.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [color(0x39393f), color(0x141418)] as CFArray, locations: nil)!
    c.drawLinearGradient(gradient, start: CGPoint(x: 512,y: 923), end: CGPoint(x: 512,y: 100), options: [])
    c.addPath(square)
    c.setLineWidth(8)
    c.setStrokeColor(color(0xffffff).copy(alpha: 0.15)!)
    c.strokePath()
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setLineWidth(58)
    c.setShadow(offset: .zero, blur: 44, color: color(0xff6800).copy(alpha: 0.55))
    c.setStrokeColor(color(0xff842f))
    c.addArc(center: CGPoint(x: 512, y: 483), radius: 282,
             startAngle: -.pi * 0.25, endAngle: .pi * 1.25, clockwise: false)
    c.strokePath()
    c.setShadow(offset: .zero, blur: 8, color: color(0).copy(alpha: 0.25))
    c.setFillColor(color(0xfff8ef))
    c.addPath(CGPath(roundedRect: CGRect(x: 400, y: 285, width: 224, height: 316),
                     cornerWidth: 55, cornerHeight: 55, transform: nil))
    c.addPath(CGPath(roundedRect: CGRect(x: 468, y: 577, width: 88, height: 94),
                     cornerWidth: 18, cornerHeight: 18, transform: nil))
    c.fillPath()
    c.setStrokeColor(color(0x26262c))
    c.setLineWidth(25)
    for y in [390, 447, 504] {
        c.move(to: CGPoint(x: 465,y: y))
        c.addLine(to: CGPoint(x: 559,y: y))
        c.strokePath()
    }
}
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        let ratio = CGFloat(n) / 1024
        context.cgContext.scaleBy(x: ratio, y: ratio)
        draw(context.cgContext)
        let file = "Veazy-\(n).png"
        try image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(file))
        icons.append(["idiom": "mac", "size":"\(size)x\(size)", "scale":"\(scale)x", "filename": file])
    }
}
let catalog: [String: Any] = ["images":icons, "info":["author":"xcode", "version":1]]
try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys])
    .write(to: folder.appendingPathComponent("Contents.json"))
