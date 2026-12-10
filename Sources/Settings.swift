import SwiftUI
import AppKit
import Charts

enum SidebarItem: Hashable {
    case mode(UUID)
    case stats
}

struct SettingsView: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var engine = Engine.shared
    @State private var selection: SidebarItem?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Modes") {
                    ForEach(store.modes) { m in
                        HStack(spacing: 10) {
                            ModeBadge(icon: m.icon, color: Theme.accent(m.colorIndex), size: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Text("\(m.focusMinutes) / \(m.shortBreakMinutes) min").font(.system(size: 11)).foregroundColor(.secondary)
                            }
                            Spacer(minLength: 4)
                            if m.id == store.selectedModeID {
                                Circle().fill(Theme.accent(m.colorIndex)).frame(width: 7, height: 7).help("Active mode")
                            }
                        }
                        .padding(.vertical, 3)
                        .tag(SidebarItem.mode(m.id))
                    }
                }
                Section("Insights") {
                    Label("Stats", systemImage: "chart.bar.fill").tag(SidebarItem.stats)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 210, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button { addMode() } label: { Label("New mode", systemImage: "plus") }
                        .buttonStyle(.plain).foregroundColor(.secondary)
                        .disabled(engine.isFocusLocked)
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
            }
        } detail: {
            switch selection {
            case .mode(let id):
                if let idx = store.modes.firstIndex(where: { $0.id == id }) {
                    ModeEditor(mode: $store.modes[idx], onDelete: { delete(id) })
                        .id(id)
                } else { placeholder }
            case .stats:
                StatsView()
            case nil:
                placeholder
            }
        }
        .frame(minWidth: 820, minHeight: 600)
        .onAppear { if selection == nil { selection = .mode(store.selectedModeID) } }
    }

    private var placeholder: some View {
        Text("Select a mode").foregroundColor(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func addMode() {
        var m = FocusMode(name: "New mode")
        m.colorIndex = store.modes.count % Theme.palette.count
        m.icon = Theme.icons[store.modes.count % Theme.icons.count]
        store.modes.append(m)
        selection = .mode(m.id)
    }

    private func delete(_ id: UUID) {
        guard store.modes.count > 1 else { return }
        store.modes.removeAll { $0.id == id }
        if store.selectedModeID == id { store.selectedModeID = store.modes[0].id }
        selection = .mode(store.modes[0].id)
    }
}

// MARK: - Mode editor

struct ModeEditor: View {
    @Binding var mode: FocusMode
    var onDelete: () -> Void
    @ObservedObject var store = Store.shared
    @ObservedObject var engine = Engine.shared
    @State private var newSite = ""
    @State private var pickerTarget: PickerTarget?
    @State private var confirmDelete = false
    @State private var showIcons = false
    @State private var editingName = false
    @FocusState private var nameFocused: Bool

    enum PickerTarget: String, Identifiable { case focus, breaks; var id: String { rawValue } }

    private var locked: Bool { engine.isFocusLocked }
    private var accent: Color { Theme.accent(mode.colorIndex) }
    private var isActive: Bool { store.selectedModeID == mode.id }

    var body: some View {
        Form {
            Section { hero }

            if locked {
                Section {
                    Label("Strict focus is running. Modes unlock when the block ends.", systemImage: "lock.fill")
                        .foregroundColor(.orange)
                }
            }

            Section("Timing") {
                LabeledContent("Focus") { DurationControl(value: $mode.focusMinutes, range: 1...180) }
                LabeledContent("Short break") { DurationControl(value: $mode.shortBreakMinutes, range: 1...60) }
                LabeledContent("Long break") { DurationControl(value: $mode.longBreakMinutes, range: 1...90) }
                LabeledContent("Long break after") {
                    DurationControl(value: $mode.sessionsBeforeLongBreak, range: 1...12, step: 1, unit: "blocks")
                }
                ToggleRow(title: "Auto-start next phase",
                          detail: "Breaks and focus blocks follow each other without a click.",
                          isOn: $mode.autoStartNext)
            }

            Section {
                Picker("Rule", selection: $mode.appRule) {
                    Text("Block selected").tag(AppRule.blocklist)
                    Text("Allow only selected").tag(AppRule.allowlist)
                }
                .pickerStyle(.segmented)
                appChips(mode.focusApps, target: .focus,
                         empty: mode.appRule == .allowlist ? "Only Finder and System Settings will be usable." : "No apps blocked yet.")
            } header: {
                Text("Apps during focus")
            } footer: {
                Text(mode.appRule == .allowlist
                     ? "Everything except these apps gets hidden. Finder, System Settings and Activity Monitor always work."
                     : "These apps get hidden the moment you open them.")
                    .font(.caption).foregroundColor(.secondary)
            }

            Section {
                appChips(mode.breakBlockedApps, target: .breaks, empty: "Nothing blocked on breaks.")
            } header: {
                Text("Apps blocked during breaks")
            } footer: {
                Text("Block your IDE or Slack so a break is actually a break.").font(.caption).foregroundColor(.secondary)
            }

            Section {
                if !mode.blockedSites.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(mode.blockedSites, id: \.self) { d in
                            Chip(title: d, systemImage: "globe") { mode.blockedSites.removeAll { $0 == d } }
                        }
                    }
                    .padding(.vertical, 2)
                }
                HStack(spacing: 8) {
                    TextField("", text: $newSite, prompt: Text("Add a domain, e.g. youtube.com"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addSite)
                    Button("Add", action: addSite).disabled(Blocker.normalize(newSite).isEmpty)
                }
            } header: {
                Text("Websites blocked during focus")
            } footer: {
                Text("Subdomains included. Works in Chrome, Safari, Brave, Edge and Arc.").font(.caption).foregroundColor(.secondary)
            }

            Section("Enforcement") {
                ToggleRow(title: "Strict mode",
                          detail: "Stopping, skipping, quitting or editing during focus requires typing a phrase. Breaks can't be skipped.",
                          isOn: $mode.strict)
                ToggleRow(title: "Full-screen break",
                          detail: "Covers every display during breaks so you step away.",
                          isOn: $mode.breakScreen)
                ToggleRow(title: "Quit blocked apps",
                          detail: "Quit instead of hide. Apps may ask to save first.",
                          isOn: $mode.quitInsteadOfHide)
            }

            Section {
                HStack {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete mode", systemImage: "trash").foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.modes.count <= 1)
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
        .tint(accent)
        .disabled(locked)
        .sheet(item: $pickerTarget) { target in
            AppPicker(selection: target == .focus ? $mode.focusApps : $mode.breakBlockedApps, accent: accent)
        }
        .confirmationDialog("Delete “\(mode.name)”?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive, action: onDelete)
        }
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 14) {
            Button { showIcons.toggle() } label: { ModeBadge(icon: mode.icon, color: accent, size: 52) }
                .buttonStyle(.plain)
                .help("Change icon")
                .popover(isPresented: $showIcons, arrowEdge: .bottom) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 6), count: 6), spacing: 6) {
                        ForEach(Theme.icons, id: \.self) { ic in
                            Button { mode.icon = ic; showIcons = false } label: {
                                Glyph(name: ic, size: 18)
                                    .frame(width: 36, height: 36)
                                    .background(RoundedRectangle(cornerRadius: 8)
                                        .fill(ic == mode.icon ? accent.opacity(0.25) : Color.primary.opacity(0.06)))
                            }.buttonStyle(.plain)
                        }
                    }.padding(12)
                }

            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if editingName {
                        TextField("", text: $mode.name, prompt: Text("Mode name"))
                            .labelsHidden()
                            .textFieldStyle(.plain)
                            .focused($nameFocused)
                            .onSubmit { editingName = false }
                            .onChange(of: nameFocused) { f in if !f { editingName = false } }
                    } else {
                        HStack(spacing: 8) {
                            Text(mode.name.isEmpty ? "Untitled mode" : mode.name)
                            Image(systemName: "pencil").font(.system(size: 13)).foregroundColor(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editingName = true; DispatchQueue.main.async { nameFocused = true } }
                        .help("Rename")
                    }
                }
                .font(.system(size: 22, weight: .semibold))
                HStack(spacing: 7) {
                    ForEach(Theme.palette.indices, id: \.self) { i in
                        Circle().fill(Theme.palette[i]).frame(width: 16, height: 16)
                            .overlay(Circle().stroke(Color.primary.opacity(mode.colorIndex == i ? 0.9 : 0), lineWidth: 2).padding(-3))
                            .onTapGesture { mode.colorIndex = i }
                    }
                }
            }
            Spacer()
            if isActive {
                Label("Active", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundColor(accent)
            } else {
                Button("Use this mode") { store.selectedModeID = mode.id }
                    .disabled(engine.phase != .idle)
                    .help(engine.phase != .idle ? "Stop the timer to switch modes" : "")
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func appChips(_ ids: [String], target: PickerTarget, empty: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if ids.isEmpty {
                Text(empty).foregroundColor(.secondary)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(ids, id: \.self) { id in
                        let app = AppCatalog.all().first { $0.bundleID == id }
                        Chip(title: app?.name ?? id, appPath: app?.path) {
                            if target == .focus { mode.focusApps.removeAll { $0 == id } }
                            else { mode.breakBlockedApps.removeAll { $0 == id } }
                        }
                    }
                }
            }
            Button { pickerTarget = target } label: { Label("Choose apps…", systemImage: "plus.circle") }
        }
        .padding(.vertical, 2)
    }

    private func addSite() {
        let d = Blocker.normalize(newSite)
        guard !d.isEmpty else { return }
        if !mode.blockedSites.contains(d) { mode.blockedSites.append(d) }
        newSite = ""
    }
}

