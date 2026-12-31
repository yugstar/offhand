import AppKit

/// Tells when the right Option key goes down and up, without any permission and without receiving a single key press:
/// it asks macOS "which of Shift, Control, Option and Command are down?" and "how many keys have been pressed?" (a number, not which ones).
@MainActor final class OptionKey {
    enum Event { case down, up, cancelled }
    private static let option: UInt64 = 0x80000, left: UInt64 = 0x20   // NX_ALTERNATEMASK, NX_DEVICELALTKEYMASK
    private let changed: (Event) -> Void
    private var held = false
    private var presses: UInt32 = 0
    private var timer: Timer?

    init(changed: @escaping (Event) -> Void) { self.changed = changed }

    func start() {
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer.tolerance = 0.015   // lets macOS join it with other work and save power
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func look() {
        let flags = CGEventSource.flagsState(.combinedSessionState).rawValue
        let down = flags & Self.option != 0 && flags & Self.left == 0
        let count = CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
        if down && !held {
            held = true
            presses = count
            changed(.down)
        } else if held && count != presses {   // Option with another key is a shortcut or a special letter, not speech
            presses = count
            changed(.cancelled)
        } else if held && !down {
            held = false
            changed(.up)
        }
        if !down { held = false }
    }
}
