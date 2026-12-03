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

    public func synthesize(_ text: String, to file: URL) async throws { throw VoiceEngineError.engineUnavailable }
}
