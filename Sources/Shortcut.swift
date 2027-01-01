import AppKit
import Carbon.HIToolbox

/// The key that starts and stops listening: one modifier key alone (right Option), or a key press (F5, ⌃⌥Space).
struct Shortcut: Equatable {
    let code: UInt16
    let modifiers: UInt32   // Carbon's, 0 for a modifier key alone
    let label: String

    /// "Right ⌥" for "right Option ⌥"; F5 and ⌃⌥Space stay as they are.
    var short: String {
        let words = label.split(separator: " ")
        return words.count == 3 ? "\(words[0].capitalized) \(words[2])" : label
    }

    static let standard = Shortcut(code: 61, modifiers: 0, label: "right Option ⌥")

    /// Modifier keys: name, the flag while either side is down, and the flag of the other side.
    static let alone: [UInt16: (label: String, flag: UInt64, otherSide: UInt64)] = [
        61: ("right Option ⌥", 0x80000, 0x20), 58: ("left Option ⌥", 0x80000, 0x40), 54: ("right Command ⌘", 0x100000, 0x08), 55: ("left Command ⌘", 0x100000, 0x10),
        62: ("right Control ⌃", 0x40000, 0x01), 59: ("left Control ⌃", 0x40000, 0x2000), 60: ("right Shift ⇧", 0x20000, 0x02), 56: ("left Shift ⇧", 0x20000, 0x04), 63: ("fn", 0x800000, 0)]
    static let allFlags: UInt64 = 0x9E0000   // Shift, Control, Option, Command and fn

    /// macOS opens emoji, dictation or another keyboard with fn, unless the user set "Press fn key to" to "Do Nothing".
    static var fnIsTaken: Bool { CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int != 0 }

    private static let names: [Int: String] = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"]

    /// Nil for a key that would be lost for typing, such as "a" or ⇧A.
    static func pressed(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ letters: String) -> Shortcut? {
        let name = names[Int(code)]
        guard name?.hasPrefix("F") == true || !flags.isDisjoint(with: [.command, .control, .option]) else { return nil }
        let used = [(NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")].filter { flags.contains($0.0) }
        return Shortcut(code: code, modifiers: used.reduce(0) { $0 | UInt32($1.1) }, label: used.map(\.2).joined() + (name ?? letters.uppercased()))
    }
}

/// What the user chose; kept in the app's own preferences.
@MainActor final class Settings: ObservableObject {
    static let shared = Settings()
    @Published private(set) var shortcut: Shortcut
    @Published private(set) var choosing = false
    /// How often the user has dictated with this key. The pill explains it until they know it.
    var uses: Int { get { UserDefaults.standard.integer(forKey: "uses") } set { UserDefaults.standard.set(newValue, forKey: "uses") } }
    var isNew: Bool { uses < 5 }
    @Published private(set) var problem = ""
    var apply: ((Shortcut?) -> Bool)?   // nil stops listening for the key; false when another app has it
    private var monitor: Any?
    private var lone: UInt16?

    private init() {
        let saved = UserDefaults.standard.array(forKey: "shortcut") ?? []
        if saved.count == 3, let code = saved[0] as? Int, let modifiers = saved[1] as? Int, let label = saved[2] as? String, code != kVK_Function || !Shortcut.fnIsTaken {
            let alone = modifiers == 0 ? Shortcut.alone[UInt16(code)]?.label : nil
            shortcut = Shortcut(code: UInt16(code), modifiers: UInt32(modifiers), label: alone ?? label)
        } else { shortcut = .standard }
    }

    /// Takes the next key pressed in this app's own window. Esc leaves things as they were.
    func choose() {
        guard !choosing else { return stop() }
        choosing = true
        problem = ""
        lone = nil
        _ = apply?(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated { self?.take(event) }
            return nil
        }
    }

    private func take(_ event: NSEvent) {
        if event.type == .flagsChanged {   // a modifier counts when it comes up again with nothing pressed in between
            let down = UInt64(event.modifierFlags.rawValue) & Shortcut.allFlags != 0
            if down { lone = lone == nil ? event.keyCode : UInt16.max } else if let code = lone {
                lone = nil
                if code == kVK_Function, Shortcut.fnIsTaken { problem = "macOS already uses fn. Press another key." } else if let key = Shortcut.alone[code] { set(Shortcut(code: code, modifiers: 0, label: key.label)) }
            }
        } else if event.keyCode == kVK_Escape { stop() } else if let new = Shortcut.pressed(event.keyCode, event.modifierFlags, event.charactersIgnoringModifiers ?? "") { set(new) } else {
            if lone != nil { lone = UInt16.max }
            problem = "You need that key for typing. Press another one."
        }
    }

    private func set(_ new: Shortcut) {
        stop(using: new)
        guard shortcut == new else { return problem = "Another app uses \(new.label). Choose another key." }
        uses = 0
        UserDefaults.standard.set([Int(new.code), Int(new.modifiers), new.label], forKey: "shortcut")
    }

    private func stop(using new: Shortcut? = nil) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        choosing = false
        problem = ""
        if let new, apply?(new) == true { shortcut = new } else { _ = apply?(shortcut) }
    }
}
