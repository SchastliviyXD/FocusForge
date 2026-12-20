import SwiftUI
import AppKit

/// User actions shared by the popover, settings and break screen (incl. strict-mode friction).
@MainActor
final class Actions {
    static let shared = Actions()
    var openSettings: () -> Void = {}
    var closePopover: () -> Void = {}

    private var engine: Engine { Engine.shared }

    func primary() {
        if engine.phase == .idle { engine.start() }
        else if engine.isPaused { engine.resume() }
        else if !engine.isFocusLocked { engine.pause() }
    }
    func skip() {
        if engine.isFocusLocked { closePopover(); guard confirmPhrase(reason: "skip this focus block") else { return } }
        engine.skip()
    }
    func stop() {
        if engine.isFocusLocked { closePopover(); guard confirmPhrase(reason: "stop this focus block") else { return } }
        engine.stop()
    }
    func startFocusNow() { engine.startFocus() }

    func confirmPhrase(reason: String) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Strict mode is on"
        a.informativeText = "\(fmt(engine.remaining)) left. To \(reason), type exactly:\n\n\(strictPhrase)"
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        f.placeholderString = strictPhrase
        a.accessoryView = f
        a.addButton(withTitle: "Keep focusing"); a.addButton(withTitle: "Break focus")
        a.window.initialFirstResponder = f
        let r = a.runModal()
        return r == .alertSecondButtonReturn
            && f.stringValue.trimmingCharacters(in: .whitespaces).lowercased() == strictPhrase.lowercased()
    }
}

struct PopoverView: View {
    @ObservedObject var engine = Engine.shared
    @ObservedObject var store = Store.shared
    @State private var today = SessionLog.today()

    private var mode: FocusMode { store.mode }
    private var shownPhase: Phase { engine.phase == .idle ? engine.nextPhase : engine.phase }
    private var color: Color { Theme.color(for: shownPhase, mode: mode) }
    private var total: TimeInterval { max(1, engine.duration(of: shownPhase)) }
    private var remaining: TimeInterval { engine.phase == .idle ? engine.duration(of: engine.nextPhase) : engine.remaining }
    private var progress: Double { engine.phase == .idle ? 0 : 1 - remaining / total }
    private var locked: Bool { engine.isFocusLocked }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 16).padding(.top, 14)

            ZStack {
                ProgressRing(progress: progress, color: color, lineWidth: 9)
                VStack(spacing: 4) {
                    Text(shownPhase.label.uppercased())
                        .font(.system(size: 11, weight: .bold)).tracking(1.6)
                        .foregroundColor(color)
                    Text(fmt(remaining))
                        .font(.system(size: 46, weight: .semibold, design: .rounded).monospacedDigit())
                    cycleDots
                }
            }
            .frame(width: 196, height: 196)
            .padding(.top, 18).padding(.bottom, 18)

            taskField.padding(.horizontal, 16)

            controls.padding(.horizontal, 16).padding(.top, 14)

            Divider().padding(.top, 16)
            footer.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(width: 320)
        .onAppear { today = SessionLog.today() }
        .onChange(of: engine.phase) { _ in today = SessionLog.today() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { ModeMenu.shared.show() } label: {
                HStack(spacing: 9) {
                    ModeBadge(icon: mode.icon, color: Theme.accent(mode.colorIndex), size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(mode.name).font(.system(size: 13, weight: .semibold))
                        Text("\(mode.focusMinutes) · \(mode.shortBreakMinutes) · \(mode.longBreakMinutes) min")
                            .font(.system(size: 11)).foregroundColor(.secondary)
                    }
                    if engine.phase == .idle {
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundColor(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(engine.phase == .idle ? "Switch mode" : "Stop the timer to switch modes")
            .disabled(engine.phase != .idle)

            Spacer()
            if mode.strict {
                Label("Strict", systemImage: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                    .foregroundColor(.orange)
            }
            Button { Actions.shared.openSettings() } label: {
                Image(systemName: "gearshape").font(.system(size: 14))
            }
            .buttonStyle(.plain).foregroundColor(.secondary)
            .keyboardShortcut(",", modifiers: .command)
            .help("Settings & stats (⌘,)")
        }
    }

    private var cycleDots: some View {
        HStack(spacing: 5) {
            ForEach(0..<max(1, mode.sessionsBeforeLongBreak), id: \.self) { i in
                Circle()
                    .fill(i < engine.cycleCount ? color : Color.primary.opacity(0.15))
                    .frame(width: 6, height: 6)
            }
        }.padding(.top, 2)
    }

    private var taskField: some View {
        HStack(spacing: 8) {
            Image(systemName: "scope").foregroundColor(color)
            TextField("What's the one thing?", text: $store.task)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .disabled(locked)
        }
        .padding(.horizontal, 12).frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.primary.opacity(0.08)))
    }

    private var primaryTitle: String {
        switch engine.phase {
        case .idle: return engine.nextPhase == .focus ? "Start focus" : "Start \(engine.nextPhase.label.lowercased())"
        default: return engine.isPaused ? "Resume" : (locked ? "Locked in" : "Pause")
        }
    }
    private var primaryIcon: String {
        if engine.phase == .idle || engine.isPaused { return "play.fill" }
        return locked ? "lock.fill" : "pause.fill"
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button { Actions.shared.primary() } label: { Label(primaryTitle, systemImage: primaryIcon) }
                .buttonStyle(PillButtonStyle(color: color))
                .disabled(engine.phase != .idle && !engine.isPaused && locked)
                .keyboardShortcut(.defaultAction)

            if engine.phase == .idle && engine.nextPhase.isBreak {
                Button { Actions.shared.startFocusNow() } label: { Image(systemName: "forward.end.fill") }
                    .buttonStyle(CircleIconButtonStyle()).help("Skip break, start focus")
            } else if engine.phase != .idle {
                Button { Actions.shared.skip() } label: { Image(systemName: "forward.end.fill") }
                    .buttonStyle(CircleIconButtonStyle()).help(engine.phase == .focus ? "Skip to break" : "Skip break")
                Button { Actions.shared.stop() } label: { Image(systemName: "stop.fill") }
                    .buttonStyle(CircleIconButtonStyle()).help("Stop")
            }
        }
    }

    private var footer: some View {
        HStack {
            Image(systemName: "flame.fill").foregroundColor(.orange).font(.system(size: 11))
            Text("Today  ").font(.system(size: 12)).foregroundColor(.secondary)
                + Text("\(today.count) blocks · \(fmtMinutes(today.minutes))").font(.system(size: 12, weight: .medium))
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.plain).font(.system(size: 12)).foregroundColor(.secondary)
        }
    }
}
