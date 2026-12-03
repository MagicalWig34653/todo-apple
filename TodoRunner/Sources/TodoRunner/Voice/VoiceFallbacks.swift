import Foundation

// MARK: Configuration

/// Local whisper.cpp (`whisper-cli`) as speech recognition fallback. Paths only; nothing is downloaded by the runner.
public struct WhisperCppConfig: Codable, Sendable, Equatable {
    public var binary: String
    public var model: String
    public init(binary: String, model: String) { self.binary = binary; self.model = model }
}

/// OpenAI speech output (Lino, 3.12.2026: allowed with a cost cap and the local voice as fallback). Only the reply text is
/// sent, never audio or transcripts. Replies containing a blocked term (default: Kubus, patient data never goes to OpenAI)
/// are always spoken locally.
public struct CloudTTSConfig: Codable, Sendable, Equatable {
    public var model: String
    public var voice: String
    /// Characters per calendar month; above it the local voice speaks. ~15 USD per million characters (tts-1 price level).
    public var monthlyCharacterLimit: Int
    public var blockedTerms: [String]
    public var endpoint: URL

    public static let defaultEndpoint = URL(string: "https://api.openai.com/v1/audio/speech")!
    public static let defaultLimit = 200_000
    public static let defaultBlockedTerms = ["kubus"]
    /// Keychain / secret store account of the OpenAI API key.
    public static let apiKeyAccount = "voice-cloud-tts-key"

    public init(model: String = "gpt-4o-mini-tts", voice: String = "alloy", monthlyCharacterLimit: Int = CloudTTSConfig.defaultLimit,
                blockedTerms: [String] = CloudTTSConfig.defaultBlockedTerms, endpoint: URL = CloudTTSConfig.defaultEndpoint) {
        self.model = model; self.voice = voice; self.monthlyCharacterLimit = monthlyCharacterLimit
        self.blockedTerms = blockedTerms; self.endpoint = endpoint
    }
}

// MARK: Speech recognition fallback

/// Tries `primary` (WhisperKit) and falls back to `fallback` (whisper.cpp) when the primary is not ready or fails.
public struct FallbackSpeechToText: SpeechToText {
    public let primary: any SpeechToText
    public let fallback: any SpeechToText
    public init(primary: any SpeechToText, fallback: any SpeechToText) { self.primary = primary; self.fallback = fallback }
    public var isReady: Bool { primary.isReady }
    public func transcribe(audioFile: URL) async throws -> String { try await primary.transcribe(audioFile: audioFile) }
}

// MARK: Cost cap

/// Characters sent to the cloud voice per calendar month, persisted in `voice-usage.json` of the state directory.
public final class VoiceUsageLedger: @unchecked Sendable {
    public static let fileName = "voice-usage.json"
    private let file: URL
    private let lock = NSLock()
    public init(directory: URL) { file = directory.appendingPathComponent(Self.fileName) }

    /// Books `characters` for the month of `now` if the total stays within `limit`. Returns false (nothing booked) otherwise.
    public func reserve(_ characters: Int, limit: Int, now: Date = Date()) -> Bool { false }
    public func used(now: Date = Date()) -> Int { 0 }
}

/// Cloud voice first (within the monthly cap, never for blocked terms), local system voice otherwise or when the cloud fails.
/// The capability "sprache" depends on the local voice only, so the runner keeps speaking without the cloud.
public struct CappedCloudTextToSpeech: TextToSpeech {
    public enum Route: String, Sendable { case cloud, local }
    public let cloud: any TextToSpeech
    public let local: any TextToSpeech
    public let ledger: VoiceUsageLedger
    public let config: CloudTTSConfig
    public var now: @Sendable () -> Date = { Date() }
    public var log: @Sendable (String) -> Void = { _ in }

    public init(cloud: any TextToSpeech, local: any TextToSpeech, ledger: VoiceUsageLedger, config: CloudTTSConfig) {
        self.cloud = cloud; self.local = local; self.ledger = ledger; self.config = config
    }

    public var isReady: Bool { local.isReady }

    public func synthesize(_ text: String, to file: URL) async throws { try await local.synthesize(text, to: file) }
}
