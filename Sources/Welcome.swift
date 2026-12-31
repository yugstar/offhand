import AVFoundation
import SwiftUI

/// The app's one window. It asks for one thing at a time, then shows the key and the language.
@MainActor final class Welcome {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = appName
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            let content = NSHostingView(rootView: WelcomeView(front: { [weak self] in self?.show() }) { [weak window] in window?.close() })
            content.safeAreaRegions = []   // the title bar lies over the content
            window.contentView = content
            window.setContentSize(content.fittingSize)
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()   // macOS may refuse to activate the app just after one of its own questions
    }
}

/// Words spoken while the window is in front, where there is nowhere to type them.
@MainActor final class Heard: ObservableObject {
    static let shared = Heard()
    @Published var text = ""
}

private struct WelcomeView: View {
    let front: () -> Void
    let done: () -> Void
    @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var typing = Typing.allowed
    @ObservedObject private var heard = Heard.shared
    @ObservedObject private var settings = Settings.shared
    @ObservedObject private var languages = Languages.shared
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            if microphone != .authorized { hear } else if !typing { write } else { ready }
        }
        .multilineTextAlignment(.center)
        .padding(EdgeInsets(top: 52, leading: 40, bottom: 26, trailing: 40))
        .frame(width: 480, height: 370)
        .onReceive(clock) { _ in
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
            typing = Typing.allowed
        }
    }

    // MARK: the three pages

    @ViewBuilder private var hear: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104).accessibilityHidden(true)
        title("Speak. It types.", "Your voice stays on this Mac.")
        Spacer()
        main("Allow microphone") {
            if microphone == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in DispatchQueue.main.async { front() } } } else {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            }
        }
    }

    @ViewBuilder private var write: some View {
        Switch()
        title("Let it type for you", "Turn on \(appName) in System Settings.")
        Spacer()
        main("Open System Settings") { Typing.ask() }
    }

    @ViewBuilder private var ready: some View {
        Keys(shortcut: settings.shortcut)
        title(settings.choosing ? "Press your new key" : "Press \(settings.shortcut.label)",
              !settings.problem.isEmpty ? settings.problem : settings.choosing ? "For example, Command on the right." : heard.text.isEmpty ? "Talk. Press it again." : heard.text)
        Spacer()
        HStack(alignment: .bottom, spacing: 16) {
            choice("Key") { Button(settings.choosing ? "Cancel" : settings.shortcut.label) { settings.choose() } }
            choice("Language") { languageMenu }
            Spacer()
            Button("Done", action: done).keyboardShortcut(.defaultAction).controlSize(.large)
        }
    }

    // MARK: parts

    private func title(_ text: String, _ more: String) -> some View {
        VStack(spacing: 8) {
            Text(text).font(.system(size: 26, weight: .semibold))
            Text(more).font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(4).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 24)
    }

    private func main(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(text).frame(width: 200) }.keyboardShortcut(.defaultAction).controlSize(.extraLarge)
    }

    private func choice(_ name: String, @ViewBuilder control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.callout).foregroundStyle(.secondary)
            control()
        }
    }

    private var languageMenu: some View {
        Menu(languages.current.name) {
            ForEach(languages.added, id: \.self) { one in Button(one.name) { languages.choose(one) } }
            Menu("Add a language") {
                ForEach(languages.all.filter { !languages.added.contains($0) }, id: \.self) { one in Button(one.name) { languages.choose(one) } }
            }
        }
        .fixedSize()
    }
}

/// The bottom row of a Mac's keyboard with the chosen key lit, or the keys themselves when they are not in that row.
private struct Keys: View {
    let shortcut: Shortcut
    private static let row: [(code: UInt16, symbol: String, name: String, width: CGFloat)] = [
        (63, "", "fn", 40), (59, "⌃", "control", 46), (58, "⌥", "option", 46), (55, "⌘", "command", 56), (49, "", "", 80), (54, "⌘", "command", 56), (61, "⌥", "option", 46)]

    var body: some View {
        HStack(spacing: 5) {
            if shortcut.modifiers == 0, Self.row.contains(where: { $0.code == shortcut.code }) {
                ForEach(Self.row.filter { $0.code != 63 || !Shortcut.fnIsTaken }, id: \.code) { key in cap(key.symbol, key.name, key.width, lit: key.code == shortcut.code) }
            } else {
                Text(shortcut.label).font(.system(size: 22, weight: .medium)).foregroundStyle(.black.opacity(0.8)).padding(.horizontal, 22).frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Brand.voice))
            }
        }
        .frame(height: 64)
        .accessibilityHidden(true)
    }

    private func cap(_ symbol: String, _ name: String, _ width: CGFloat, lit: Bool) -> some View {
        VStack(spacing: 5) {
            Text(symbol).font(.system(size: 14, weight: .medium))
            Text(name).font(.system(size: 9.5, weight: .medium))
        }
        .foregroundStyle(lit ? Color.black.opacity(0.8) : .secondary)
        .frame(width: width, height: 50)
        .background(RoundedRectangle(cornerRadius: 7).fill(lit ? AnyShapeStyle(Brand.voice) : AnyShapeStyle(.quaternary.opacity(0.6))))
        .shadow(color: lit ? Brand.voice.opacity(0.45) : .clear, radius: 10)
    }
}

/// What the row in System Settings looks like when it is on.
private struct Switch: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
            Text(appName).font(.system(size: 15, weight: .medium))
            Spacer()
            Capsule().fill(Color.accentColor).frame(width: 40, height: 24).overlay(alignment: .trailing) { Circle().fill(.white).padding(2.5) }
        }
        .padding(.horizontal, 16)
        .frame(width: 300, height: 62)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.6)))
        .padding(.vertical, 21)
        .accessibilityHidden(true)
    }
}
