import Foundation
import Testing
import AVFoundation
@testable import TodoRunner
import TodoRunnerWhisper

/// Review f-034eb903 R2 B1: an external speech output on this Mac (ADR 0030 point 7, "einfaches TTS-JSON", e.g. a better
/// voice) behind the same adapter, with the system voice as fallback.

private func scratch(_ name: String) -> URL {
    URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("voice-ext-\(name)-\(UUID().uuidString)").resolvingSymlinksInPath()
}

/// 16-bit mono WAV (RIFF) with a tone, as an OpenAI-compatible speech server returns for `response_format: wav`.
func wavTone(seconds: Double, rate: Int = 22_050) -> Data {
    let pcm = pcmTone(seconds: seconds, rate: Double(rate))
    var data = Data()
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    data.append(Data("RIFF".utf8)); u32(UInt32(36 + pcm.count)); data.append(Data("WAVE".utf8))
    data.append(Data("fmt ".utf8)); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
    data.append(Data("data".utf8)); u32(UInt32(pcm.count)); data.append(pcm)
    return data
}

extension VoiceNetworkTests {
    @Test func externalVoiceUsesTheOpenAICompatibleSpeechAPIAndIsEncodedToM4A() async throws {
        let dir = scratch("http-tts"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        VoiceGuardProtocol.reset(body: wavTone(seconds: 1.5))
        let config = ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:8880")!, model: "tts-1", voice: "thorsten")
        let tts = try HTTPTextToSpeech(config: config, apiKey: "local-key", session: VoiceGuardProtocol.session)
        #expect(tts.isReady)
        let file = dir.appendingPathComponent("reply.m4a")
        try await tts.synthesize("Hallo Lino.", to: file)

        let request = try #require(VoiceGuardProtocol.requests.first)
        #expect(request.httpMethod == "POST" && request.url?.absoluteString == "http://127.0.0.1:8880/v1/audio/speech")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer local-key")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try #require(JSONSerialization.jsonObject(with: VoiceGuardProtocol.bodies[0]) as? [String: String])
        #expect(body == ["model": "tts-1", "voice": "thorsten", "input": "Hallo Lino.", "response_format": "wav"])

        let data = try Data(contentsOf: file)
        #expect(data.dropFirst(4).prefix(4) == Data("ftyp".utf8), "M4A container like the app records")
        let audio = try AVAudioFile(forReading: file)
        let seconds = Double(audio.length) / audio.processingFormat.sampleRate
        #expect(seconds > 1.3 && seconds < 1.8)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["reply.m4a"], "no intermediate WAV is left behind")

        // Remote hosts stay refused: the external voice is a local engine.
        #expect(throws: VoiceEngineError.self) {
            try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://192.168.1.5:8880")!), apiKey: "k")
        }
    }

    @Test func externalVoiceErrorsAndOverlongAudioLeaveNoFile() async throws {
        let dir = scratch("http-tts-err"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let config = ExternalTTSConfig(endpoint: URL(string: "http://localhost:8880")!)
        let file = dir.appendingPathComponent("reply.m4a")

        VoiceGuardProtocol.reset(status: 500, body: Data("boom".utf8))
        let tts = try HTTPTextToSpeech(config: config, apiKey: "k", session: VoiceGuardProtocol.session)
        await #expect(throws: VoiceEngineError.self) { try await tts.synthesize("Hallo.", to: file) }
        VoiceGuardProtocol.reset(body: Data("not audio".utf8))
        await #expect(throws: VoiceEngineError.self) { try await tts.synthesize("Hallo.", to: file) }
        VoiceGuardProtocol.reset(body: wavTone(seconds: VoiceLimits.maxSeconds + 1, rate: 8_000))
        await #expect(throws: VoiceEngineError.replyTooLong) { try await tts.synthesize("lang", to: file) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
    }
}

@Suite struct ExternalVoiceFallbackTests {
    @Test func externalVoiceSpeaksFirstAndTheSystemVoiceTakesOver() async throws {
        let dir = scratch("fallback"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let external = FakeCloudTTS(), system = FakeTTS()
        let lines = VoiceLogBox()
        var tts = FallbackTextToSpeech(primary: external, fallback: system)
        tts.log = { lines.add($0) }
        let file = dir.appendingPathComponent("reply.m4a")

        try await tts.synthesize("Erste Antwort.", to: file)
        #expect(external.texts == ["Erste Antwort."] && system.texts.isEmpty)

        external.error = VoiceEngineError.engineUnavailable
        try await tts.synthesize("Zweite Antwort.", to: file)
        #expect(system.texts == ["Zweite Antwort."], "the system voice speaks when the external engine fails")

        external.error = nil; external.ready = false
        try await tts.synthesize("Dritte Antwort.", to: file)
        #expect(external.texts == ["Erste Antwort.", "Zweite Antwort."] && system.texts.count == 2)
        #expect(tts.isReady)
        system.ready = false
        #expect(!tts.isReady)
        external.ready = true
        #expect(tts.isReady)
        #expect(lines.all.contains { $0.contains("externe Stimme") })
        #expect(lines.all.contains { $0.contains("Systemstimme") })
    }
}

extension VoiceSetupCLITests {
    @Test func externalVoiceIsSetUpOnLoopbackWithKeyAndShownInStatus() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore(), output = CLITests.Output()
        let plain = RunnerCLI(context: context(f, output, secrets: secrets))
        #expect(try await plain.execute(["voice-setup", "--http-tts", "http://127.0.0.1:9"]) == 1, "needs a recognition setup first")
        try VoiceConfig(modelFolder: "/models/x").save(to: f.state)

