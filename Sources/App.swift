import AppKit
import AVFoundation
import ServiceManagement

/// The menu bar item, and the path from a held key to written text.
@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum State { case idle, recording, stopping }
    private static let tap = 0.4   // seconds; a shorter press keeps listening until the next one, a longer one ends with it
    private static let shortest = 0.4, longest = 300.0, tail = 0.25   // seconds; tail: the last syllable, spoken as the key goes up

    private let speech = Speech(folder: Bundle.main.resourceURL!.appendingPathComponent("models"))
    private let recorder = Recorder()
    private let hud = Hud()
    private let welcome = Welcome()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var key = TalkKey { [weak self] in self?.keyChanged($0) }
    private var state = State.idle
    private var recording = 0
    private var pressed = Date.distantPast
    private var tapped = false
    private var last = ""

    private var language: Speech.Language {
        let code = UserDefaults.standard.string(forKey: "language")
        return Speech.languages.first { $0.code == code } ?? Speech.languages[0]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        icon("waveform")
        recorder.level = { [weak self] level in DispatchQueue.main.async { MainActor.assumeIsolated { self?.hud.level = level } } }
        Settings.shared.apply = { [weak self] in self?.key.use($0) ?? false }
        _ = key.use(Settings.shared.shortcut)
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            welcome.show()
        } else {
            hud.show(.ready)
        }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        welcome.show()
        return false
    }

    private func keyChanged(_ event: TalkKey.Event) {
        switch event {
        case .down: if state == .recording { end() } else { begin() }
        case .up:
            guard state == .recording, !tapped else { return }
            if Date().timeIntervalSince(pressed) < Self.tap { tapped = true } else { end() }
        case .cancelled: if !tapped { cancel() }
        }
    }

    private func begin() {
        guard state == .idle else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return welcome.show() }
        guard recorder.start() else { return hud.show(.note("No microphone found")) }
        speech.prepare(language)
        state = .recording
        pressed = Date()
        tapped = false
        recording += 1
        let this = recording
        icon("waveform.circle.fill")
        hud.level = 0
        hud.show(.listening)
        after(Self.longest) { if self.recording == this { self.end() } }   // the key's release can be missed, for example when the screen locks
    }

    private func cancel() {
        guard state == .recording else { return }
        _ = recorder.stop()
        rest()
    }

    private func end() {
        guard state == .recording else { return }
        state = .stopping
        after(Self.tail) {
            let samples = self.recorder.stop()
            guard Double(samples.count) >= Self.shortest * Recorder.rate else { return self.rest() }
            self.hud.show(.writing)
            self.speech.text(from: samples, in: self.language) { result in
                DispatchQueue.main.async { MainActor.assumeIsolated { self.finish(result) } }
            }
        }
    }

    private func finish(_ result: Result<String, Speech.Failure>) {
        rest()
        switch result {
        case .failure(let failure): hud.show(.note(failure.message))
        case .success(""): hud.show(.note("Heard nothing"))
        case .success(let text):
            last = text
            if Typing.allowed { return Typing.write(text + " ") }
            copy(text)
            hud.show(.note("Copied. Press ⌘V to paste"))
        }
    }

    private func rest() {
        state = .idle
        icon("waveform")
        hud.hide()
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func icon(_ name: String) {
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: appName)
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
        add("Tap \(Settings.shared.shortcut.label), speak, tap again", nil)
        menu.addItem(.separator())
        for one in Speech.languages { add(one.name, #selector(choose), on: one.code == language.code, value: one.code) }
        menu.addItem(.separator())
        add("Copy last text", last.isEmpty ? nil : #selector(copyLast))
        add("Start at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        add("Key, permissions and help…", #selector(showWelcome))
        menu.addItem(.separator())
        add("Quit \(appName) \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")", #selector(quit))
    }

    @objc private func showWelcome() { welcome.show() }
    @objc private func choose(_ row: NSMenuItem) { UserDefaults.standard.set(row.representedObject, forKey: "language") }
    @objc private func copyLast() { copy(last) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { hud.show(.note(error.localizedDescription)) }
    }
}
