import Foundation

// MARK: Configuration

/// Local whisper.cpp (`whisper-cli`) as speech recognition fallback. Paths only; nothing is downloaded by the runner.
public struct WhisperCppConfig: Codable, Sendable, Equatable {
    public var binary: String
    public var model: String
    public init(binary: String, model: String) { self.binary = binary; self.model = model }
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
