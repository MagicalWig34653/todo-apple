import Foundation
import WhisperKit
import TodoRunner

public enum WhisperSetupError: Error, Equatable { case modelMissing(String) }

/// Local German speech recognition with WhisperKit. The model folder is a local path; nothing is downloaded when audio is processed.
public actor WhisperKitSpeechToText: SpeechToText {
    public let modelFolder: URL
    private var pipeline: WhisperKit?

    public init(modelFolder: URL) { self.modelFolder = modelFolder }

    /// Model files are present (CoreML bundles for mel, encoder, decoder and the tokenizer).
    public nonisolated var isReady: Bool { Self.isModelFolder(modelFolder) }

    /// A folder from before the tokenizer fix has the model but no tokenizer (review f-034eb903 R2 N3).
    public nonisolated var notReadyReason: String {
        Self.hasBundles(modelFolder) && !Self.hasTokenizer(modelFolder)
            ? "Tokenizer fehlt im Modellordner (`todo-runner voice-setup` erneut ausführen)"
            : "Modell fehlt (`todo-runner voice-setup`)"
    }

    /// The tokenizer lives in the model folder (`<model>/models/openai/whisper-*/tokenizer.json`, fetched by `voice-setup`).
    /// Without `tokenizerFolder` WhisperKit reads ~/Documents/huggingface (iCloud may evict it; the read then waits for a
    /// download) or fetches from huggingface.co while processing audio.
    public static func config(modelFolder: URL) -> WhisperKitConfig {
        WhisperKitConfig(modelFolder: modelFolder.path, tokenizerFolder: modelFolder, verbose: false, logLevel: .none,
                         prewarm: false, load: true, download: false)
    }

    public static func isModelFolder(_ folder: URL) -> Bool { hasBundles(folder) && hasTokenizer(folder) }

    static func hasBundles(_ folder: URL) -> Bool {
        ["MelSpectrogram.mlmodelc", "AudioEncoder.mlmodelc", "TextDecoder.mlmodelc"].allSatisfy {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
        }
    }

    static func hasTokenizer(_ folder: URL) -> Bool {
        let fm = FileManager.default
        if fm.fileExists(atPath: folder.appendingPathComponent("tokenizer.json").path) { return true }
        let repos = folder.appendingPathComponent("models/openai", isDirectory: true)
        let names = (try? fm.contentsOfDirectory(atPath: repos.path)) ?? []
        return names.contains { fm.fileExists(atPath: repos.appendingPathComponent($0).appendingPathComponent("tokenizer.json").path) }
    }

    public func transcribe(audioFile: URL) async throws -> String {
        guard Self.isModelFolder(modelFolder) else { throw WhisperSetupError.modelMissing(modelFolder.path) }
        if pipeline == nil {
            // download: false, a fixed modelFolder and the tokenizer from the same folder: loading never touches the network.
            pipeline = try await WhisperKit(Self.config(modelFolder: modelFolder))
        }
        guard let pipeline else { throw WhisperSetupError.modelMissing(modelFolder.path) }
        var options = DecodingOptions()
        options.language = "de"
        options.task = .transcribe
        options.detectLanguage = false
        let results = try await pipeline.transcribe(audioPath: audioFile.path, decodeOptions: options)
        return results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Explicit one-time download of model and tokenizer into `base` (the only network access of the speech stack). Loading
    /// the model once fetches its tokenizer into the model folder and compiles it for this Mac. Returns the local model folder.
    public static func download(model: String, base: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> URL {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let folder = try await WhisperKit.download(variant: model, downloadBase: base, progressCallback: { p in progress?(p.fractionCompleted) })
        _ = try await WhisperKit(config(modelFolder: folder))
        guard isModelFolder(folder) else { throw WhisperSetupError.modelMissing(folder.path) }
        return folder
    }
}
