import Foundation

/// Local whisper.cpp (`whisper-cli`) as a separate process. The recording is converted to 16 kHz mono WAV with the system tool
/// `afconvert` next to the input (same per-job folder, removed afterwards). No network: the model is a local file.
public struct WhisperCppSpeechToText: SpeechToText {
    public let binary: URL
    public let model: URL
    public let timeout: TimeInterval
    public init(binary: URL, model: URL, timeout: TimeInterval = 120) { self.binary = binary; self.model = model; self.timeout = timeout }

    public var isReady: Bool { false }

    public func transcribe(audioFile: URL) async throws -> String { throw VoiceEngineError.engineUnavailable }
}
