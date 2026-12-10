import AppKit
import SwiftUI

// Renders views offscreen to PNG (no screen-recording permission needed).
@MainActor func snap<V: View>(_ view: V, _ size: CGSize, _ name: String, dark: Bool = true) {
    let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
    w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
    w.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    host.layoutSubtreeIfNeeded()
    host.wantsLayer = true
    host.layer?.backgroundColor = (dark ? NSColor(white: 0.12, alpha: 1) : NSColor.windowBackgroundColor).cgColor
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    let scale: CGFloat = 2
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    let cg = ctx.cgContext
    cg.scaleBy(x: scale, y: scale)
    // CALayer renders with origin bottom-left; AppKit flipped content needs a flip
    NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
        host.layer?.render(in: cg)
    }
    let out = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name + ".png")
    try? rep.representation(using: .png, properties: [:])?.write(to: out)
    print("wrote", out.path)
}

MainActor.assumeIsolated {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    renderAll()
}
