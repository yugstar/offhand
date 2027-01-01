import AppKit
import CryptoKit

struct Language: Hashable {
    let code, name, pack: String
    /// The name of its download, the same as packs.sh gives it: "Chinese (Simplified)" is Chinese-Simplified.offhand.
    var file: String { name.folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: " (", with: "-").replacingOccurrences(of: ")", with: "") }
}

/// The languages the user added. English is in the app; any other is a pack: a file the browser downloads, because this app cannot, and the user opens.
@MainActor final class Languages: ObservableObject {
    static let shared = Languages()
    private static let packs = URL(string: "https://github.com/yugstar/offhand/releases/download/languages-1/")!

    let all: [Language]
    @Published private(set) var added: [Language] = []
    @Published private(set) var current: Language
    private var hashes: [String: String] = [:]   // SHA-256 of a pack: its name
    private let inApp = Bundle.main.resourceURL!.appendingPathComponent("models")
    private let own = URL.applicationSupportDirectory.appendingPathComponent("Languages")

    private init() {
        var all: [Language] = []
        for line in try! String(contentsOf: Bundle.main.url(forResource: "languages", withExtension: "tsv")!, encoding: .utf8).split(separator: "\n") {
            let cells = line.split(separator: "\t").map(String.init)
            hashes[cells[1]] = cells[0]
            all += cells.dropFirst(2).map { $0.split(separator: "=").map(String.init) }.map { Language(code: $0[0], name: $0[1], pack: cells[0]) }
        }
        self.all = all.sorted { $0.name < $1.name }
        current = all[0]
        let saved = UserDefaults.standard.stringArray(forKey: "languages") ?? []
        added = [current] + self.all.filter { $0 != current && saved.contains($0.code) && file($0) != nil }
        if let last = added.first(where: { $0.code == UserDefaults.standard.string(forKey: "language") }) { current = last }
    }

    var speech: Speech.Language { Speech.Language(code: current.code, model: file(current) ?? inApp, words: Words.all) }

    func choose(_ language: Language) {
        guard file(language) != nil else { return offer(language) }
        if !added.contains(language) { added.append(language) }
        current = language
        UserDefaults.standard.set(added.map(\.code), forKey: "languages")
        UserDefaults.standard.set(language.code, forKey: "language")
    }

    /// Takes a pack only if it is, to the byte, one this version was made with. Returns what to tell the user.
    func add(_ url: URL) -> String {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return "macOS did not let me read that file" }
        guard let pack = hashes[SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()] else { return "Not a complete language file. Download it again" }
        do {
            try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
            try data.write(to: own.appendingPathComponent(pack + ".tzf"), options: .atomic)
        } catch { return error.localizedDescription }
        let inside = all.filter { $0.pack == pack }   // one model often knows several languages
        choose(inside.first { url.lastPathComponent.hasPrefix($0.file) } ?? inside[0])
        return "\(current.name) is ready"
    }

    private func file(_ language: Language) -> URL? {
        [inApp, own].map { $0.appendingPathComponent(language.pack + ".tzf") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func offer(_ language: Language) {
        let alert = NSAlert()
        alert.messageText = "Add \(language.name)?"
        alert.informativeText = "Your browser downloads one file, about 40 MB. Open it, and \(language.name) is ready."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(Self.packs.appendingPathComponent(language.file + ".offhand")) }
    }
}
