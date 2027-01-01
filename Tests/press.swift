import CoreGraphics
import Foundation

// Presses real keys, Esc last: right Option alone, then right Option with "e", slowly and very fast; left Option must not count. Then ⌃⌥Space.
func key(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags, wait: useconds_t = 200_000) {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    event.flags = flags
    event.post(tap: .cghidEventTap)
    usleep(wait)
}
let left = CGEventFlags(rawValue: 0x80020), right = CGEventFlags(rawValue: 0x80040)   // as a real keyboard sends them
key(58, true, left); usleep(400_000); key(58, false, [])
key(61, true, right); usleep(600_000); key(61, false, [])
key(61, true, right); key(14, true, right); key(14, false, right); key(61, false, [], wait: 600_000)   // a busy Mac may look late
key(61, true, right); key(14, true, right, wait: 0); key(14, false, right, wait: 0); key(61, false, [])
usleep(2_400_000)
key(49, true, [.maskControl, .maskAlternate]); key(49, false, [.maskControl, .maskAlternate])
key(53, true, []); key(53, false, [])
