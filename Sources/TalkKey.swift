import AppKit
import Carbon.HIToolbox

/// Tells when the chosen key goes down and up, without any permission and without receiving other key presses.
/// A key press such as F5 is registered with macOS, which reports that one only. For a modifier alone it asks macOS
/// "which modifiers are down?" and "how many keys and clicks so far?" (a number, not which ones).
@MainActor final class TalkKey {
    enum Event { case down, up, cancelled }
    private let changed: (Event) -> Void
    private var held = false
    private var count: UInt32 = 0
    private var timer: Timer?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(changed: @escaping (Event) -> Void) { self.changed = changed }

    /// Nil: listen for nothing. False when another app has the key.
    func use(_ shortcut: Shortcut?) -> Bool {
        timer?.invalidate()
        timer = nil
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        held = false
        guard let shortcut else { return true }
        guard shortcut.modifiers == 0, let key = Shortcut.alone[shortcut.code] else { return register(shortcut) }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look(key.flag, key.otherSide) } }
        timer.tolerance = 0.015   // lets macOS join it with other work and save power
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return true
    }

    private func look(_ flag: UInt64, _ otherSide: UInt64) {
        let flags = CGEventSource.flagsState(.combinedSessionState).rawValue
        let down = flags & flag != 0 && flags & otherSide == 0
        let alone = flags & Shortcut.allFlags & ~flag == 0
        let now = [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].reduce(UInt32(0)) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) }
        if down && !held {
            held = true
            count = now
            if alone { changed(.down) }
        } else if held && (now != count || !alone) {   // with another key or a click it is a shortcut, not speech
            changed(.cancelled)   // also when both keys are up again before this look, or it would go on listening
            count = now
        } else if held && !down {
            changed(.up)
        }
        if !down { held = false }
    }

    private func register(_ shortcut: Shortcut) -> Bool {
        if handler == nil {
            let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
            InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
                let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                let key = Unmanaged<TalkKey>.fromOpaque(me!).takeUnretainedValue()
                MainActor.assumeIsolated { key.changed(down ? .down : .up) }
                return noErr
            }, 2, kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        return RegisterEventHotKey(UInt32(shortcut.code), shortcut.modifiers, EventHotKeyID(signature: 0x74616C6B, id: 1), GetApplicationEventTarget(), 0, &hotKey) == noErr
    }
}
