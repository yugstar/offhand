import AVFoundation

// Reads a spoken sound file with the app's own code: listen <Silero VAD> <model> <file> <language>
@main enum Check {
    static func main() throws {
        let args = CommandLine.arguments
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: args[3]), commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        Speech(voice: URL(fileURLWithPath: args[1])).text(from: samples, in: Speech.Language(code: args[4], model: URL(fileURLWithPath: args[2]))) {
            print((try? $0.get()) ?? "\($0)")
            exit(0)
        }
        dispatchMain()
    }
}
