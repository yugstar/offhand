import Foundation

/// Turns recorded sound into text with TinyASR. The model is in memory only around a dictation.
final class Speech: @unchecked Sendable {
    struct Language { let code: String, model: URL, words: [String] }   // words: the user's own
    static let keepLoaded = 60.0   // seconds after the last use

    private let queue = DispatchQueue(label: "speech", qos: .userInitiated)
    private let voice: URL   // Silero VAD
    private var models: OpaquePointer?
    private var loaded: URL?
    private var uses = 0

    init(voice: URL) { self.voice = voice }

    /// Called when the key goes down, so that the model is ready when it comes up.
    func prepare(_ language: Language) {
        queue.async { _ = self.load(language) }
    }

    func text(from samples: [Float], in language: Language, done: @escaping (Result<String, Failure>) -> Void) {
        queue.async { done(self.recognize(samples, language)) }
    }

    struct Failure: Error { let message: String }

    private func load(_ language: Language) -> Failure? {
        uses += 1
        let use = uses
        queue.asyncAfter(deadline: .now() + Self.keepLoaded) { if self.uses == use { self.unload() } }
        if models != nil, loaded == language.model { return nil }
        unload()
        var error = [CChar](repeating: 0, count: 512)
        models = tinyasr_load_file(language.model.path, voice.path, &error, error.count)
        guard let models else { return Failure(message: String(cString: error)) }
        var cores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0)
        tinyasr_set_threads(models, UInt32(max(1, cores)))
        loaded = language.model
        return nil
    }

    private func unload() {
        if let models { tinyasr_free(models) }
        models = nil
        loaded = nil
        malloc_zone_pressure_relief(nil, 0)
    }

    struct Word: Equatable { var text: String, start = 0.0, end = 0.0 }   // seconds
    static let pause = 0.3   // seconds

    private func recognize(_ samples: [Float], _ language: Language) -> Result<String, Failure> {
        if let failure = load(language) { return .failure(failure) }
        switch words(in: samples, language) {
        case .failure(let failure): return .failure(failure)
        case .success(var heard):
            // The engine ends a sentence at a pause, also when the speaker was only thinking. Heard again with short
            // pauses it goes by the meaning, so the marks at the pauses come from there. The words stay as first heard.
            if !Self.stops(in: heard).isEmpty, case .success(let again) = words(in: Self.shorten(samples, heard), language) {
                heard = Self.mark(heard, as: again)
            }
            return .success(Self.finish(heard.map(\.text).joined(separator: " "), language.words))
        }
    }

    private func words(in samples: [Float], _ language: Language) -> Result<[Word], Failure> {
        var error = [CChar](repeating: 0, count: 512)
        guard let file = tinyasr_file_new(models, language.code, 0, &error, error.count) else {
            return .failure(Failure(message: String(cString: error)))
        }
        defer { tinyasr_file_free(file) }
        // The dash keeps two entries from being read as one name. Measured: 2.5 misses more words, from 5 on they turn up in ordinary speech.
        if !language.words.isEmpty { tinyasr_file_set_context(file, language.words.joined(separator: " - "), nil, nil, 3.5) }
        var words: [Word] = []
        func collect() {
            while let json = tinyasr_file_next(file) {
                let list = try? JSONSerialization.jsonObject(with: Data(String(cString: json).utf8)) as? [[String: Any]]
                words += (list ?? []).compactMap { word in
                    (word["text"] as? String).map { Word(text: $0, start: word["start"] as? Double ?? 0, end: word["end"] as? Double ?? 0) }
                }
            }
        }
        samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
        collect()
        tinyasr_file_finish(file)
        collect()
        return .success(words)
    }

    /// The user's words spelled their way, and a full stop where the engine thinks more was to come: the key was pressed, so it was not.
    static func finish(_ text: String, _ words: [String]) -> String {
        words.reduce(text.hasSuffix("...") ? String(text.dropLast(2)) : text) { text, word in
            text.replacingOccurrences(of: "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{N}])",
                                      with: NSRegularExpression.escapedTemplate(for: word), options: [.regularExpression, .caseInsensitive])
        }
    }

    /// The words that end with a full stop and a pause.
    static func stops(in words: [Word]) -> [Int] {
        words.indices.dropLast().filter { i in
            [".", "।", "。"].contains { words[i].text.hasSuffix($0) } && words[i + 1].start - words[i].end > pause
        }
    }

    /// The same sound with every pause between two words cut to `pause`.
    static func shorten(_ samples: [Float], _ words: [Word]) -> [Float] {
        var short: [Float] = [], from = 0
        for (word, next) in zip(words, words.dropFirst()) {
            let cut = Int((word.end + pause / 2) * 16000), on = min(Int((next.start - pause / 2) * 16000), samples.count)
            if cut >= from, on > cut { short += samples[from..<cut]; from = on }
        }
        return short + samples[from...]
    }

    /// `words` with the marks and capitals around each stop as in `again`, where the same two words follow each other there.
    static func mark(_ words: [Word], as again: [Word]) -> [Word] {
        func bare(_ word: Word) -> String { word.text.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        var marked = words
        for i in stops(in: words) {
            let pairs = again.indices.dropLast().filter { bare(again[$0]) == bare(words[i]) && bare(again[$0 + 1]) == bare(words[i + 1]) }
            guard let pair = pairs.min(by: { abs($0 - i) < abs($1 - i) }) else { continue }
            marked[i].text = again[pair].text
            if !stops(in: words).contains(i + 1) { marked[i + 1].text = again[pair + 1].text }
        }
        return marked
    }
}
