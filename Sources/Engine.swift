import AppKit

/// The pomodoro state machine. Wall-clock based (endDate), so sleep/lag never drifts the timer.
@MainActor
final class Engine: ObservableObject {
    static let shared = Engine()

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var isPaused = false
    /// Phase that "Start" will begin when idle.
    @Published private(set) var nextPhase: Phase = .focus
    /// Focus blocks finished in the current cycle (resets after a long break).
    @Published private(set) var cycleCount = 0

    /// Called whenever phase changes (blocker + UI hook in here).
    var onPhaseChange: ((Phase) -> Void)?
    var onTick: (() -> Void)?

    private var endDate: Date?
    private var phaseStart: Date?
    private var timer: Timer?
    private var store: Store { Store.shared }

    var isFocusLocked: Bool { phase == .focus && store.mode.strict }

    func duration(of p: Phase) -> TimeInterval {
        let m = store.mode
        switch p {
        case .focus: return TimeInterval(m.focusMinutes * 60)
        case .shortBreak: return TimeInterval(m.shortBreakMinutes * 60)
        case .longBreak: return TimeInterval(m.longBreakMinutes * 60)
        case .idle: return 0
        }
    }

    func start() { begin(nextPhase) }

    func startFocus() { begin(.focus) }

    func pause() {
        guard phase != .idle, !isPaused, let end = endDate else { return }
        remaining = end.timeIntervalSinceNow
        isPaused = true
        timer?.invalidate()
        onTick?()
    }

    func resume() {
        guard isPaused else { return }
        endDate = Date().addingTimeInterval(remaining)
        isPaused = false
        startTimer()
    }

    /// Skip the current phase straight to the next one (counts focus as NOT completed).
    func skip() { finish(completed: false, advance: true) }

    /// Stop everything and return to idle.
    func stop() {
        if phase == .focus { log(completed: false) }
        timer?.invalidate()
        phase = .idle; isPaused = false; remaining = 0; endDate = nil
        nextPhase = .focus
        onPhaseChange?(.idle)
    }

    private func begin(_ p: Phase) {
        phase = p
        isPaused = false
        phaseStart = Date()
        remaining = duration(of: p)
        endDate = Date().addingTimeInterval(remaining)
        startTimer()
        onPhaseChange?(p)
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { Engine.shared.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick() {
        guard let end = endDate, !isPaused else { return }
        remaining = end.timeIntervalSinceNow
        if remaining <= 0 { finish(completed: true, advance: true) }
        onTick?()
    }

    private func finish(completed: Bool, advance: Bool) {
        guard phase != .idle else { return }
        timer?.invalidate()
        let ended = phase
        if ended == .focus {
            log(completed: completed)
            if completed { cycleCount += 1 }
        }
        if completed { NSSound(named: ended == .focus ? "Glass" : "Hero")?.play() }

        let following: Phase
        switch ended {
        case .focus:
            following = cycleCount >= store.mode.sessionsBeforeLongBreak && cycleCount > 0 ? .longBreak : .shortBreak
        case .longBreak:
            cycleCount = 0; following = .focus
        default:
            following = .focus
        }
        nextPhase = following

        if advance && store.mode.autoStartNext {
            begin(following)
        } else {
            phase = .idle; isPaused = false; remaining = duration(of: following); endDate = nil
            onPhaseChange?(.idle)
        }
    }

    private func log(completed: Bool) {
        guard let s = phaseStart else { return }
        let minutes = Date().timeIntervalSince(s) / 60
        guard minutes >= 1 else { return }
        SessionLog.append(SessionRecord(start: s, end: Date(), minutes: minutes,
                                        task: store.task.isEmpty ? "(no task)" : store.task,
                                        mode: store.mode.name, completed: completed))
    }
}
