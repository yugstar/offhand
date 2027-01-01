import AppKit
import AVFoundation
import ServiceManagement

/// The menu bar item, and the path from a held key to written text.
@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum State { case idle, recording, stopping }
    private static let tap = 0.4   // seconds; a shorter press keeps listening until the next one, a longer one ends with it
    private static let shortest = 0.4, longest = 300.0, tail = 0.25   // seconds; tail: the last syllable, spoken as the key goes up

    private let speech = Speech(voice: Bundle.main.resourceURL!.appendingPathComponent("models/silero_vad.onnx"))
    private let recorder = Recorder()
    private let hud = Hud()
    private let welcome = Welcome()
    private let words = Words()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var key = TalkKey { [weak self] in self?.keyChanged($0) }
    private var state = State.idle
    private var recording = 0
    private var pressed = Date.distantPast
    private var tapped = false
    private var last = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        NSApp.mainMenu = Words.editMenu()
        icon("waveform")
        recorder.level = { [weak self] level in DispatchQueue.main.async { MainActor.assumeIsolated { self?.hud.level = level } } }
        Settings.shared.apply = { [weak self] in self?.key.use($0) ?? false }
        _ = key.use(Settings.shared.shortcut)
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { after(1) { self?.useNewPermission() } }   // macOS says so a moment before it is true
        }
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            welcome.show()
        } else {
            hud.show(.ready)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) { useNewPermission() }

    /// The switch in System Settings was moved, or the user came back from there: open again, with the window, to have the permission.
    private func useNewPermission() {
        guard Typing.asked, !Typing.allowed, state == .idle else { return }
        UserDefaults.standard.set(false, forKey: "welcomed")
        Typing.reopen()
    }

    /// A language file was opened, perhaps before the app had started.
    func application(_ app: NSApplication, open urls: [URL]) {
        DispatchQueue.main.async { for url in urls { self.hud.show(.note(Languages.shared.add(url))) } }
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
        case .escape: cancel()
        }
    }

    private func begin() {
        guard state == .idle else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return welcome.show() }
        guard recorder.start() else { return hud.show(.note("No microphone found")) }
        speech.prepare(Languages.shared.speech)
        state = .recording
        pressed = Date()
        tapped = false
        recording += 1
        let this = recording
        key.takeEscape(true)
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
        key.takeEscape(false)
        after(Self.tail) {
            let samples = self.recorder.stop()
            guard Double(samples.count) >= Self.shortest * Recorder.rate else { return self.rest() }
            self.hud.show(.writing)
            self.speech.text(from: samples, in: Languages.shared.speech) { result in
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
            Settings.shared.uses += 1
            if let field = NSApp.keyWindow?.firstResponder as? NSTextView { return field.insertText(text, replacementRange: field.selectedRange()) }
            if NSApp.isActive { return Heard.shared.text = text }
            if Typing.allowed { return Typing.write(text + " ") }
            copy(text)
            hud.show(.note("Copied. Press ⌘V to paste"))
            if Typing.asked { after(2.5) { if self.state == .idle { Typing.reopen() } } }   // it may be allowed by now: the next one is typed
        }
    }

    private func rest() {
        state = .idle
        key.takeEscape(false)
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
        @discardableResult func add(_ title: String, _ action: Selector?, on: Bool = false, value: Any? = nil, to submenu: NSMenu? = nil) -> NSMenuItem {
            let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
            row.target = self
            row.state = on ? .on : .off
            row.representedObject = value
            (submenu ?? menu).addItem(row)
            return row
        }
        add("Press \(Settings.shared.shortcut.label) and speak", nil)
        menu.addItem(.separator())
        let languages = Languages.shared, others = NSMenu()
        for one in languages.added { add(one.name, #selector(choose), on: one == languages.current, value: one) }
        for one in languages.all where !languages.added.contains(one) { add(one.name, #selector(choose), value: one, to: others) }
        add("Add a language", nil).submenu = others
        menu.addItem(.separator())
        add("Copy last text", last.isEmpty ? nil : #selector(copyLast))
        add("Start at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        add("My words…", #selector(showWords))
        add("Settings…", #selector(showWelcome))
        menu.addItem(.separator())
        add("Check for updates", #selector(showReleases))
        add("Quit \(appName) \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")", #selector(quit))
    }

    @objc private func showWelcome() { welcome.show() }
    @objc private func showWords() { words.show() }
    @objc private func showReleases() { NSWorkspace.shared.open(URL(string: "https://github.com/yugstar/offhand/releases/latest")!) }   // in the browser: the app cannot go online
    @objc private func choose(_ row: NSMenuItem) { Languages.shared.choose(row.representedObject as! Language) }
    @objc private func copyLast() { copy(last) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { hud.show(.note(error.localizedDescription)) }
    }
}
