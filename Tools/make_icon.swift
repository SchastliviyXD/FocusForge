// Usage: swift make_icon.swift <glyph.svg> <out.iconset dir>
import AppKit
let args = CommandLine.arguments
let glyph = NSImage(contentsOf: URL(fileURLWithPath: args[1]))!
let outDir = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // macOS icon grid: 824/1024 body, ~185/1024 corner radius
    let inset = s * 100 / 1024, body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let path = NSBezierPath(roundedRect: body, xRadius: s * 185 / 1024, yRadius: s * 185 / 1024)
    // soft drop shadow
    NSGraphicsContext.current!.saveGraphicsState()
    let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(0.35); sh.shadowBlurRadius = s * 0.025; sh.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    sh.set(); NSColor.black.setFill(); path.fill()
    NSGraphicsContext.current!.restoreGraphicsState()
    // gradient body: indigo -> violet
    NSGradient(colors: [NSColor(red: 0.55, green: 0.36, blue: 0.98, alpha: 1), NSColor(red: 0.30, green: 0.32, blue: 0.95, alpha: 1)])!
        .draw(in: path, angle: -65)
    // subtle top highlight
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), NSColor.white.withAlphaComponent(0)])!
        .draw(in: NSBezierPath(roundedRect: NSRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2),
                               xRadius: s * 185 / 1024, yRadius: s * 185 / 1024), angle: -90)
    // white glyph (tint the SVG via sourceAtop)
    let g = s * 0.50, gRect = NSRect(x: (s - g) / 2, y: (s - g) / 2, width: g, height: g)
    let tinted = NSImage(size: gRect.size, flipped: false) { r in
        glyph.draw(in: r); NSColor.white.set(); r.fill(using: .sourceAtop); return true
    }
    tinted.draw(in: gRect)
    // orange focus dot in the centre
    let d = s * 0.085
    NSColor(red: 1.0, green: 0.55, blue: 0.25, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: (s - d) / 2, y: (s - d) / 2, width: d, height: d)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: outDir.appendingPathComponent("icon_\(name).png"))
}
print("ok")
