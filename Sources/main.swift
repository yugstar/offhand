import AppKit
import AVFoundation

// Earshot --file speech.wav [en|hi]   prints the text of a sound file and quits (used by test.sh)
if let at = CommandLine.arguments.firstIndex(of: "--file"), CommandLine.arguments.count > at + 1 {
    let code = CommandLine.arguments.count > at + 2 ? CommandLine.arguments[at + 2] : "en"
    guard let language = Speech.languages.first(where: { $0.code == code }),
          let file = try? AVAudioFile(forReading: URL(fileURLWithPath: CommandLine.arguments[at + 1]), commonFormat: .pcmFormatFloat32, interleaved: false),
          file.processingFormat.sampleRate == Recorder.rate, file.processingFormat.channelCount == 1,
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
          (try? file.read(into: buffer)) != nil else {
        print("usage: Earshot --file <16 kHz mono sound file> [en|hi]")
        exit(2)
    }
    let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    let speech = Speech(folder: Bundle.main.resourceURL!.appendingPathComponent("models"))
    speech.text(from: samples, in: language) { result in
        switch result {
        case .success(let text): print(text); exit(0)
        case .failure(let failure): print(failure.message); exit(1)
        }
    }
    dispatchMain()
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    let app = App()
    app.start()
    withExtendedLifetime(app) { application.run() }
}