        #expect(try await plain.execute(["voice-setup", "--http-tts", "http://192.168.1.5:8880"]) == 1)
        #expect(output.err.contains("Abgelehnt"))
        #expect(try await plain.execute(["voice-setup", "--http-tts", "http://127.0.0.1:9"]) == 1)
        #expect(output.err.contains("TODO_RUNNER_VOICE_KEY"))

        let cli = RunnerCLI(context: context(f, output, secrets: secrets, env: ["TODO_RUNNER_VOICE_KEY": "tts-secret-1"]))
        #expect(try await cli.execute(["voice-setup", "--http-tts", "http://127.0.0.1:9", "--voice", "thorsten"]) == 0)
        #expect(try secrets.read(account: ExternalTTSConfig.apiKeyAccount) == "tts-secret-1")
        let saved = try VoiceConfig.load(from: f.state)
        #expect(saved.externalTTS == ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!, model: "tts-1", voice: "thorsten"))
        #expect(saved.modelFolder == "/models/x", "the recognition setup stays")
        #expect(!(try String(contentsOf: f.state.appendingPathComponent(VoiceConfig.fileName), encoding: .utf8)).contains("tts-secret"))
        #expect(output.out.contains("neu starten"))

        var engines = try VoiceEngines.make(config: saved, directory: f.state, secrets: secrets, localVoice: FakeTTS()) { _ in FakeSTT() }
        #expect(engines.tts is FallbackTextToSpeech)
        #expect(try await cli.execute(["voice-status"]) == 0)
        // Nothing listens on port 9: the status says so instead of promising the external voice.
        #expect(output.out.contains("Externe Sprachausgabe: http://127.0.0.1:9 (Modell tts-1, Stimme thorsten), nicht erreichbar: es spricht die Systemstimme"))

        // Key gone (e.g. keychain reset): the status names the fix.
        try secrets.delete(account: ExternalTTSConfig.apiKeyAccount)
        #expect(try await cli.execute(["voice-status"]) == 0)
        #expect(output.out.contains("Externe Sprachausgabe: eingerichtet, aber Schlüssel fehlt; es spricht die Systemstimme (`todo-runner voice-setup --http-tts <URL>` mit TODO_RUNNER_VOICE_KEY erneut ausführen)"))
        try secrets.write("tts-secret-1", account: ExternalTTSConfig.apiKeyAccount)

        // With the OpenAI voice on top, the external voice is the local side (Kubus and blocked replies use it).
        var both = saved
        both.cloudTTS = CloudTTSConfig()
        try secrets.write("sk-x", account: CloudTTSConfig.apiKeyAccount)
        engines = try VoiceEngines.make(config: both, directory: f.state, secrets: secrets, localVoice: FakeTTS()) { _ in FakeSTT() }
        let capped = try #require(engines.tts as? CappedCloudTextToSpeech)
        #expect(capped.local is FallbackTextToSpeech)

        #expect(try await cli.execute(["voice-setup", "--http-tts", "off"]) == 0)
        #expect(try VoiceConfig.load(from: f.state).externalTTS == nil)
        #expect(try secrets.read(account: ExternalTTSConfig.apiKeyAccount) == nil)
        #expect(try await cli.execute(["voice-status"]) == 0)
        #expect(output.out.contains("Externe Sprachausgabe: aus (Systemstimme)"))
    }

