import Foundation

/// How apps are treated during a focus block.
enum AppRule: String, Codable, CaseIterable, Identifiable {
    case blocklist   // listed apps are blocked, everything else allowed
    case allowlist   // ONLY listed apps allowed (plus Finder / system UI)
    var id: String { rawValue }
    var label: String { self == .blocklist ? "Block these apps" : "Allow ONLY these apps" }
}

/// A mode = a reusable focus setup ("Deep Work", "Outreach", "Study"...).
struct FocusMode: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5
    var longBreakMinutes: Int = 15
    var sessionsBeforeLongBreak: Int = 4

    var appRule: AppRule = .blocklist
    /// Bundle IDs. Blocked (blocklist) or the only allowed ones (allowlist) during focus.
    var focusApps: [String] = []
    /// Bundle IDs blocked during breaks (so you actually rest: IDE, Slack...).
    var breakBlockedApps: [String] = []
    /// Domains blocked during focus, e.g. "youtube.com".
    var blockedSites: [String] = []

    var quitInsteadOfHide = false
    /// Strict: stopping / quitting / editing during focus requires typing a phrase.
    var strict = false
    /// Full-screen break overlay.
    var breakScreen = true
    var autoStartNext = true
    /// Visual identity.
    var colorIndex: Int = 0
    var icon: String = "timer"

    init(name: String) { self.name = name }

    // Tolerant decoding: missing keys fall back to defaults so old configs survive upgrades.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FocusMode(name: "")
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Mode"
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? d.focusMinutes
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? d.shortBreakMinutes
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? d.longBreakMinutes
        sessionsBeforeLongBreak = try c.decodeIfPresent(Int.self, forKey: .sessionsBeforeLongBreak) ?? d.sessionsBeforeLongBreak
        appRule = try c.decodeIfPresent(AppRule.self, forKey: .appRule) ?? d.appRule
        focusApps = try c.decodeIfPresent([String].self, forKey: .focusApps) ?? []
        breakBlockedApps = try c.decodeIfPresent([String].self, forKey: .breakBlockedApps) ?? []
        blockedSites = try c.decodeIfPresent([String].self, forKey: .blockedSites) ?? []
        quitInsteadOfHide = try c.decodeIfPresent(Bool.self, forKey: .quitInsteadOfHide) ?? false
        strict = try c.decodeIfPresent(Bool.self, forKey: .strict) ?? false
        breakScreen = try c.decodeIfPresent(Bool.self, forKey: .breakScreen) ?? true
        autoStartNext = try c.decodeIfPresent(Bool.self, forKey: .autoStartNext) ?? true
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        let legacy = ["brain.head.profile": "brain", "paperplane.fill": "send", "book.fill": "book-open",
                      "chart.bar.xaxis": "chart-column", "pencil.and.outline": "pen-line",
                      "chevron.left.forwardslash.chevron.right": "code-xml", "phone.fill": "phone",
                      "graduationcap.fill": "graduation-cap", "figure.run": "dumbbell", "leaf.fill": "leaf", "bolt.fill": "zap"]
        let raw = try c.decodeIfPresent(String.self, forKey: .icon) ?? "timer"
        icon = legacy[raw] ?? raw
    }
}

struct SessionRecord: Codable {
    var start: Date
    var end: Date
    var minutes: Double
    var task: String
    var mode: String
    var completed: Bool
}

enum Phase: String {
    case idle, focus, shortBreak, longBreak
    var isBreak: Bool { self == .shortBreak || self == .longBreak }
    var label: String {
        switch self {
        case .idle: return "Idle"
        case .focus: return "Focus"
        case .shortBreak: return "Short break"
        case .longBreak: return "Long break"
        }
    }
}

let strictPhrase = "I choose to break my focus"

