#if os(iOS)
import AVFoundation
import TodoCore

/// Microphone and speaker of a call: PCM16, 24 kHz, mono in both directions, with echo cancellation so the
/// assistant does not hear itself.
@MainActor final class PhoneAudioEngine: PhoneAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var running = false
    /// A call of the system (CallKit): it activates and deactivates the audio session, the engine only sets it up.
    private let systemManaged: Bool

    init(systemManaged: Bool = false) { self.systemManaged = systemManaged }
    private static let playback = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!

    func start(onChunk: @escaping @Sendable (Data) -> Void) async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw PhoneFailure.microphone }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            if !systemManaged { try session.setActive(true) }
            try engine.inputNode.setVoiceProcessingEnabled(true)
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: Self.playback)
            try Self.installTap(on: engine.inputNode, onChunk: onChunk)
            try engine.start()
            player.play()
            running = true
        } catch {
            stop()
            throw PhoneFailure.microphone
        }
    }

    /// `nonisolated`: the tap runs on the audio thread and must not inherit the main actor.
    private nonisolated static func installTap(on input: AVAudioInputNode, onChunk: @escaping @Sendable (Data) -> Void) throws {
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0,
              let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24_000, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: source, to: target) else { throw PhoneFailure.microphone }
        input.installTap(onBus: 0, bufferSize: 4096, format: source) { buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 24_000 / source.sampleRate) + 16
            guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                status.pointee = pending == nil ? .noDataNow : .haveData
                defer { pending = nil }
                return pending
            }
            guard error == nil, output.frameLength > 0, let samples = output.int16ChannelData else { return }
            onChunk(Data(bytes: samples[0], count: Int(output.frameLength) * 2))
        }
    }

    func play(_ pcm: Data) {
        let frames = pcm.count / 2
        guard running, frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: Self.playback, frameCapacity: AVAudioFrameCount(frames)),
              let out = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        pcm.withUnsafeBytes { raw in
            for i in 0..<frames { out[i] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) / 32_768 }
        }
        player.scheduleBuffer(buffer, completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    var outputLatency: Duration { .seconds(AVAudioSession.sharedInstance().outputLatency) }

    func flush() {
        guard running else { return }
        player.stop()
        player.play()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        running = false
        if !systemManaged { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
#endif
