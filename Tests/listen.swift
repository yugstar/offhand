import AVFoundation

// Reads a spoken sound file with the app's own code: listen <Silero VAD> <model> <file> <language>
@main enum Check {
    static func main() throws {
        let first = [Speech.Word(text: "test", start: 0, end: 1), Speech.Word(text: "fails.", start: 1, end: 2), Speech.Word(text: "Run", start: 4, end: 5), Speech.Word(text: "it.", start: 5, end: 6)]
        precondition(Speech.shorten([Float](repeating: 0, count: 6 * 16000), first).count == Int(4.3 * 16000))
        precondition(Speech.mark(first, as: ["a", "test", "fails,", "run", "it"].map { Speech.Word(text: $0) }).map(\.text) == ["test", "fails,", "run", "it."])
        precondition(Speech.mark(first, as: [Speech.Word(text: "tests")]) == first)   // heard differently: nothing changes
        precondition(Speech.finish("Kubectl, open argo cd and Meghlayer's page...", ["kubectl", "Argo CD", "MeghLayer", "age"]) == "kubectl, open Argo CD and MeghLayer's page.")
        let args = CommandLine.arguments
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: args[3]), commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        Speech(voice: URL(fileURLWithPath: args[1])).text(from: samples, in: Speech.Language(code: args[4], model: URL(fileURLWithPath: args[2]), words: Array(args.dropFirst(5)))) {
            print((try? $0.get()) ?? "\($0)")
            exit(0)
        }
        dispatchMain()
    }
}
