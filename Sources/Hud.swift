import SwiftUI

/// The small pill at the bottom of the screen while you speak.
@MainActor final class Hud: ObservableObject {
    enum Phase: Equatable { case hidden, ready, listening, writing, note(String) }
    @Published var phase = Phase.hidden
    @Published var level: Float = 0
    private var shown = 0

    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: HudView(hud: self))
        return panel
    }()

    func show(_ phase: Phase) {
        self.phase = phase
        shown += 1
        guard let screen = NSScreen.main else { return }
        let size = NSSize(width: 560, height: 72)
        panel.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 24, width: size.width, height: size.height), display: true)
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        fade(to: 1)
        switch phase {
        case .note, .ready:
            let this = shown
            after(2.5) { if self.shown == this { self.hide() } }
        default: break
        }
    }

    func hide() {
        shown += 1
        let this = shown
        fade(to: 0)
        after(0.35) {
            guard self.shown == this else { return }
            self.phase = .hidden   // the dots stop, so an unseen pill costs nothing
            self.panel.orderOut(nil)
        }
    }

    private func fade(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { $0.duration = 0.3; panel.animator().alphaValue = alpha }
    }
}

private struct HudView: View {
    @ObservedObject var hud: Hud

    var body: some View {
        HStack(spacing: 10) {
            switch hud.phase {
            case .hidden: EmptyView()
            case .ready: Dots(level: 0); Shimmer(text: "\(appName) is ready. Press \(Settings.shared.shortcut.label) and speak")
            case .listening: Dots(level: hud.level); Shimmer(text: Settings.shared.isNew ? "Listening. Press \(Settings.shared.shortcut.label) to finish, Esc to cancel" : "Listening")
            case .writing: Dots(level: 0); Shimmer(text: "Writing")
            case .note(let text):
                Text(text)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(height: 40)
        .background(Capsule().fill(Color(red: 0.07, green: 0.09, blue: 0.13).opacity(0.94)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Three dots that drift slowly and swell a little while a voice is heard, and come to rest when it stops.
private struct Dots: View {
    let level: Float
    @State private var drift = Drift()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { time in
            let turn = still ? 0 : drift.turn(at: time.date, talking: level > 0.35)   // -41 dB: above a room with a fan
            let size = 6 + 2 * CGFloat(level)
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Brand.voice).frame(width: size, height: size)
                        .offset(x: CGFloat(i - 1) * 10 + CGFloat(3 * sin(turn - Double(i) * 0.8)))
                        .animation(.easeInOut(duration: 0.5), value: level)
                }
            }
        }
        .frame(width: 38, height: 22)
        .accessibilityHidden(true)
    }
}

/// How far the dots have turned. Speeds up and slows down softly.
private final class Drift {
    private var turn = 0.0, speed = 0.0, last: Date?

    func turn(at now: Date, talking: Bool) -> Double {
        let step = min(0.1, max(0, now.timeIntervalSince(last ?? now)))
        last = now
        speed += ((talking ? 1 : 0) - speed) * min(1, step / 0.4)
        turn += speed * step * 2 * .pi / 4   // one turn in 4 seconds of talking
        return turn
    }
}

/// Words with a light that passes over them.
private struct Shimmer: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { time in
            Text(text).foregroundStyle(light(at: time.date))
        }
    }

    private func light(at date: Date) -> LinearGradient {
        let x: Double = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6 * 2 - 0.5
        let dim = Color.white.opacity(still ? 1 : 0.8)
        let stops: [Gradient.Stop] = [.init(color: dim, location: x - 0.4), .init(color: .white, location: x), .init(color: dim, location: x + 0.4)]
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }
}

let appName = Bundle.main.infoDictionary?["CFBundleName"] as? String ?? "App"

enum Brand {
    static let voice = Color(red: 1.0, green: 0.62, blue: 0.26)
}

@MainActor func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(work) }
}
