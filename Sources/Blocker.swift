import AppKit

/// Enforces app + website rules for the current phase. No root needed:
///  - apps: watches app activation/launch and hides (or quits) offenders
///  - sites: polls the frontmost browser tab via AppleScript and redirects blocked domains
@MainActor
final class Blocker {
    static let shared = Blocker()

    /// Never touched, even in allowlist mode — so you can't lock yourself out of the Mac.
    private let alwaysAllowed: Set<String> = [
        "com.apple.finder", "com.apple.systempreferences", "com.apple.ActivityMonitor",
        "com.apple.loginwindow", "com.apple.dock", "com.apple.SecurityAgent",
    ]

    /// Browsers whose active tab URL we can read & set via AppleScript.
    private let chromium: Set<String> = [
        "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
    ]
    private let safari = "com.apple.Safari"

    private var webTimer: Timer?
    private var sweepTimer: Timer?
    private var lastToast = Date.distantPast
    var onBlocked: ((String) -> Void)?

    private var store: Store { Store.shared }
    private var engine: Engine { Engine.shared }

    func install() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated { if let app { Blocker.shared.enforce(app) } }
            }
        }
        writeBlockPage()
    }

    /// Re-evaluate everything (called on every phase change).
    func phaseChanged(_ p: Phase) {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            enforce(app, silent: true)
        }
        sweepTimer?.invalidate(); sweepTimer = nil
        if p != .idle {
            // Backstop for races (app re-activated mid-hide, windows shown without activation).
            let t = Timer(timeInterval: 1.0, repeats: true) { _ in
                MainActor.assumeIsolated { Blocker.shared.sweep() }
            }
            RunLoop.main.add(t, forMode: .common)
            sweepTimer = t
        }
        webTimer?.invalidate(); webTimer = nil
        if p == .focus && !store.mode.blockedSites.isEmpty {
            let t = Timer(timeInterval: 1.5, repeats: true) { _ in
                MainActor.assumeIsolated { Blocker.shared.checkBrowser() }
            }
            RunLoop.main.add(t, forMode: .common)
            webTimer = t
            checkBrowser()
        }
    }

    // MARK: apps

    private func sweep() {
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isHidden && !app.isTerminated {
            enforce(app, silent: !app.isActive)
        }
    }

    func isBlocked(_ bundleID: String) -> Bool {
        if bundleID == Bundle.main.bundleIdentifier || alwaysAllowed.contains(bundleID) { return false }
        let m = store.mode
        switch engine.phase {
        case .focus:
            switch m.appRule {
            case .blocklist: return m.focusApps.contains(bundleID)
            case .allowlist: return !m.focusApps.contains(bundleID)
            }
        case .shortBreak, .longBreak:
            return m.breakBlockedApps.contains(bundleID)
        case .idle:
            return false
        }
    }

    private func enforce(_ app: NSRunningApplication, silent: Bool = false) {
        guard engine.phase != .idle, !engine.isPaused,
              app.activationPolicy == .regular,
              let id = app.bundleIdentifier, isBlocked(id) else { return }
        if store.mode.quitInsteadOfHide { app.terminate() } else { app.hide() }
        if !silent { toast("\(app.localizedName ?? id) is blocked during \(engine.phase.label.lowercased())") }
    }

    // MARK: websites

    private func checkBrowser() {
        guard engine.phase == .focus, !engine.isPaused,
              let front = NSWorkspace.shared.frontmostApplication,
              let id = front.bundleIdentifier,
              chromium.contains(id) || id == safari else { return }

        let tabRef = id == safari ? "current tab of front window" : "active tab of front window"
        let get = "tell application id \"\(id)\" to if (count of windows) > 0 then get URL of \(tabRef)"
        guard let url = runScript(get), let host = URL(string: url)?.host?.lowercased() else { return }
        guard let domain = matchedDomain(host) else { return }

        let page = Paths.blockPage.absoluteString + "?site=" + (domain.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        _ = runScript("tell application id \"\(id)\" to set URL of \(tabRef) to \"\(page)\"")
        toast("\(domain) is blocked during focus")
    }

    func matchedDomain(_ host: String) -> String? {
        for raw in store.mode.blockedSites {
            let d = Blocker.normalize(raw)
            guard !d.isEmpty else { continue }
            if host == d || host.hasSuffix("." + d) { return d }
        }
        return nil
    }

    static func normalize(_ s: String) -> String {
        var d = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = d.range(of: "://") { d = String(d[r.upperBound...]) }
        if let slash = d.firstIndex(of: "/") { d = String(d[..<slash]) }
        if d.hasPrefix("www.") { d = String(d.dropFirst(4)) }
        return d
    }

    private func runScript(_ source: String) -> String? {
        var err: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
        if err != nil { return nil }
        return result?.stringValue
    }

    private func toast(_ msg: String) {
        guard Date().timeIntervalSince(lastToast) > 1.0 else { return }
        lastToast = Date()
        onBlocked?(msg)
    }

    private func writeBlockPage() {
        let html = """
        <!DOCTYPE html><html><head><meta charset="utf-8"><title>Blocked — FocusForge</title>
        <style>body{margin:0;height:100vh;display:grid;place-items:center;background:#111;color:#eee;
        font:16px -apple-system,system-ui,sans-serif}.b{text-align:center;max-width:32rem}
        h1{font-size:2.2rem;margin:0 0 .5rem}p{color:#aaa;line-height:1.5}code{color:#f87171}</style></head>
        <body><div class="b"><h1>Not now.</h1><p><code id="s"></code> is blocked while you focus.<br>
        Go back to the one thing you said you'd do.</p></div>
        <script>document.getElementById('s').textContent=new URLSearchParams(location.search).get('site')||'This site'</script>
        </body></html>
        """
        try? html.write(to: Paths.blockPage, atomically: true, encoding: .utf8)
    }
}

/// Installed apps for the pickers.
struct InstalledApp: Identifiable, Hashable {
    var id: String { bundleID }
    let bundleID: String
    let name: String
    let path: String
}

enum AppCatalog {
    @MainActor static var cached: [InstalledApp]?

    @MainActor static func all() -> [InstalledApp] {
        if let c = cached { return c }
        let fm = FileManager.default
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications",
                    "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        var seen = Set<String>(); var out: [InstalledApp] = []
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let path = dir + "/" + item
                guard let b = Bundle(path: path), let id = b.bundleIdentifier, !seen.contains(id) else { continue }
                seen.insert(id)
                let name = (b.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (b.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? String(item.dropLast(4))
                out.append(InstalledApp(bundleID: id, name: name, path: path))
            }
        }
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        cached = out
        return out
    }

    @MainActor static func name(for id: String) -> String {
        all().first { $0.bundleID == id }?.name ?? id
    }
}
