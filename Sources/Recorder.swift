import AVFoundation

/// Records the microphone as 16 kHz mono, only between start() and stop().
final class Recorder: @unchecked Sendable {
    static let rate = 16_000.0
    private static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
    var level: ((Float) -> Void)?   // how loud it is, 0 to 1, called on the audio thread
    private var engine: AVAudioEngine?
    private let lock = NSLock()
    private var samples: [Float] = []

    /// False when there is no usable microphone.
    func start() -> Bool {
        let engine = AVAudioEngine()   // a new one each time: the microphone may have changed
        let input = engine.inputNode.outputFormat(forBus: 0)
        guard input.sampleRate > 0, input.channelCount > 0,
              let converter = AVAudioConverter(from: input, to: Self.format) else { return false }
        lock.withLock { samples = [] }
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: input) { [weak self] buffer, _ in
            self?.add(buffer, converter)
        }
        do { try engine.start() } catch {
            engine.inputNode.removeTap(onBus: 0)
            return false
        }
        self.engine = engine
        return true
    }

    func stop() -> [Float] {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        return lock.withLock {
            defer { samples = [] }
            return samples
        }
    }

    private func add(_ buffer: AVAudioPCMBuffer, _ converter: AVAudioConverter) {
        let room = AVAudioFrameCount(Double(buffer.frameLength) * Self.rate / buffer.format.sampleRate) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: room) else { return }
        var given = false
        converter.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        guard let data = out.floatChannelData?[0] else { return }
        let sound = UnsafeBufferPointer(start: data, count: Int(out.frameLength))
        lock.withLock { samples += sound }
        let power = sound.reduce(0) { $0 + $1 * $1 } / Float(max(1, sound.count))
        level?(min(1, max(0, (10 * log10(power + 1e-9) + 55) / 40)))   // -55 dB is a quiet room, -15 dB a close voice
    }
}
