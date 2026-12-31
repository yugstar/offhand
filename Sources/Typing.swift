import AppKit

/// Writes text at the cursor as key presses. The clipboard is never read.
enum Typing {
    static var allowed: Bool { CGPreflightPostEventAccess() }
    @MainActor private(set) static var asked = false

    @MainActor static func ask() {
        asked = true
        let before = UserDefaults.standard.bool(forKey: "askedTyping")
        UserDefaults.standard.set(true, forKey: "askedTyping")
        CGRequestPostEventAccess()   // puts the app in the list; the first time macOS shows a question that leads there
        if before { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }
    }

    /// macOS tells a running app nothing about a permission it was just given; only a newly opened one has it.
    @MainActor static func reopen() {
        let new = NSWorkspace.OpenConfiguration()
        new.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: new) { app, _ in
            if app != nil { DispatchQueue.main.async { NSApp.terminate(nil) } }
        }
    }

    static func write(_ text: String) {
        for piece in pieces(text) {
            var units = Array(piece.utf16)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
                event?.post(tap: .cgSessionEventTap)
            }
            usleep(3000)   // some apps lose letters that come all at once
        }
    }

    /// macOS passes on about 20 UTF-16 units per event; a letter with its marks is never cut in two.
    static func pieces(_ text: String) -> [String] {
        text.reduce(into: []) { list, letter in
            if let last = list.last, last.utf16.count + letter.utf16.count <= 16 { list[list.count - 1].append(letter) } else { list.append(String(letter)) }
        }
    }
}
