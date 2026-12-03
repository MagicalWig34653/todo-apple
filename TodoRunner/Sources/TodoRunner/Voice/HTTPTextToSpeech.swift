import Foundation

/// External speech output on this Mac (placeholder, review f-034eb903 R2 B1).
public struct ExternalTTSConfig: Codable, Sendable, Equatable {
    public var endpoint: URL
    public var model: String
    public var voice: String
    public static let apiKeyAccount = "voice-tts-engine-key"
    public init(endpoint: URL, model: String = "tts-1", voice: String = "alloy") {
        self.endpoint = endpoint; self.model = model; self.voice = voice
    }
}

public struct HTTPTextToSpeech: TextToSpeech {
    public let config: ExternalTTSConfig
    public init(config: ExternalTTSConfig, apiKey: String, session: URLSession = .shared) throws { self.config = config }
    public var isReady: Bool { false }
    public func synthesize(_ text: String, to file: URL) async throws { throw VoiceEngineError.engineUnavailable }
}

public struct FallbackTextToSpeech: TextToSpeech {
    public let primary: any TextToSpeech
    public let fallback: any TextToSpeech
    public var log: @Sendable (String) -> Void = { _ in }
    public init(primary: any TextToSpeech, fallback: any TextToSpeech) { self.primary = primary; self.fallback = fallback }
    public var isReady: Bool { fallback.isReady }
    public func synthesize(_ text: String, to file: URL) async throws { try await fallback.synthesize(text, to: file) }
}
