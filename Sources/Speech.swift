import Foundation

/// Turns recorded sound into text with TinyASR. The model is in memory only around a dictation.
final class Speech: @unchecked Sendable {
    struct Language { let code, name, model: String }
    static let languages = [Language(code: "en", name: "English", model: "en-ru-uk"),
                            Language(code: "hi", name: "Hindi", model: "hi-mr-ur")]
    static let keepLoaded = 60.0   // seconds after the last use

    private let queue = DispatchQueue(label: "speech", qos: .userInitiated)
    private let folder: URL
    private var models: OpaquePointer?
    private var loaded = ""
    private var uses = 0

    init(folder: URL) { self.folder = folder }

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
        models = tinyasr_load_file(folder.appendingPathComponent(language.model + ".tzf").path,
                                   folder.appendingPathComponent("silero_vad.onnx").path, &error, error.count)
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
        loaded = ""
        malloc_zone_pressure_relief(nil, 0)
    }

    private func recognize(_ samples: [Float], _ language: Language) -> Result<String, Failure> {
        if let failure = load(language) { return .failure(failure) }
        var error = [CChar](repeating: 0, count: 512)
        guard let file = tinyasr_file_new(models, language.code, 0, &error, error.count) else {
            return .failure(Failure(message: String(cString: error)))
        }
        defer { tinyasr_file_free(file) }
        var words: [String] = []
        func collect() {
            while let json = tinyasr_file_next(file) {
                let list = try? JSONSerialization.jsonObject(with: Data(String(cString: json).utf8)) as? [[String: Any]]
                words += (list ?? []).compactMap { $0["text"] as? String }
            }
        }
        samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
        collect()
        tinyasr_file_finish(file)
        collect()
        return .success(words.joined(separator: " "))
    }
}
