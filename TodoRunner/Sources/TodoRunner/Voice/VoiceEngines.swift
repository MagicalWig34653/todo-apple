import Foundation

/// Local speech recognition. Implementations must not use the network while transcribing; model downloads are a separate,
/// explicit setup step (`todo-runner voice-setup`).
public protocol SpeechToText: Sendable {
    /// The model is installed locally and loadable. The runner reports the capability only while this holds.
    var isReady: Bool { get }
    /// German transcript of an audio file (M4A or WAV).
    func transcribe(audioFile: URL) async throws -> String
    /// What `voice-status` shows while the engine is not ready (German, with the fix).
    var notReadyReason: String { get }
}

extension SpeechToText {
    public var notReadyReason: String { "Modell fehlt (`todo-runner voice-setup`)" }
}

/// Local speech synthesis into an audio file.
public protocol TextToSpeech: Sendable {
    /// A usable German voice exists.
    var isReady: Bool { get }
    /// Writes M4A or WAV of at most `VoiceLimits.maxSeconds` and `VoiceLimits.maxBytes`. The file extension of `file` selects the container.
    func synthesize(_ text: String, to file: URL) async throws
    /// Speech output of one reply. `allowCloud` is the server's verdict for this reply (`cloudVoice`); local voices ignore it.
    func speak(_ text: String, to file: URL, allowCloud: Bool) async throws
    /// Set up (e.g. its key is stored), even while the last check found the engine down: a fallback still tries it first.
    var isConfigured: Bool { get }
    /// Re-checks what `isReady` depends on outside this process (an engine on this Mac). Called before every capability
    /// report and by `voice-status`.
    func refreshReadiness() async
}

extension TextToSpeech {
    public func speak(_ text: String, to file: URL, allowCloud: Bool) async throws { try await synthesize(text, to: file) }
    public var isConfigured: Bool { isReady }
    public func refreshReadiness() async {}
}

/// Server-side limits for reply audio (contracts/voice.yaml): 120 s and 5 MiB.
public enum VoiceLimits {
    public static let maxSeconds: TimeInterval = 120
    public static let maxBytes = 5 * 1024 * 1024
    public static let maxTextCharacters = 4000
}

public enum VoiceEngineError: Error, Equatable {
    case notLoopback(String)
    case engineUnavailable
    case emptyResult
    case replyTooLong
    case synthesisFailed(String)
    case processFailed(String)
    /// The engine refused the key (HTTP 401/403).
    case keyRejected
}

/// Selectable engine. `whisperKit` is the default (in-process, Core ML); `http` talks to an engine on this Mac with the
/// OpenAI-compatible transcription API (optional, installed by the user, never bundled).
public struct VoiceConfig: Codable, Sendable, Equatable {
    public enum Engine: String, Codable, Sendable { case whisperKit = "whisperkit", http }
    public var engine: Engine
    /// WhisperKit model variant (folder name in argmaxinc/whisperkit-coreml); for `http` the `model` field of the request.
    public var model: String
    /// Local model directory (set by `voice-setup`). Never inside the repository.
    public var modelFolder: String?
    /// `http` engine: base URL on this Mac. Only loopback hosts are accepted.
    public var endpoint: URL?
    /// Optional local whisper.cpp fallback for speech recognition (used when the primary engine is not ready or fails).
    public var whisperCpp: WhisperCppConfig?
    /// Optional OpenAI speech output with a monthly cap; the local system voice stays the fallback. Off unless set.
    public var cloudTTS: CloudTTSConfig?
    /// Optional external speech output on this Mac (better voice); the system voice stays the fallback. Off unless set.
    public var externalTTS: ExternalTTSConfig?

    public static let defaultModel = "openai_whisper-large-v3-v20240930_turbo_632MB"
    public static let fileName = "voice.json"
    /// Keychain / secret store account of the API key for an external engine.
    public static let apiKeyAccount = "voice-engine-key"

    public init(engine: Engine = .whisperKit, model: String = VoiceConfig.defaultModel, modelFolder: String? = nil, endpoint: URL? = nil) {
        self.engine = engine; self.model = model; self.modelFolder = modelFolder; self.endpoint = endpoint
    }

    public static func exists(in directory: URL) -> Bool { FileManager.default.fileExists(atPath: directory.appendingPathComponent(fileName).path) }

    public static func load(from directory: URL) throws -> VoiceConfig {
        try JSONDecoder().decode(VoiceConfig.self, from: Data(contentsOf: directory.appendingPathComponent(fileName)))
    }

    public func save(to directory: URL) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try encoder.encode(self).write(to: directory.appendingPathComponent(Self.fileName), options: .atomic)
    }

    /// Default model storage: below the state directory, outside any repository.
    public static func modelBase(in directory: URL) -> URL { directory.appendingPathComponent("voice-models", isDirectory: true) }
}

/// Only engines on this Mac are acceptable: audio must not leave the machine except to the user's own server.
public enum LoopbackGuard {
    public static func validate(_ url: URL) throws {
        guard let host = url.host?.lowercased(), ["127.0.0.1", "::1", "localhost"].contains(host) else {
            throw VoiceEngineError.notLoopback(url.host ?? "")
        }
    }
}

/// External speech-to-text engine on this Mac with the OpenAI-compatible transcription API (`POST /v1/audio/transcriptions`).
/// ADR 0030 lists VoiceStudio as one engine that documents this API; it was not tested with this adapter. Request: multipart
/// upload of the recording with `model`, `language=de` and `response_format=json`, `Authorization: Bearer <API key>`;
/// response `{"text": "..."}`. The engine must bind to 127.0.0.1 and require the key; other hosts are refused.
public struct HTTPSpeechToText: SpeechToText {
    public static let defaultModel = "whisper-1"
    public let endpoint: URL
    public let model: String
    private let apiKey: String
    private let session: URLSession

    public init(endpoint: URL, apiKey: String, model: String = HTTPSpeechToText.defaultModel, session: URLSession = .shared) throws {
        try LoopbackGuard.validate(endpoint)
        self.endpoint = endpoint; self.apiKey = apiKey; self.model = model; self.session = session
    }

    public var isReady: Bool { !apiKey.isEmpty }
    public var notReadyReason: String { "API-Key der Engine fehlt (`todo-runner voice-setup --http`)" }

    public func transcribe(audioFile: URL) async throws -> String {
        let boundary = "todo-runner-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        let wav = audioFile.pathExtension.lowercased() == "wav"
        body.append(Data(("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(audioFile.lastPathComponent)\"\r\n"
                          + "Content-Type: \(wav ? "audio/wav" : "audio/mp4")\r\n\r\n").utf8))
        body.append(try Data(contentsOf: audioFile))
        body.append(Data("\r\n".utf8))
        field("model", model)
        field("language", "de")
        field("response_format", "json")
        body.append(Data("--\(boundary)--\r\n".utf8))

        var request = URLRequest(url: endpoint.appending(path: "v1/audio/transcriptions"), timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.upload(for: request, from: body)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let text = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["text"] as? String else {
            throw VoiceEngineError.engineUnavailable
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