struct AppPicker: View {
    @Binding var selection: [String]
    var accent: Color
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private let apps = AppCatalog.all()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search apps", text: $query).textFieldStyle(.plain).font(.system(size: 14))
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.06)))
            .padding(14)

            Divider()
            List {
                ForEach(apps.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { app in
                    let on = selection.contains(app.bundleID)
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 22, height: 22)
                        Text(app.name)
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 16))
                            .foregroundColor(on ? accent : Color.secondary.opacity(0.5))
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if on { selection.removeAll { $0 == app.bundleID } } else { selection.append(app.bundleID) }
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)
            Divider()
            HStack {
                Text("\(selection.count) selected").foregroundColor(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 440, height: 540)
    }
}

// MARK: - Stats

struct DayStat: Identifiable { let id = UUID(); let day: Date; let minutes: Double }
struct TaskStat: Identifiable { var id: String { task }; let task: String; let minutes: Double; let blocks: Int }

struct StatsView: View {
    @State private var days: [DayStat] = []
    @State private var tasks: [TaskStat] = []
    @State private var todayMin: Double = 0
    @State private var weekMin: Double = 0
    @State private var weekBlocks = 0
    @State private var streak = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Stats").font(.system(size: 22, weight: .semibold))
                    Spacer()
                    Button { NSWorkspace.shared.activateFileViewerSelecting([Paths.sessions]) } label: {
                        Label("Log file", systemImage: "doc.text")
                    }
                    Button(action: load) { Image(systemName: "arrow.clockwise") }.help("Refresh")
                }

                HStack(spacing: 12) {
                    tile("Today", fmtMinutes(todayMin), "sun.max.fill", .orange)
                    tile("Last 7 days", fmtMinutes(weekMin), "calendar", Theme.accent(0))
                    tile("Blocks done", "\(weekBlocks)", "checkmark.seal.fill", Theme.breakColor)
                    tile("Streak", "\(streak) day\(streak == 1 ? "" : "s")", "flame.fill", .pink)
                }

                card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Focus per day").font(.headline)
                        Chart(days) { d in
                            BarMark(x: .value("Day", d.day, unit: .day), y: .value("Minutes", d.minutes))
                                .foregroundStyle(LinearGradient(colors: [Theme.accent(0), Theme.accent(0).opacity(0.6)],
                                                                startPoint: .top, endPoint: .bottom))
                                .cornerRadius(5)
                        }
                        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated)) } }
                        .chartYAxis { AxisMarks(position: .leading) { v in
                            AxisGridLine(); AxisValueLabel { if let m = v.as(Double.self) { Text(fmtMinutes(m)) } }
                        } }
                        .frame(height: 180)
                        .overlay {
                            if weekMin == 0 {
                                Text("Your focus time will show up here.").foregroundColor(.secondary)
                            }
                        }
                    }
                }

                card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("By task").font(.headline)
                        if tasks.isEmpty {
                            Text("No sessions yet. Finish a focus block and it shows up here.").foregroundColor(.secondary)
                        }
                        let maxM = max(tasks.map(\.minutes).max() ?? 1, 1)
                        ForEach(tasks) { t in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(t.task).lineLimit(1)
                                    Spacer()
                                    Text("\(t.blocks) blocks · \(fmtMinutes(t.minutes))")
                                        .font(.system(size: 12).monospacedDigit()).foregroundColor(.secondary)
                                }
                                GeometryReader { g in
                                    Capsule().fill(Color.primary.opacity(0.07))
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(Theme.accent(0)).frame(width: max(6, g.size.width * t.minutes / maxM))
                                        }
                                }.frame(height: 6)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .onAppear(perform: load)
    }

    private func tile(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundColor(color).font(.system(size: 14, weight: .semibold))
                .frame(width: 18, height: 18, alignment: .leading)
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded))
            Text(title).font(.system(size: 12)).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func load() {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let since = cal.date(byAdding: .day, value: -6, to: start)!
        let all = SessionLog.load()
        let recs = all.filter { $0.start >= since }
        weekMin = recs.reduce(0) { $0 + $1.minutes }
        weekBlocks = recs.filter(\.completed).count
        todayMin = recs.filter { cal.isDateInToday($0.start) }.reduce(0) { $0 + $1.minutes }
        days = (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: i, to: since)!
            return DayStat(day: d, minutes: recs.filter { cal.isDate($0.start, inSameDayAs: d) }.reduce(0) { $0 + $1.minutes })
        }
        var byTask: [String: (Double, Int)] = [:]
        for r in recs { let c = byTask[r.task] ?? (0, 0); byTask[r.task] = (c.0 + r.minutes, c.1 + (r.completed ? 1 : 0)) }
        tasks = byTask.map { TaskStat(task: $0.key, minutes: $0.value.0, blocks: $0.value.1) }.sorted { $0.minutes > $1.minutes }
        // streak: consecutive days (ending today or yesterday) with a completed block
        let doneDays = Set(all.filter(\.completed).map { cal.startOfDay(for: $0.start) })
        var s = 0
        var d = doneDays.contains(start) ? start : cal.date(byAdding: .day, value: -1, to: start)!
        while doneDays.contains(d) { s += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        streak = s
    }
}