    /// Review f-034eb903 R2 N3: a model folder from before the tokenizer fix names the real cause.
    @Test func voiceStatusNamesAMissingTokenizer() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let folder = f.directory.appendingPathComponent("model", isDirectory: true)
        for bundle in ["MelSpectrogram.mlmodelc", "AudioEncoder.mlmodelc", "TextDecoder.mlmodelc"] {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent(bundle), withIntermediateDirectories: true)
        }
        try VoiceConfig(modelFolder: folder.path).save(to: f.state)
        let output = CLITests.Output()
        let cli = RunnerCLI(context: context(f, output, secrets: MemorySecretStore()) { WhisperKitSpeechToText(modelFolder: $0) })
        #expect(try await cli.execute(["voice-status"]) == 1)
        #expect(output.out.contains("Spracherkennung: Tokenizer fehlt im Modellordner (`todo-runner voice-setup` erneut ausführen)"))
        #expect(!output.out.contains("Modell fehlt"))

        try FileManager.default.removeItem(at: folder)
        #expect(try await cli.execute(["voice-status"]) == 1)
        #expect(output.out.contains("Spracherkennung: Modell fehlt (`todo-runner voice-setup`)"))
    }
}

/// Live: a real speech server on loopback (`TODO_VOICE_LIVE_TTS_URL`, key `TODO_VOICE_LIVE_TTS_KEY`), set up through the CLI
/// and spoken through the engines the runner builds. `TODO_VOICE_LIVE_TTS_OUT` keeps the reply as a listening sample.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TODO_VOICE_LIVE_TTS_URL"] != nil))
struct ExternalVoiceLiveTests {
    @Test func realLoopbackSpeechServerSpeaksTheReplyAndTheSystemVoiceCoversAWrongKey() async throws {
        let env = ProcessInfo.processInfo.environment
        let url = try #require(env["TODO_VOICE_LIVE_TTS_URL"]), key = try #require(env["TODO_VOICE_LIVE_TTS_KEY"])
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore(), output = CLITests.Output()
        try VoiceConfig(modelFolder: "/models/x").save(to: f.state)
        let setup = VoiceSetupCLITests()
        let cli = RunnerCLI(context: setup.context(f, output, secrets: secrets, env: ["TODO_RUNNER_VOICE_KEY": key]))
        #expect(try await cli.execute(["voice-setup", "--http-tts", url, "--voice", "Anna"]) == 0)

        let lines = VoiceLogBox()
        let engines = try VoiceEngines.make(config: try VoiceConfig.load(from: f.state), directory: f.state, secrets: secrets) { _ in FakeSTT() }
        let tts = RunnerCLI.logging(engines.tts) { lines.add($0) }
        let text = "Lage: Zwei Karten warten auf deine Abnahme. Eine Frage ist offen. Den Rest findest du im Kanal."
        let file = f.directory.appendingPathComponent("reply.m4a")
        let start = ContinuousClock.now
        try await tts.speak(text, to: file, allowCloud: false)
        let elapsed = ContinuousClock.now - start
        #expect(lines.all == ["Sprachausgabe: externe Stimme"])
        #expect(try await cli.execute(["voice-status"]) == 0)
        #expect(output.out.contains("Externe Sprachausgabe: \(url) (Modell tts-1, Stimme Anna), erreichbar, Rückfall Systemstimme"))
        let audio = try AVAudioFile(forReading: file)
        let seconds = Double(audio.length) / audio.processingFormat.sampleRate
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        #expect(seconds > 3 && seconds < VoiceLimits.maxSeconds && size <= VoiceLimits.maxBytes)
        print("LIVE-EXTERNAL-TTS seconds=\(String(format: "%.1f", seconds)) bytes=\(size) elapsed=\(elapsed)")
        if let out = env["TODO_VOICE_LIVE_TTS_OUT"] {
            try? FileManager.default.removeItem(atPath: out)
            try FileManager.default.copyItem(at: file, to: URL(fileURLWithPath: out))
        }

        // A wrong key: the engine refuses (401) and the system voice speaks instead.
        if AVSpeechTextToSpeech().isReady {
            try secrets.write("wrong-key", account: ExternalTTSConfig.apiKeyAccount)
            let wrong = try VoiceEngines.make(config: try VoiceConfig.load(from: f.state), directory: f.state, secrets: secrets) { _ in FakeSTT() }
            let fallbackFile = f.directory.appendingPathComponent("fallback.m4a")
            try await RunnerCLI.logging(wrong.tts) { lines.add($0) }.speak("Kurze Antwort.", to: fallbackFile, allowCloud: false)
            #expect(lines.all.last?.contains("Systemstimme") == true)
            #expect(FileManager.default.fileExists(atPath: fallbackFile.path))
        }
    }
}
