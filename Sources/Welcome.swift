import AVFoundation
import SwiftUI

/// The first window: what the app can and cannot do, the two permissions, and a place to try it.
@MainActor final class Welcome {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = appName
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            let content = NSHostingView(rootView: WelcomeView { [weak window] in window?.close() })
            content.safeAreaRegions = []   // the title bar lies over the content
            window.contentView = content
            window.setContentSize(content.fittingSize)
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct WelcomeView: View {
    let done: () -> Void
    @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var typing = Typing.allowed
    @State private var trial = ""
    @ObservedObject private var settings = Settings.shared
    @ObservedObject private var languages = Languages.shared
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tap \(settings.shortcut.label), speak, tap again").font(.system(size: 21, weight: .semibold))
                    Text("Your words appear where the cursor is.").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                fact("wifi.slash", "No internet. macOS itself blocks this app from going online.")
                fact("keyboard", "It does not read what you type. It only learns when your key is pressed.")
                fact("trash", "Sound is turned into text on this Mac and forgotten. Nothing is saved.")
            }
            VStack(spacing: 0) {
                row("Your key", settings.problem.isEmpty ? "Any key you like: one on its own, such as right ⌥, or several, such as ⌃⌥Space." : settings.problem) {
                    Button(settings.choosing ? "Press a key…" : settings.shortcut.label) { settings.choose() }
                }
                Divider()
                row("Language", "English is in the app. Any other is a separate download, so that the app stays small.") { languageMenu }
                Divider()
                permission("Microphone", "Listens only between the two taps.", allowed: microphone == .authorized) {
                    if microphone == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in } } else { open("Privacy_Microphone") }
                }
                Divider()
                permission("Accessibility (optional)", "Writes the words for you. Without it they go to the clipboard and you press ⌘V.", allowed: typing) {
                    Typing.ask()
                    open("Privacy_Accessibility")
                }
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
            VStack(alignment: .leading, spacing: 6) {
                Text("Try it here").font(.headline)
                TextField("Click here, tap \(settings.shortcut.label) and say something", text: $trial, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(2...4)
            }
            HStack {
                Text("Find it later in the menu bar.").foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(EdgeInsets(top: 44, leading: 30, bottom: 24, trailing: 30))
        .frame(width: 500)
        .onReceive(clock) { _ in
            microphone = AVCaptureDevice.authorizationStatus(for: .audio)
            typing = Typing.allowed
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

    private func fact(_ icon: String, _ text: String) -> some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: icon).foregroundStyle(Brand.voice).frame(width: 22) }
    }

    private func permission(_ name: String, _ why: String, allowed: Bool, ask: @escaping () -> Void) -> some View {
        row(name, why) {
            if allowed { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) } else { Button("Allow…", action: ask) }
        }
    }

    private func row(_ name: String, _ why: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                Text(why).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            control()
        }
        .padding(12)
    }

    private func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
