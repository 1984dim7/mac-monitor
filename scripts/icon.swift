// Draws the app icon (1024x1024 PNG). Usage: swift scripts/icon.swift out.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824pt rounded square centred on a 1024 canvas.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(shape); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
ctx.restoreGState()

// Graphite background
ctx.saveGState()
ctx.addPath(shape); ctx.clip()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [NSColor(srgbRed: 0.20, green: 0.22, blue: 0.25, alpha: 1).cgColor,
                             NSColor(srgbRed: 0.09, green: 0.10, blue: 0.12, alpha: 1).cgColor] as CFArray,
                    locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])

// Grid lines
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.07).cgColor)
ctx.setLineWidth(4)
for y in stride(from: 300.0, through: 740.0, by: 110.0) {
    ctx.move(to: CGPoint(x: 170, y: y)); ctx.addLine(to: CGPoint(x: 854, y: y))
}
ctx.strokePath()

// Sparkline: a calm signal that spikes and settles.
let pts: [CGPoint] = [
    CGPoint(x: 170, y: 380), CGPoint(x: 260, y: 400), CGPoint(x: 340, y: 370), CGPoint(x: 420, y: 430),
    CGPoint(x: 490, y: 650), CGPoint(x: 560, y: 470), CGPoint(x: 640, y: 520), CGPoint(x: 730, y: 480),
    CGPoint(x: 854, y: 560),
]
let line = CGMutablePath()
line.move(to: pts[0])
for i in 1..<pts.count {
    let p0 = pts[i - 1], p1 = pts[i]
    let mx = (p0.x + p1.x) / 2
    line.addCurve(to: p1, control1: CGPoint(x: mx, y: p0.y), control2: CGPoint(x: mx, y: p1.y))
}
let area = line.mutableCopy()!
area.addLine(to: CGPoint(x: 854, y: 100)); area.addLine(to: CGPoint(x: 170, y: 100)); area.closeSubpath()

let orange = NSColor(srgbRed: 1.0, green: 0.56, blue: 0.24, alpha: 1)
ctx.saveGState()
ctx.addPath(area); ctx.clip()
let fill = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                      colors: [orange.withAlphaComponent(0.38).cgColor, orange.withAlphaComponent(0).cgColor] as CFArray,
                      locations: [0, 1])!
ctx.drawLinearGradient(fill, start: CGPoint(x: 0, y: 650), end: CGPoint(x: 0, y: 160), options: [])
ctx.restoreGState()

ctx.addPath(line)
ctx.setStrokeColor(orange.cgColor)
ctx.setLineWidth(30); ctx.setLineCap(.round); ctx.setLineJoin(.round)
ctx.strokePath()

// Live dot at the end
let end = pts.last!
ctx.setFillColor(NSColor.white.cgColor)
ctx.fillEllipse(in: CGRect(x: end.x - 30, y: end.y - 30, width: 60, height: 60))
ctx.setFillColor(orange.cgColor)
ctx.fillEllipse(in: CGRect(x: end.x - 17, y: end.y - 17, width: 34, height: 34))
ctx.restoreGState()

// Hairline edge
ctx.addPath(shape)
ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
ctx.setLineWidth(3)
ctx.strokePath()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
