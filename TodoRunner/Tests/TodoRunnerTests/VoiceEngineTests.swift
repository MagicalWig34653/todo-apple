import Foundation
import Testing
import AVFoundation
@testable import TodoRunner
import TodoRunnerWhisper
import WhisperKit

/// Real local engines: AVSpeechSynthesizer (system voice). Skipped where no German voice is installed.
@Suite(.serialized) struct VoiceEngineTests {
    let tts = AVSpeechTextToSpeech()
    func temp(_ name: String) -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tts-\(UUID().uuidString)-\(name)").resolvingSymlinksInPath()
    }

    @Test(.enabled(if: AVSpeechTextToSpeech().isReady)) func germanVoiceWritesPlayableM4AWithinServerLimits() async throws {
        let file = temp("reply.m4a"); defer { try? FileManager.default.removeItem(at: file) }
        try await tts.synthesize("Verstanden, ich habe es an das Brain weitergegeben.", to: file)
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        #expect(size > 1000 && size <= VoiceLimits.maxBytes)
        let head = try Data(contentsOf: file).prefix(12)
        #expect(head.dropFirst(4).prefix(4) == Data("ftyp".utf8), "M4A container")
        let audio = try AVAudioFile(forReading: file)
        let seconds = Double(audio.length) / audio.processingFormat.sampleRate
        #expect(seconds > 1 && seconds <= VoiceLimits.maxSeconds)
    }

    @Test(.enabled(if: AVSpeechTextToSpeech().isReady)) func wavOutputIsSelectedByExtension() async throws {
        let file = temp("reply.wav"); defer { try? FileManager.default.removeItem(at: file) }
        try await tts.synthesize("Kurz.", to: file)
        #expect(try Data(contentsOf: file).prefix(4) == Data("RIFF".utf8))
    }

    /// Regression (CI 03.12.2026): the deadline task fires `finish(timeout)` when it is cancelled after a finished synthesis;
    /// a late error must not turn the finished session into a failure.
    @Test func lateErrorAfterFinishDoesNotFailTheSession() {
        let session = AVSpeechTextToSpeech.Session()
        session.finish()
        session.finish(VoiceEngineError.synthesisFailed("timeout"))
        #expect(session.close().failure == nil)
    }

    /// Review f-034eb903 B2: the longest text the worker speaks fits the server's 120 s limit with the real system voice.
    @Test(.enabled(if: AVSpeechTextToSpeech().isReady)) func longestSpokenReplyFitsTheAudioLimit() async throws {
        let file = temp("longest.m4a"); defer { try? FileManager.default.removeItem(at: file) }
        let spoken = VoiceWorker.spokenText(VoiceWorkerTests.longReply(4000))
        #expect(spoken.count > VoiceWorker.maxSpokenCharacters - 100)
        try await tts.synthesize(spoken, to: file)
        let audio = try AVAudioFile(forReading: file)
        let seconds = Double(audio.length) / audio.processingFormat.sampleRate
        #expect(seconds > 30 && seconds <= VoiceLimits.maxSeconds, "\(seconds) s")
        print("LONGEST-SPOKEN \(spoken.count) Zeichen, \(Int(seconds)) s")
    }

    @Test(.enabled(if: AVSpeechTextToSpeech().isReady)) func overlongReplyIsRefusedAndLeavesNoFile() async throws {
        let file = temp("long.m4a"); defer { try? FileManager.default.removeItem(at: file) }
        let text = String(repeating: "Dies ist ein sehr langer Satz, der nicht enden will. ", count: 80)
        await #expect(throws: VoiceEngineError.replyTooLong) { try await tts.synthesize(text, to: file) }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func missingVoiceMeansNotReady() {
        #expect(!AVSpeechTextToSpeech(language: "xx-XX").isReady)
    }

    @Test func whisperAdapterIsNotReadyWithoutModelAndNeverDownloads() async {
        let folder = temp("no-model")
        let stt = WhisperKitSpeechToText(modelFolder: folder)
        #expect(!stt.isReady)
        await #expect(throws: WhisperSetupError.modelMissing(folder.path)) {
            try await stt.transcribe(audioFile: URL(fileURLWithPath: "/nonexistent.m4a"))
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path), "no download attempt, no folder created")
    }

    /// Live run R1 (03.12.2026): without a tokenizer in the model folder WhisperKit fell back to ~/Documents/huggingface (iCloud
    /// can evict it, the read then blocks on a download) or to huggingface.co, while processing audio. The tokenizer belongs
    /// to the model folder that `voice-setup` fills; without it the engine is not ready and never loads anything.
    @Test func whisperAdapterNeedsTheTokenizerInTheModelFolder() async throws {
        let folder = temp("model-without-tokenizer"); defer { try? FileManager.default.removeItem(at: folder) }
        for bundle in ["MelSpectrogram.mlmodelc", "AudioEncoder.mlmodelc", "TextDecoder.mlmodelc"] {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent(bundle), withIntermediateDirectories: true)
        }
        let stt = WhisperKitSpeechToText(modelFolder: folder)
        #expect(!stt.isReady)
        await #expect(throws: WhisperSetupError.modelMissing(folder.path)) {
            try await stt.transcribe(audioFile: URL(fileURLWithPath: "/nonexistent.m4a"))
        }
        let config = WhisperKitSpeechToText.config(modelFolder: folder)
        #expect(config.tokenizerFolder == folder && config.download == false)

        let tokenizer = folder.appendingPathComponent("models/openai/whisper-large-v3", isDirectory: true)
        try FileManager.default.createDirectory(at: tokenizer, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: tokenizer.appendingPathComponent("tokenizer.json"))
        #expect(stt.isReady)
    }
}
