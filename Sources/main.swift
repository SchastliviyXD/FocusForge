import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var overlays: [NSWindow] = []
    private var toastPanel: NSPanel?
    private var toastHide: DispatchWorkItem?
    private var lastTitle = ""

    private var store: Store { Store.shared }
    private var engine: Engine { Engine.shared }

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.target = self
            b.action = #selector(statusClicked)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            b.imagePosition = .imageLeading
        }

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: PopoverView())

        Actions.shared.openSettings = { [weak self] in self?.openSettings() }
        Actions.shared.closePopover = { [weak self] in self?.popover.performClose(nil) }

        Blocker.shared.install()
        Blocker.shared.onBlocked = { [weak self] msg in self?.showToast(msg) }
        engine.onTick = { [weak self] in self?.refreshTitle() }
        engine.onPhaseChange = { [weak self] p in
            Blocker.shared.phaseChanged(p)
            self?.updateOverlay(p)
            self?.refreshTitle()
            if p == .idle, let e = self?.engine, e.nextPhase.isBreak { self?.showToast("Focus block done. Start your break from the menu bar.") }
        }
        refreshTitle()
        if CommandLine.arguments.contains("--settings") { openSettings() }
        if CommandLine.arguments.contains("--start") { engine.startFocus() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if engine.isFocusLocked {
            popover.performClose(nil)
            if !Actions.shared.confirmPhrase(reason: "quit FocusForge") { return .terminateCancel }
        }
        engine.stop()
        return .terminateNow
    }

    /// Opening the app again (Finder, Spotlight, Launchpad, `open -a`) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    /// Left click: popover. Right click / ctrl-click: small menu with Settings and Quit.
    @objc private func statusClicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true { showContextMenu() }
        else { togglePopover() }
    }

    private func showContextMenu() {
        popover.performClose(nil)
        let m = NSMenu()
        let settings = NSMenuItem(title: "Settings & Stats…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        m.addItem(settings)
        m.addItem(.separator())
        let quit = NSMenuItem(title: "Quit FocusForge", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        m.addItem(quit)
        statusItem.menu = m
        statusItem.button?.performClick(nil)   // shows the menu anchored to the icon
        statusItem.menu = nil                  // restore left-click popover behaviour
    }

    @objc private func quitApp() { NSApp.terminate(nil) }

    @objc private func togglePopover() {
        guard let b = statusItem.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: status item

    private func refreshTitle() {
        guard let b = statusItem.button else { return }
        let symbol: String
        switch engine.phase {
        case .idle: symbol = "timer"
        case .focus: symbol = engine.isPaused ? "pause.circle" : (engine.isFocusLocked ? "lock.circle.fill" : "circle.inset.filled")
        case .shortBreak, .longBreak: symbol = engine.isPaused ? "pause.circle" : "cup.and.saucer.fill"
        }
        let title = engine.phase == .idle ? "" : " " + fmt(engine.remaining)
        let key = symbol + title
        guard key != lastTitle else { updateOverlayTime(); return }
        lastTitle = key
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "FocusForge")
        img?.isTemplate = true
        b.image = img?.withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        b.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
            .baselineOffset: 0.5,
        ])
        updateOverlayTime()
    }

    @objc func openSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 660),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "FocusForge"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.contentViewController = NSHostingController(rootView: SettingsView())
            w.setContentSize(NSSize(width: 900, height: 660))
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
            w.delegate = self
            w.center()
            settingsWindow = w
        }
        guard let w = settingsWindow else { return }
        // An accessory (menu-bar) app can't reliably take focus; become a regular app while Settings is open.
        NSApp.setActivationPolicy(.regular)
        if !w.isVisible || !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(w.frame) }) { w.center() }
        if w.isMiniaturized { w.deminiaturize(nil) }
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
        if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: break overlay

    private func breakView() -> BreakScreen {
        BreakScreen(phase: engine.phase, remaining: engine.remaining, total: engine.duration(of: engine.phase),
                    strict: store.mode.strict, onSkip: { Engine.shared.skip() })
    }

    private func updateOverlayTime() {
        for o in overlays { (o.contentView as? NSHostingView<BreakScreen>)?.rootView = breakView() }
    }

    private func updateOverlay(_ p: Phase) {
        let want = p.isBreak && store.mode.breakScreen
        if !want { overlays.forEach { $0.orderOut(nil) }; overlays.removeAll(); return }
        guard overlays.isEmpty else { updateOverlayTime(); return }
        popover.performClose(nil)
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.isOpaque = false; w.backgroundColor = .clear
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: breakView())
            w.setFrame(screen.frame, display: true)
            w.alphaValue = 0
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.6; w.animator().alphaValue = 1 }
            overlays.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: toast

    private func showToast(_ msg: String) {
        let panel: NSPanel
        if let p = toastPanel { panel = p } else {
            panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .statusBar; panel.isOpaque = false; panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.ignoresMouseEvents = true
            toastPanel = panel
        }
        let host = NSHostingView(rootView: ToastView(message: msg))
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        if let s = NSScreen.main {
            let f = s.visibleFrame
            panel.setFrame(NSRect(x: f.midX - size.width / 2, y: f.maxY - size.height - 14, width: size.width, height: size.height), display: true)
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; panel.animator().alphaValue = 1 }
        toastHide?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            MainActor.assumeIsolated {
                NSAnimationContext.runAnimationGroup { $0.duration = 0.4; panel?.animator().alphaValue = 0 }
            }
        }
        toastHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
