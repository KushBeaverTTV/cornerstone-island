// Draws the app icon: swift icon.swift out.png
import AppKit

let size = 1024.0
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(shape); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)
ctx.saveGState(); ctx.addPath(shape); ctx.clip()
let space = CGColorSpaceCreateDeviceRGB()
let back = CGGradient(colorsSpace: space, colors: [NSColor(red: 0.16, green: 0.17, blue: 0.21, alpha: 1).cgColor, NSColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(back, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()
// A black island with an accent dot, hanging from the top of the tile.
let pill = CGRect(x: 232, y: 560, width: 560, height: 170)
ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 85, cornerHeight: 85, transform: nil))
ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
ctx.addPath(CGPath(roundedRect: pill.insetBy(dx: 3, dy: 3), cornerWidth: 82, cornerHeight: 82, transform: nil))
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor); ctx.setLineWidth(6); ctx.strokePath()
ctx.setFillColor(NSColor(red: 0.35, green: 0.62, blue: 1.0, alpha: 1).cgColor)
ctx.fillEllipse(in: CGRect(x: 292, y: 615, width: 60, height: 60))
ctx.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
for (i, h) in [34.0, 70, 50, 24].enumerated() {
    let r = CGRect(x: 640 + Double(i) * 30, y: 645 - h / 2, width: 16, height: h)
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: 8, cornerHeight: 8, transform: nil)); ctx.fillPath()
}
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
