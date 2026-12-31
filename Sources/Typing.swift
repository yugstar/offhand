import AppKit

/// Writes text at the cursor as key presses. The clipboard is never read.
enum Typing {
    static var allowed: Bool { CGPreflightPostEventAccess() }
    static func ask() { CGRequestPostEventAccess() }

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
