import SwiftUI

// Renders the README screenshots. Run via Tools/snapshots/render.sh
@MainActor func renderAll() {
    Store.shared.task = "Write the README"
    snap(PopoverView(), CGSize(width: 320, height: 440), "popover")
    snap(ModeEditorPreview(), CGSize(width: 640, height: 900), "mode-editor")
    snap(StatsView(), CGSize(width: 680, height: 700), "stats")
    snap(BreakScreen(phase: .shortBreak, remaining: 283, total: 600, strict: false, onSkip: {}), CGSize(width: 1000, height: 620), "break")  // saved as png, converted to docs/break.jpg by render.sh
    snap(ToastView(message: "YouTube is blocked during focus").padding(20), CGSize(width: 380, height: 80), "toast")
}

struct ModeEditorPreview: View {
    @ObservedObject var store = Store.shared
    var body: some View { ModeEditor(mode: $store.modes[0], onDelete: {}) }
}
