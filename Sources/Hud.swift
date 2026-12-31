import SwiftUI

/// The small pill at the bottom of the screen while you speak.
@MainActor final class Hud: ObservableObject {
    enum Phase: Equatable { case listening, writing, note(String) }
    @Published var phase = Phase.listening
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
        let size = NSSize(width: 360, height: 72)
        panel.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 24, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        if case .note = phase {
            let this = shown
            after(2.5) { if self.shown == this { self.hide() } }
        }
    }

    func hide() {
        shown += 1
        panel.orderOut(nil)
    }
}

private struct HudView: View {
    @ObservedObject var hud: Hud

    var body: some View {
        HStack(spacing: 10) {
            switch hud.phase {
            case .listening:
                Bars(level: hud.level)
                Text("Listening. Tap right ⌥ to finish")
            case .writing:
                ProgressView().controlSize(.small)
                Text("Writing")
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

private struct Bars: View {
    let level: Float
    private let shape: [CGFloat] = [0.45, 0.8, 1, 0.7, 0.4]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(shape.indices, id: \.self) { i in
                Capsule().fill(Brand.voice).frame(width: 3, height: 4 + 18 * shape[i] * CGFloat(level))
            }
        }
        .frame(height: 22)
        .animation(.easeOut(duration: 0.12), value: level)
    }
}

enum Brand {
    static let voice = Color(red: 1.0, green: 0.62, blue: 0.26)
}

@MainActor func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(work) }
}
