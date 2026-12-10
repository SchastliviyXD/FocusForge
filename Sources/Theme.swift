import SwiftUI
import AppKit

enum Theme {
    /// Mode accent palette (index stored on the mode).
    static let palette: [Color] = [
        Color(red: 0.42, green: 0.40, blue: 0.98),  // indigo
        Color(red: 1.00, green: 0.48, blue: 0.24),  // orange
        Color(red: 0.12, green: 0.74, blue: 0.70),  // teal
        Color(red: 0.95, green: 0.33, blue: 0.55),  // pink
        Color(red: 0.30, green: 0.75, blue: 0.35),  // green
        Color(red: 0.25, green: 0.58, blue: 1.00),  // blue
    ]
    static func accent(_ i: Int) -> Color { palette[((i % palette.count) + palette.count) % palette.count] }
    static let breakColor = Color(red: 0.20, green: 0.78, blue: 0.55)

    /// Lucide icon names (bundled SVGs in Resources/icons, ISC licence).
    static let icons = ["brain", "send", "timer", "target", "book-open", "chart-column", "pen-line", "code-xml",
                        "phone", "graduation-cap", "dumbbell", "leaf", "zap", "coffee", "flame", "focus"]

    static func color(for phase: Phase, mode: FocusMode) -> Color {
        phase.isBreak ? breakColor : accent(mode.colorIndex)
    }
}

/// Native blur (NSVisualEffectView) for overlays and toasts.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material; v.blendingMode = blending; v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material; v.blendingMode = blending
    }
}

/// Loads bundled Lucide SVGs as template images (falls back to SF Symbols for old configs).
enum Icons {
    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor static func image(_ name: String) -> NSImage? {
        if let c = cache[name] { return c }
        let candidates = [Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "icons"),
                          URL(fileURLWithPath: "Resources/icons/\(name).svg")]
        for case let url? in candidates where FileManager.default.fileExists(atPath: url.path) {
            if let img = NSImage(contentsOf: url) { img.isTemplate = true; cache[name] = img; return img }
        }
        return nil
    }

    /// Image for menus (NSMenuItem.image).
    @MainActor static func menuImage(_ name: String) -> NSImage? {
        if let img = image(name)?.copy() as? NSImage { img.size = NSSize(width: 16, height: 16); return img }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
}

struct Glyph: View {
    var name: String
    var size: CGFloat
    var body: some View {
        if let img = Icons.image(name) {
            Image(nsImage: img).renderingMode(.template).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: name).font(.system(size: size * 0.9, weight: .semibold))
        }
    }
}

/// Rounded square with a Lucide glyph — the mode's "app icon".
struct ModeBadge: View {
    var icon: String
    var color: Color
    var size: CGFloat = 28
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [color, color.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 0.5))
            .frame(width: size, height: size)
            .overlay(Glyph(name: icon, size: size * 0.52).foregroundColor(.white))
    }
}

/// Progress ring with soft track and gradient stroke.
struct ProgressRing: View {
    var progress: Double          // 0...1, how much is DONE
    var color: Color
    var lineWidth: CGFloat = 10
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(AngularGradient(colors: [color.opacity(0.55), color], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * max(0.001, progress))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress > 0.002 ? 1 : 0)
                .animation(.linear(duration: 0.5), value: progress)
        }
    }
}

/// Wrapping row layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

/// Small pill used for apps and domains.
struct Chip: View {
    var title: String
    var appPath: String? = nil
    var systemImage: String? = nil
    var onRemove: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let p = appPath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: p)).resizable().frame(width: 16, height: 16)
            } else if let s = systemImage {
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
            }
            Text(title).font(.system(size: 12)).lineLimit(1)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundColor(.secondary)
                }.buttonStyle(.plain)
            }
        }
        .padding(.leading, 7).padding(.trailing, onRemove == nil ? 9 : 7).padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .overlay(Capsule().stroke(Color.primary.opacity(0.08)))
    }
}

/// − [ 25 min ] + control with a fixed width so every row lines up.
struct DurationControl: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step: Int = 5
    var unit: String = "min"
    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus") { value = max(range.lowerBound, value - (value > step ? step : 1)) }
            Text("\(value) \(unit)")
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .frame(width: 74)
            stepButton("plus") { value = min(range.upperBound, value < step ? value + 1 : value + step) }
        }
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.08)))
    }
    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).frame(width: 28, height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Toggle row with title + explanation, aligned like System Settings.
struct ToggleRow: View {
    var title: String
    var detail: String
    @Binding var isOn: Bool
    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.toggleStyle(.switch)
    }
}

/// Big filled pill button.
struct PillButtonStyle: ButtonStyle {
    var color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity).frame(height: 38)
            .background(Capsule().fill(color.opacity(configuration.isPressed ? 0.75 : 1)))
            .shadow(color: color.opacity(0.35), radius: 8, y: 3)
    }
}

/// Round secondary icon button.
struct CircleIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .frame(width: 38, height: 38)
            .background(Circle().fill(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08)))
    }
}

/// Opens a native menu of modes (keeps the coloured badge, unlike SwiftUI Menu labels).
@MainActor
final class ModeMenu: NSObject {
    static let shared = ModeMenu()
    func show() {
        let menu = NSMenu()
        for m in Store.shared.modes {
            let item = NSMenuItem(title: m.name, action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = m.id.uuidString
            item.state = m.id == Store.shared.selectedModeID ? .on : .off
            item.image = Icons.menuImage(m.icon)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let edit = NSMenuItem(title: "Edit modes…", action: #selector(edit), keyEquivalent: "")
        edit.target = self
        menu.addItem(edit)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
    @objc private func pick(_ sender: NSMenuItem) {
        if let s = sender.representedObject as? String, let id = UUID(uuidString: s) { Store.shared.selectedModeID = id }
    }
    @objc private func edit() { Actions.shared.openSettings() }
}
