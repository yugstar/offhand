import AVFoundation

/// Records the microphone as 16 kHz mono, only between start() and stop().
final class Recorder: @unchecked Sendable {
    static let rate = 16_000.0
    private static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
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
        lock.withLock { samples += UnsafeBufferPointer(start: data, count: Int(out.frameLength)) }
    }
}
