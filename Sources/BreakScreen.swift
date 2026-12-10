import SwiftUI

struct BreakScreen: View {
    var phase: Phase
    var remaining: TimeInterval
    var total: TimeInterval
    var strict: Bool
    var onSkip: () -> Void

    private var tips: [String] {
        phase == .longBreak
            ? ["Walk, drink water, stretch.", "Away from every screen."]
            : ["Stand up and roll your shoulders.", "Look at something 6 metres away."]
    }

    var body: some View {
        ZStack {
            VisualEffect(material: .fullScreenUI, blending: .behindWindow).ignoresSafeArea()
            Color.black.opacity(0.45).ignoresSafeArea()
            RadialGradient(colors: [Theme.breakColor.opacity(0.22), .clear], center: .center, startRadius: 40, endRadius: 520)
                .ignoresSafeArea()

            VStack(spacing: 34) {
                ZStack {
                    ProgressRing(progress: 1 - remaining / max(1, total), color: Theme.breakColor, lineWidth: 12)
                    VStack(spacing: 6) {
                        Image(systemName: phase == .longBreak ? "figure.walk" : "cup.and.saucer.fill")
                            .font(.system(size: 26, weight: .medium)).foregroundColor(Theme.breakColor)
                        Text(fmt(remaining))
                            .font(.system(size: 76, weight: .light, design: .rounded).monospacedDigit())
                            .foregroundColor(.white)
                        Text(phase.label.uppercased())
                            .font(.system(size: 13, weight: .bold)).tracking(3)
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
                .frame(width: 320, height: 320)

                VStack(spacing: 6) {
                    ForEach(tips, id: \.self) { Text($0) }
                }
                .font(.system(size: 18, weight: .regular))
                .foregroundColor(.white.opacity(0.8))

                if strict {
                    Label("Strict mode: the break ends on its own", systemImage: "lock.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                } else {
                    Button(action: onSkip) {
                        Text("Skip break")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 20).padding(.vertical, 9)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.18)))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct ToastView: View {
    var message: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.orange))
            Text(message).font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
        .padding(.leading, 8).padding(.trailing, 16).padding(.vertical, 8)
        .background(VisualEffect(material: .hudWindow, blending: .behindWindow).clipShape(Capsule()))
        .overlay(Capsule().stroke(Color.primary.opacity(0.1)))
        .fixedSize()
    }
}