enum Paths {
    static var support: URL {
        // FOCUSFORGE_HOME overrides the data folder (used for screenshots/tests).
        let u = ProcessInfo.processInfo.environment["FOCUSFORGE_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("FocusForge", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var sessions: URL { support.appendingPathComponent("sessions.jsonl") }
    static var config: URL { support.appendingPathComponent("config.json") }
    static var blockPage: URL { support.appendingPathComponent("blocked.html") }
}

/// Persisted settings. Lives on the main actor; SwiftUI observes it.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var modes: [FocusMode] { didSet { save() } }
    @Published var selectedModeID: UUID { didSet { save() } }
    @Published var task: String { didSet { save() } }

    var mode: FocusMode {
        modes.first { $0.id == selectedModeID } ?? modes[0]
    }

    private struct Config: Codable {
        var modes: [FocusMode]
        var selectedModeID: UUID
        var task: String
    }

    private init() {
        if let data = try? Data(contentsOf: Paths.config),
           let cfg = try? JSONDecoder().decode(Config.self, from: data), !cfg.modes.isEmpty {
            modes = cfg.modes
            selectedModeID = cfg.modes.contains { $0.id == cfg.selectedModeID } ? cfg.selectedModeID : cfg.modes[0].id
            task = cfg.task
        } else {
            let defaults = Store.defaultModes()
            modes = defaults
            selectedModeID = defaults[0].id
            task = ""
        }
    }

    func save() {
        let cfg = Config(modes: modes, selectedModeID: selectedModeID, task: task)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(cfg) { try? data.write(to: Paths.config, options: .atomic) }
    }

    static func defaultModes() -> [FocusMode] {
        let distractingSites = ["youtube.com", "instagram.com", "x.com", "twitter.com", "facebook.com",
                                "reddit.com", "tiktok.com", "news.ycombinator.com"]
        let chats = ["ru.keepcoder.Telegram", "net.whatsapp.WhatsApp", "com.spotify.client"]

        var deep = FocusMode(name: "Deep Work")
        deep.focusMinutes = 50; deep.shortBreakMinutes = 10; deep.longBreakMinutes = 25; deep.sessionsBeforeLongBreak = 3
        deep.appRule = .blocklist
        deep.focusApps = chats + ["com.tinyspeck.slackmacgap", "com.microsoft.teams2"]
        deep.breakBlockedApps = ["com.microsoft.VSCode", "com.jetbrains.datagrip"]
        deep.blockedSites = distractingSites
        deep.strict = true
        deep.colorIndex = 0; deep.icon = "brain"

        var outreach = FocusMode(name: "Outreach")
        outreach.focusMinutes = 25; outreach.shortBreakMinutes = 5
        outreach.appRule = .allowlist
        outreach.focusApps = ["com.google.Chrome", "notion.id", "com.anthropic.claudefordesktop"]
        outreach.blockedSites = distractingSites
        outreach.colorIndex = 1; outreach.icon = "send"

        var classic = FocusMode(name: "Classic 25/5")
        classic.focusApps = chats
        classic.blockedSites = distractingSites
        classic.breakScreen = false
        classic.colorIndex = 2; classic.icon = "timer"

        return [deep, outreach, classic]
    }
}

enum SessionLog {
    static func append(_ r: SessionRecord) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        guard var line = try? enc.encode(r) else { return }
        line.append(0x0A)
        if let h = try? FileHandle(forWritingTo: Paths.sessions) {
            h.seekToEndOfFile(); h.write(line); try? h.close()
        } else {
            try? line.write(to: Paths.sessions)
        }
    }

    static func load() -> [SessionRecord] {
        guard let text = try? String(contentsOf: Paths.sessions, encoding: .utf8) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return text.split(separator: "\n").compactMap { try? dec.decode(SessionRecord.self, from: Data($0.utf8)) }
    }

    static func today() -> (count: Int, minutes: Double) {
        let cal = Calendar.current
        let recs = load().filter { cal.isDateInToday($0.start) }
        return (recs.filter(\.completed).count, recs.reduce(0) { $0 + $1.minutes })
    }
}

func fmt(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return String(format: "%02d:%02d", s / 60, s % 60)
}

func fmtMinutes(_ m: Double) -> String {
    let total = Int(m.rounded())
    return total >= 60 ? "\(total / 60)h \(total % 60)m" : "\(total)m"
}
