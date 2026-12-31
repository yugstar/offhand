import AppKit
import AVFoundation
import ServiceManagement

/// The menu bar item: hold the right Option key, speak, let go.
@MainActor final class App: NSObject, NSMenuDelegate {
    private enum State { case idle, recording, stopping }
    private static let rightOption: UInt16 = 61
    private static let rightOptionDown: UInt = 0x40   // NX_DEVICERALTKEYMASK
    private static let shortest = 0.4, longest = 300.0, tail = 0.25   // seconds; tail: the last syllable, spoken as the key goes up

    private let speech = Speech(folder: Bundle.main.resourceURL!.appendingPathComponent("models"))
    private let recorder = Recorder()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var state = State.idle
    private var recording = 0
    private var last = ""
    private var problem: String?
    private var monitor: Any?

    private var language: Speech.Language {
        let code = UserDefaults.standard.string(forKey: "language")
        return Speech.languages.first { $0.code == code } ?? Speech.languages[0]
    }

    func start() {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        icon("mic")
        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        let ask = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(ask)
        listen()
    }

    /// Only presses of modifier keys (Option, Shift...) are listened to, never what is typed.
    private func listen() {
        guard AXIsProcessTrusted() else { return after(2) { self.listen() } }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { event in
            let code = event.keyCode, flags = event.modifierFlags.rawValue
            MainActor.assumeIsolated {
                guard code == Self.rightOption else { return }
                if flags & Self.rightOptionDown != 0 { self.begin() } else { self.end() }
            }
        }
    }

    private func begin() {
        guard state == .idle else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            return fail("Allow the microphone in System Settings, Privacy & Security")
        }
        guard recorder.start() else { return fail("No microphone found") }
        speech.prepare(language)
        problem = nil
        state = .recording
        recording += 1
        let this = recording
        icon("mic.fill")
        after(Self.longest) { if self.recording == this { self.end() } }   // the key's release can be missed, for example when the screen locks
    }

    private func end() {
        guard state == .recording else { return }
        state = .stopping
        icon("ellipsis")
        after(Self.tail) {
            let samples = self.recorder.stop()
            guard Double(samples.count) >= Self.shortest * Recorder.rate else { return self.rest() }
            self.speech.text(from: samples, in: self.language) { result in
                DispatchQueue.main.async { MainActor.assumeIsolated { self.finish(result) } }
            }
        }
    }

    private func finish(_ result: Result<String, Speech.Failure>) {
        rest()
        switch result {
        case .failure(let failure): fail(failure.message)
        case .success(let text) where !text.isEmpty:
            last = text
            paste(text + " ")
        case .success: break
        }
    }

    private func rest() {
        state = .idle
        icon("mic")
    }

    private func fail(_ message: String) {
        problem = message
        NSSound.beep()
    }

    private func icon(_ name: String) {
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Earshot")
    }

    // MARK: menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false, value: Any? = nil) {
            let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
            row.target = self
            row.state = on ? .on : .off
            row.representedObject = value
            menu.addItem(row)
        }
        if !AXIsProcessTrusted() { add("Allow Earshot in Accessibility…", #selector(openAccessibility)) }
        add(problem ?? "Hold the right Option key and speak", nil)
        menu.addItem(.separator())
        for one in Speech.languages { add(one.name, #selector(choose), on: one.code == language.code, value: one.code) }
        menu.addItem(.separator())
        add("Copy last text", last.isEmpty ? nil : #selector(copyLast))
        add("Start at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("Quit Earshot", #selector(quit))
    }

    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func choose(_ row: NSMenuItem) { UserDefaults.standard.set(row.representedObject, forKey: "language") }

    @objc private func copyLast() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(last, forType: .string)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { fail("Start at login: \(error.localizedDescription)") }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
