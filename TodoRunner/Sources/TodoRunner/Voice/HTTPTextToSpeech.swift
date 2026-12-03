import Foundation
import AVFoundation

/// External speech output on this Mac (ADR 0030 point 7: an optional engine with better voices behind the same adapter).
/// It counts as a local voice: it must bind to 127.0.0.1, require a key and work offline itself.
public struct ExternalTTSConfig: Codable, Sendable, Equatable {
    /// Base URL on this Mac; the adapter calls `<endpoint>/v1/audio/speech`. Only loopback hosts are accepted.
    public var endpoint: URL
    /// `model` field of the request (the engine decides what it means).
    public var model: String
    /// `voice` field of the request, e.g. a German voice of the engine.
    public var voice: String

    public static let defaultModel = "tts-1"
    public static let defaultVoice = "alloy"
    /// Keychain / secret store account of the engine's API key.
    public static let apiKeyAccount = "voice-tts-engine-key"

    public init(endpoint: URL, model: String = ExternalTTSConfig.defaultModel, voice: String = ExternalTTSConfig.defaultVoice) {
        self.endpoint = endpoint; self.model = model; self.voice = voice
    }
}

/// Speech output with the OpenAI-compatible speech API on this Mac (the "einfaches TTS-JSON" of ADR 0030): `POST
/// /v1/audio/speech` with `{"model", "input", "voice", "response_format": "wav"}` and `Authorization: Bearer <key>`; the WAV
/// answer is re-encoded locally to M4A within the server limits. No engine-specific code (VoiceStudio and others are only
/// candidates; none was tested with this adapter).
public struct HTTPTextToSpeech: TextToSpeech {
    public let config: ExternalTTSConfig
    private let apiKey: String
    private let session: URLSession

    public init(config: ExternalTTSConfig, apiKey: String, session: URLSession = .shared) throws {
        try LoopbackGuard.validate(config.endpoint)
        self.config = config; self.apiKey = apiKey; self.session = session
    }

    public var isReady: Bool { !apiKey.isEmpty }

    public func synthesize(_ text: String, to file: URL) async throws {
        var request = URLRequest(url: config.endpoint.appending(path: "v1/audio/speech"), timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["model": config.model, "voice": config.voice, "input": text, "response_format": "wav"])
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw VoiceEngineError.synthesisFailed("http \(status)") }
        guard !data.isEmpty else { throw VoiceEngineError.emptyResult }

        let wav = file.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: wav) }
        do {
            try data.write(to: wav)
            guard let input = try? AVAudioFile(forReading: wav), input.length > 0 else { throw VoiceEngineError.synthesisFailed("no audio") }
            guard Double(input.length) / input.fileFormat.sampleRate <= VoiceLimits.maxSeconds else { throw VoiceEngineError.replyTooLong }
            try Self.encodeM4A(from: input, to: file)
            let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
            guard size <= VoiceLimits.maxBytes else { throw VoiceEngineError.replyTooLong }
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }

    /// AAC in an M4A container (as the app records), mono at the source rate.
    static func encodeM4A(from input: AVAudioFile, to file: URL) throws {
        let format = input.processingFormat
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: format.sampleRate,
                                       AVNumberOfChannelsKey: format.channelCount, AVEncoderBitRateKey: 48_000]
        let output = try AVAudioFile(forWriting: file, settings: settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { throw VoiceEngineError.synthesisFailed("format") }
        while input.framePosition < input.length {
            try input.read(into: buffer)
            if buffer.frameLength == 0 { break }
            try output.write(from: buffer)
        }
    }
}

/// Tries the external voice first and the system voice when it is not ready or fails. Ready while either voice is.
public struct FallbackTextToSpeech: TextToSpeech {
    public let primary: any TextToSpeech
    public let fallback: any TextToSpeech
    public var log: @Sendable (String) -> Void = { _ in }

    public init(primary: any TextToSpeech, fallback: any TextToSpeech) { self.primary = primary; self.fallback = fallback }

    public var isReady: Bool { primary.isReady || fallback.isReady }

    public func synthesize(_ text: String, to file: URL) async throws {
        if primary.isReady {
            do {
                try await primary.synthesize(text, to: file)
                log("Sprachausgabe: externe Stimme")
                return
            } catch {
                try? FileManager.default.removeItem(at: file)
                if Task.isCancelled || !fallback.isReady { throw error }
                log("Sprachausgabe externe Stimme fehlgeschlagen (\(type(of: error))), Systemstimme")
            }
        } else {
            log("Sprachausgabe: externe Stimme nicht bereit, Systemstimme")
        }
        try await fallback.synthesize(text, to: file)
    }
}
