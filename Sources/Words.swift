import SwiftUI

/// The user's own words, one per line, and the window where they are written.
@MainActor final class Words {
    private var window: NSWindow?

    static var all: [String] {
        (UserDefaults.standard.string(forKey: "words") ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: WordsView()))
            window.styleMask = [.titled, .closable]
            window.title = "My words"
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 360, height: 320))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Copy, paste and undo work in a window only when the app has a menu with them, also one that is never shown.
    static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"), ("Close", "performClose:", "w")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        return menu
    }
}

private struct WordsView: View {
    @AppStorage("words") private var words = ""
    @FocusState private var writing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Names and terms, spelled your way. One per line.").font(.system(size: 13)).foregroundStyle(.secondary)
            TextEditor(text: $words)
                .font(.system(size: 15)).autocorrectionDisabled().scrollContentBackground(.hidden).scrollIndicators(.never).focused($writing)
                .overlay(alignment: .topLeading) {
                    if words.isEmpty { Text("kubectl\nArgo CD\nGrafana").font(.system(size: 15)).foregroundStyle(.tertiary).padding(.leading, 5).allowsHitTesting(false).accessibilityHidden(true) }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9).fill(.quaternary.opacity(0.5)))
                .accessibilityLabel("My words")
        }
        .padding(20)
        .frame(width: 360, height: 320)
        .onAppear { writing = true }
    }
}
