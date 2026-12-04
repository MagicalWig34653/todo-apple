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
    /// OpenAI's voice name; local engines name their own voices (their voice list), set with `--voice`.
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
/// Ready only while the engine answers and has accepted the key with a real reply (a probe in `refreshReadiness` or the last
/// reply): a stored key alone is no voice, and neither is an engine that answers GET but refuses the key (review f-034eb903 R5 B2).
public struct HTTPTextToSpeech: TextToSpeech {
    public let config: ExternalTTSConfig
    private let apiKey: String
    private let session: URLSession
    /// Session of the readiness checks; with `.shared` one with a resource timeout, so a trickling engine cannot hold the
    /// heartbeat (R5 N2).
    private let checkSession: URLSession
    private let state = EngineState()

    public init(config: ExternalTTSConfig, apiKey: String, session: URLSession = .shared) throws {
        try LoopbackGuard.validate(config.endpoint)
        self.config = config; self.apiKey = apiKey; self.session = session
        self.checkSession = session === URLSession.shared ? Self.checks : session
    }

    static let checks: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 2
        configuration.timeoutIntervalForResource = probeSeconds
        return URLSession(configuration: configuration)
    }()
    /// Upper bound of a probe reply (an engine may load its model on the first request).
    static let probeSeconds: TimeInterval = 15

    public var isConfigured: Bool { !apiKey.isEmpty }
    public var isReady: Bool { isConfigured && state.answers && state.keyAccepted }
    /// The engine answered its last check or reply (it listens), whether or not it accepted the key.
    public var answers: Bool { state.answers }
    /// HTTP status (401 or 403) with which the engine refused the key on the last probe or reply; nil otherwise.
    public var refusedKeyStatus: Int? { state.refused }

    /// Until the engine has accepted the key once, a short probe reply checks it (a GET answers without the key) and is
    /// deleted right away; after that any HTTP answer within 2 s counts: the engine listens.
    public func refreshReadiness() async {
        guard isConfigured else { state.answers = false; return }
        guard state.keyAccepted else {
            let probe = FileManager.default.temporaryDirectory.appendingPathComponent(".voice-probe-\(UUID().uuidString).m4a")
            defer { try? FileManager.default.removeItem(at: probe) }
            try? await synthesize("Test.", to: probe, session: checkSession, timeout: Self.probeSeconds)
            return
        }
        var request = URLRequest(url: config.endpoint, timeoutInterval: 2)
        request.httpMethod = "GET"
        state.answers = (try? await checkSession.data(for: request))?.1 is HTTPURLResponse
    }

    public func synthesize(_ text: String, to file: URL) async throws {
        try await synthesize(text, to: file, session: session, timeout: 120)
    }

    private func synthesize(_ text: String, to file: URL, session: URLSession, timeout: TimeInterval) async throws {
        guard isConfigured else { throw VoiceEngineError.engineUnavailable }
        var request = URLRequest(url: config.endpoint.appending(path: "v1/audio/speech"), timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["model": config.model, "voice": config.voice, "input": text, "response_format": "wav"])
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch { state.answers = false; throw error }
        state.answers = true
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { state.refuse(status); throw VoiceEngineError.keyRejected }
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
        state.accept()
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

/// What the last check or reply found, shared by the copies of a voice.
final class EngineState: @unchecked Sendable {
    private let lock = NSLock()
    private var _answers = false, _accepted = false, _refused: Int?
    var answers: Bool {
        get { lock.withLock { _answers } }
        set { lock.withLock { _answers = newValue } }
    }
    var keyAccepted: Bool { lock.withLock { _accepted } }
    var refused: Int? { lock.withLock { _refused } }
    func accept() { lock.withLock { _accepted = true; _refused = nil } }
    func refuse(_ status: Int) { lock.withLock { _accepted = false; _refused = status } }
}

/// Tries the external voice first (whenever it is set up, so a restarted engine is used again) and the system voice when it
/// fails. Ready while either voice really is: the external one only after its engine answered.
public struct FallbackTextToSpeech: TextToSpeech {
    public let primary: any TextToSpeech
    public let fallback: any TextToSpeech
    public var log: @Sendable (String) -> Void = { _ in }

    public init(primary: any TextToSpeech, fallback: any TextToSpeech) { self.primary = primary; self.fallback = fallback }

    public var isReady: Bool { primary.isReady || fallback.isReady }

    public func refreshReadiness() async {
        await primary.refreshReadiness()
        await fallback.refreshReadiness()
    }

    public func synthesize(_ text: String, to file: URL) async throws {
        if primary.isConfigured {
            do {
                try await primary.synthesize(text, to: file)
                log("Sprachausgabe: externe Stimme")
                return
            } catch {
                try? FileManager.default.removeItem(at: file)
                if Task.isCancelled || !fallback.isReady { throw error }
                if error as? VoiceEngineError == .keyRejected {
                    log("Sprachausgabe externe Stimme: Schlüssel abgelehnt, Systemstimme")
                } else {
                    log("Sprachausgabe externe Stimme fehlgeschlagen (\(type(of: error))), Systemstimme")
                }
            }
        } else {
            log("Sprachausgabe: externe Stimme nicht bereit, Systemstimme")
        }
        try await fallback.synthesize(text, to: file)
    }
}
