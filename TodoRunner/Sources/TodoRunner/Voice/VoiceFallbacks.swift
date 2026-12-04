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
    public var isReady: Bool { primary.isReady || fallback.isReady }
    public var notReadyReason: String { primary.notReadyReason }
    public func transcribe(audioFile: URL) async throws -> String {
        guard primary.isReady else { return try await fallback.transcribe(audioFile: audioFile) }
        do { return try await primary.transcribe(audioFile: audioFile) } catch {
            guard fallback.isReady, !Task.isCancelled else { throw error }
            return try await fallback.transcribe(audioFile: audioFile)
        }
    }
}

// MARK: Cost cap

/// Characters sent to the cloud voice per calendar month, persisted in `voice-usage.json` of the state directory.
public final class VoiceUsageLedger: @unchecked Sendable {
    public static let fileName = "voice-usage.json"
    private let file: URL
    private let lock = NSLock()
    public init(directory: URL) { file = directory.appendingPathComponent(Self.fileName) }

    /// Books `characters` for the month of `now` if the total stays within `limit`. Returns false (nothing booked) otherwise.
    public func reserve(_ characters: Int, limit: Int, now: Date = Date()) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let month = Self.month(now)
        let used = load(month)
        guard characters >= 0, used + characters <= limit else { return false }
        let data = try? JSONEncoder().encode(Usage(month: month, characters: used + characters))
        // Fail closed: if the booking cannot be stored, the cloud is not used.
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        guard let data, (try? data.write(to: file, options: .atomic)) != nil else { return false }
        return true
    }

    /// Gives back characters of a cloud call that delivered no audio (it is not billed).
    public func release(_ characters: Int, now: Date = Date()) {
        lock.lock(); defer { lock.unlock() }
        let month = Self.month(now)
        let left = max(0, load(month) - max(0, characters))
        if let data = try? JSONEncoder().encode(Usage(month: month, characters: left)) { try? data.write(to: file, options: .atomic) }
    }

    public func used(now: Date = Date()) -> Int {
        lock.lock(); defer { lock.unlock() }
        return load(Self.month(now))
    }

    private struct Usage: Codable { var month: String; var characters: Int }

    private func load(_ month: String) -> Int {
        guard let data = try? Data(contentsOf: file), let usage = try? JSONDecoder().decode(Usage.self, from: data),
              usage.month == month else { return 0 }
        return usage.characters
    }

    private static func month(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "Europe/Berlin")!, from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }
}

/// Cloud voice first (within the monthly cap, never for blocked terms), local system voice otherwise or when the cloud fails.
/// The capability "sprache" depends on the local voice only, so the runner keeps speaking without the cloud.
public struct CappedCloudTextToSpeech: TextToSpeech {
    public let cloud: any TextToSpeech
    /// System voice, or the external voice with the system voice behind it.
    public var local: any TextToSpeech
    public let ledger: VoiceUsageLedger
    public let config: CloudTTSConfig
    public var now: @Sendable () -> Date = { Date() }
    public var log: @Sendable (String) -> Void = { _ in }

    public init(cloud: any TextToSpeech, local: any TextToSpeech, ledger: VoiceUsageLedger, config: CloudTTSConfig) {
        self.cloud = cloud; self.local = local; self.ledger = ledger; self.config = config
    }

    public var isReady: Bool { local.isReady }
    public func refreshReadiness() async { await local.refreshReadiness() }

    /// Whether `text` may go to the cloud at all (blocked terms, case and diacritics ignored).
    public func allowsCloud(_ text: String) -> Bool {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return !config.blockedTerms.contains { !$0.isEmpty && folded.contains($0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)) }
    }

    /// Without the server's verdict the reply is spoken locally (fail closed).
    public func synthesize(_ text: String, to file: URL) async throws { try await speak(text, to: file, allowCloud: false) }

    /// `allowCloud` is the server's verdict for this reply (`cloudVoice`, contracts/voice.yaml 1.4.0): it knows which projects
    /// a status answer talks about (Kubus and configured local-only projects never go to OpenAI, review f-034eb903 B1).
    /// The blocked terms stay as a second check on the runner.
    public func speak(_ text: String, to file: URL, allowCloud: Bool) async throws {
        let characters = text.count
        if !allowCloud {
            log("Sprachausgabe: lokale Stimme (Server: nicht für OpenAI)")
        } else if cloud.isReady, allowsCloud(text), ledger.reserve(characters, limit: config.monthlyCharacterLimit, now: now()) {
            do {
                try await cloud.synthesize(text, to: file)
                log("Sprachausgabe: OpenAI")
                return
            } catch {
                try? FileManager.default.removeItem(at: file)
                // Only audio that came back is paid; an over-long answer was delivered (and billed) before it was refused.
                if (error as? VoiceEngineError) != .replyTooLong { ledger.release(characters, now: now()) }
                if Task.isCancelled { throw error }
                log("Sprachausgabe OpenAI fehlgeschlagen (\(type(of: error))), lokale Stimme")
            }
        } else {
            log("Sprachausgabe: lokale Stimme")
        }
        try await local.synthesize(text, to: file)
    }
}
