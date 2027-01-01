import AppKit

// The app's key and typing code in a window of its own. Signed like the app, it is held, cancelled and typed into for real.
@MainActor final class Check: NSObject, NSApplicationDelegate {
    nonisolated static let words = "Hello, it works: नमस्ते दुनिया, क्षत्रिय 100%. A longer line to see that no letter is lost on the way. 👍🏽 "
    var seen: [String] = []
    let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 700, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
    let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 700, height: 200))
    lazy var key = TalkKey { [weak self] in self?.seen.append("\($0)") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        field.isAutomaticQuoteSubstitutionEnabled = false
        window.contentView = field
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(field)
        _ = key.use(.standard)
        after(6.5) { self.seen.append("|"); _ = self.key.use(Shortcut.pressed(49, [.control, .option], " ")); self.key.takeEscape(true) }
        print("typing allowed: \(Typing.allowed)")
        after(9.5) {   // meanwhile press.swift uses the keyboard: its first keys are done after about 5 seconds, ⌃⌥Space comes at about 8
            self.key.takeEscape(false)
            print("keys: \(self.seen.joined(separator: " "))")
            self.field.string = ""
            if Typing.allowed { DispatchQueue.global().async { Typing.write(Self.words) } }
            after(2) {
                print("typed: \(self.field.string == Self.words ? "exact" : self.field.string)")
                exit(0)
            }
        }
    }
}

@MainActor func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(work) }
}

@main enum Main {
    static func main() {
        setvbuf(stdout, nil, _IONBF, 0)
        MainActor.assumeIsolated {
            let check = Check()
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.delegate = check
            withExtendedLifetime(check) { NSApplication.shared.run() }
        }
    }
}
