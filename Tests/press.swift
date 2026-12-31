import CoreGraphics
import Foundation

// Presses real keys: right Option alone, then right Option with "e"; left Option must not count. Then ⌃⌥Space.
func key(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    event.flags = flags
    event.post(tap: .cghidEventTap)
    usleep(200_000)
}
let left = CGEventFlags(rawValue: 0x80020), right = CGEventFlags(rawValue: 0x80040)   // as a real keyboard sends them
key(58, true, left); usleep(400_000); key(58, false, [])
key(61, true, right); usleep(600_000); key(61, false, [])
key(61, true, right); key(14, true, right); key(14, false, right); key(61, false, [])
usleep(3_000_000)
key(49, true, [.maskControl, .maskAlternate]); key(49, false, [.maskControl, .maskAlternate])
