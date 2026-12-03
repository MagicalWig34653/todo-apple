import Foundation
import AVFoundation

/// OpenAI speech output (`POST /v1/audio/speech`, raw 24 kHz PCM) re-encoded locally to M4A. Receives the reply text only.
/// Use it only behind `CappedCloudTextToSpeech` (cost cap, blocked terms, local fallback).
public struct OpenAITextToSpeech: TextToSpeech {
    public let config: CloudTTSConfig
    private let apiKey: String
    private let session: URLSession

    public init(config: CloudTTSConfig, apiKey: String, session: URLSession = .shared) {
        self.config = config; self.apiKey = apiKey; self.session = session
    }

    public var isReady: Bool { !apiKey.isEmpty }

    /// `response_format: pcm` is 24 kHz, 16-bit signed little-endian, mono.
    static let sampleRate: Double = 24_000

    public func synthesize(_ text: String, to file: URL) async throws {
        var request = URLRequest(url: config.endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["model": config.model, "voice": config.voice, "input": text, "response_format": "pcm"])
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw VoiceEngineError.synthesisFailed("http \(status)") }
        let frames = data.count / 2
        guard frames > 0 else { throw VoiceEngineError.emptyResult }
        guard Double(frames) / Self.sampleRate <= VoiceLimits.maxSeconds else { throw VoiceEngineError.replyTooLong }
        do {
            try Self.writeM4A(pcm16: data, frames: frames, to: file)
            let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
            guard size <= VoiceLimits.maxBytes else { throw VoiceEngineError.replyTooLong }
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }

    /// AAC in an M4A container, the format the app records and the server accepts as `audio/mp4`.
    static func writeM4A(pcm16 data: Data, frames: Int, to file: URL) throws {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else {
            throw VoiceEngineError.synthesisFailed("format")
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        data.withUnsafeBytes { raw in
            for i in 0..<frames { buffer.int16ChannelData![0][i] = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)) }
        }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
                                       AVEncoderBitRateKey: 48_000]
        let out = try AVAudioFile(forWriting: file, settings: settings, commonFormat: .pcmFormatInt16, interleaved: true)
        try out.write(from: buffer)
    }
}
