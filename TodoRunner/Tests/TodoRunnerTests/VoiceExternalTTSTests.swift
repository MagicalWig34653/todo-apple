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
        let file = dir.appendingPathComponent("reply.m4a")
        try await tts.synthesize("Hallo Lino.", to: file)
        #expect(tts.isReady, "a spoken reply shows that the engine answers")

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

    /// Review f-034eb903 R3 B1: a stored key alone is no voice; ready only while the engine answers.
    @Test func externalVoiceIsReadyOnlyWhileTheEngineAnswers() async throws {
        let dir = scratch("http-tts-ready"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        VoiceGuardProtocol.reset(body: wavTone(seconds: 0.5))
        let config = ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:8880")!)
        let up = try HTTPTextToSpeech(config: config, apiKey: "k", session: VoiceGuardProtocol.session)
        #expect(!up.isReady, "not checked yet: a stored key alone does not make a voice")
        #expect(up.isConfigured)
        await up.refreshReadiness()
        #expect(up.isReady, "the probe reply was accepted (R5 B2: a GET alone does not check the key)")
        await up.refreshReadiness()
        #expect(up.isReady, "after that any HTTP answer: the engine listens")
        #expect(VoiceGuardProtocol.requests.map(\.httpMethod) == ["POST", "GET"])

        let down = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!), apiKey: "k")
        await down.refreshReadiness()
        #expect(!down.isReady, "nothing listens on port 9")
        #expect(down.isConfigured, "the fallback keeps trying it, so a restarted engine is used again")

        // A reply that cannot reach the engine marks it down until the next check.
        VoiceGuardProtocol.reset(body: wavTone(seconds: 0.5))
        try await up.synthesize("Hallo.", to: dir.appendingPathComponent("a.m4a"))
        #expect(up.isReady)
        let wasUp = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!), apiKey: "k",
                                         session: VoiceGuardProtocol.session)
        await wasUp.refreshReadiness()
        #expect(wasUp.isReady)
        let real = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!), apiKey: "k")
        await #expect(throws: (any Error).self) { try await real.synthesize("Hallo.", to: dir.appendingPathComponent("b.m4a")) }
        #expect(!real.isReady)

        let noKey = try HTTPTextToSpeech(config: config, apiKey: "", session: VoiceGuardProtocol.session)
        await noKey.refreshReadiness()
        #expect(!noKey.isReady && !noKey.isConfigured)
    }

    /// Review f-034eb903 R3 B1: the fallback still tries a configured engine that was not checked yet (or was down before).
    @Test func fallbackTriesAConfiguredExternalVoiceBeforeItsFirstCheck() async throws {
        let dir = scratch("http-tts-unknown"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        VoiceGuardProtocol.reset(body: wavTone(seconds: 0.5))
        let external = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:8880")!), apiKey: "k",
                                            session: VoiceGuardProtocol.session)
        let system = FakeTTS()
        let tts = FallbackTextToSpeech(primary: external, fallback: system)
        try await tts.synthesize("Hallo.", to: dir.appendingPathComponent("reply.m4a"))
        #expect(system.texts.isEmpty, "the external voice spoke")
        #expect(VoiceGuardProtocol.requests.map(\.httpMethod) == ["POST"])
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
        // A ready stub stands for an engine that answered its last check (see externalVoiceIsReadyOnlyWhileTheEngineAnswers).
        external.ready = true
        #expect(tts.isReady)
        #expect(lines.all.contains { $0.contains("externe Stimme") })
        #expect(lines.all.contains { $0.contains("Systemstimme") })
    }
}

extension ExternalVoiceFallbackTests {
    /// Review f-034eb903 R3 B1: key stored, engine down, no German system voice: nobody can speak, so no capability.
    @Test func engineDownWithoutSystemVoiceReportsNoCapability() async throws {
        let system = FakeTTS(); system.ready = false
        let external = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!), apiKey: "k")
        let rig = VoiceRig(); defer { rig.cleanup() }
        var settings = VoiceWorkerSettings(workDirectory: rig.work)
        settings.pollInterval = .milliseconds(10)
        let worker = VoiceWorker(server: rig.server, stt: rig.stt, tts: FallbackTextToSpeech(primary: external, fallback: system),
                                 settings: settings)
        #expect(worker.capabilities().isEmpty)
        #expect(await worker.reportCapabilities() == [])
        #expect(await rig.server.capabilityReports == [[]])
    }

    /// The capability report re-checks the engine first, so a started or stopped engine shows up within one interval.
    @Test func capabilityReportRefreshesTheVoiceFirst() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let tts = RefreshingTTS()
        let worker = VoiceWorker(server: rig.server, stt: rig.stt, tts: tts, settings: VoiceWorkerSettings(workDirectory: rig.work))
        #expect(worker.capabilities().isEmpty)
        tts.answersNextCheck = true
        #expect(await worker.reportCapabilities() == ["sprache"])
        tts.answersNextCheck = false
        #expect(await worker.reportCapabilities() == [])
    }
}

/// Becomes ready only through `refreshReadiness`, like an engine that answers or not.
final class RefreshingTTS: TextToSpeech, @unchecked Sendable {
    private let lock = NSLock()
    private var ready = false
    var answersNextCheck = false
    var isReady: Bool { lock.withLock { ready } }
    func refreshReadiness() async { lock.withLock { ready = answersNextCheck } }
    func synthesize(_ text: String, to file: URL) async throws { try Data("audio".utf8).write(to: file) }
}

extension VoiceSetupCLITests {
    /// Review f-034eb903 R3 B1: the real `voice-status` text for "external voice set up, engine down, no system voice".
    /// `TODO_VOICE_STATUS_OUT` keeps the output as evidence.
    @Test func voiceStatusTellsTheTruthWhenTheEngineIsDownAndNoSystemVoiceExists() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore(), output = CLITests.Output()
        var config = VoiceConfig(modelFolder: "/models/x")
        config.externalTTS = ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!)
        try config.save(to: f.state)
        try secrets.write("tts-secret-1", account: ExternalTTSConfig.apiKeyAccount)
        let silent = FakeTTS(); silent.ready = false
        let cli = RunnerCLI(context: context(f, output, secrets: secrets, localVoice: silent))
        #expect(try await cli.execute(["voice-status"]) == 1)
        let out = output.out
        if let path = ProcessInfo.processInfo.environment["TODO_VOICE_STATUS_OUT"] { try out.write(toFile: path, atomically: true, encoding: .utf8) }
        #expect(out.contains("Externe Sprachausgabe: http://127.0.0.1:9 (Modell tts-1, Stimme alloy), nicht erreichbar, und es gibt keine deutsche Systemstimme: niemand kann sprechen (Engine starten oder Systemeinstellungen > Bedienungshilfen > Gesprochene Inhalte)"))
        #expect(out.contains("Sprachausgabe: keine Stimme bereit"))
        #expect(out.contains("Fähigkeit sprache: wird NICHT gemeldet"))
        #expect(!out.contains("deutsche Stimme vorhanden"))
        #expect(!out.contains("es spricht die Systemstimme"))
    }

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
        // Review f-034eb903 R3 N1: the error names the command that sets the key.
        #expect(output.err.contains("read -rs TODO_RUNNER_VOICE_KEY && export TODO_RUNNER_VOICE_KEY"))

        let cli = RunnerCLI(context: context(f, output, secrets: secrets, env: ["TODO_RUNNER_VOICE_KEY": "tts-secret-1"]))
        #expect(try await cli.execute(["voice-setup", "--http-tts", "http://127.0.0.1:9", "--voice", "thorsten"]) == 0)
        #expect(try secrets.read(account: ExternalTTSConfig.apiKeyAccount) == "tts-secret-1")
        let saved = try VoiceConfig.load(from: f.state)
        #expect(saved.externalTTS == ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:9")!, model: "tts-1", voice: "thorsten"))
        #expect(saved.modelFolder == "/models/x", "the recognition setup stays")
        #expect(!(try String(contentsOf: f.state.appendingPathComponent(VoiceConfig.fileName), encoding: .utf8)).contains("tts-secret"))
        #expect(output.out.contains("neu starten"))
        // Review f-034eb903 R3 N2: where the voice names come from.
        #expect(output.out.contains("Stimmnamen nennt die Engine (ihre Stimmenliste); ohne --voice wird „alloy“ gesendet"))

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

/// An engine on loopback that listens (GET answers 200) but refuses every speech request with 401: a wrong key.
/// Stateless, so parallel suites cannot disturb it.
final class WrongKeyEngine: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let status = request.httpMethod == "POST" ? 401 : 200
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"error":"invalid api key"}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WrongKeyEngine.self]
        return URLSession(configuration: configuration)
    }
}

/// An engine on loopback that accepts the key and speaks (WAV for POST, 200 for GET). Stateless.
final class SpeakingEngine: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: request.httpMethod == "POST" ? wavTone(seconds: 0.3) : Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SpeakingEngine.self]
        return URLSession(configuration: configuration)
    }
}

@Suite struct ExternalVoiceKeyTests {
    /// Review f-034eb903 R5 B2: an engine that listens but refuses the key is no voice, before and after a reply.
    @Test func aRefusedKeyIsNoVoice() async throws {
        let dir = scratch("http-tts-wrong-key"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let external = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:8880")!), apiKey: "wrong",
                                            session: WrongKeyEngine.session)
        await external.refreshReadiness()
        #expect(!external.isReady, "the engine listens but refuses the key")
        let silent = FakeTTS(); silent.ready = false
        let tts = FallbackTextToSpeech(primary: external, fallback: silent)
        #expect(!tts.isReady, "nobody can speak: the capability must not be reported")
        await #expect(throws: (any Error).self) { try await tts.synthesize("Hallo.", to: dir.appendingPathComponent("a.m4a")) }
        await tts.refreshReadiness()
        #expect(!external.isReady, "a refused reply keeps it not ready, although the engine answers GET")
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty, "the probe leaves no file")
    }

    @Test func anEngineThatAcceptsTheKeyIsReadyAfterTheCheck() async throws {
        let external = try HTTPTextToSpeech(config: ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:8880")!), apiKey: "good",
                                            session: SpeakingEngine.session)
        #expect(!external.isReady)
        await external.refreshReadiness()
        #expect(external.isReady)
        await external.refreshReadiness()
        #expect(external.isReady)
    }
}

extension VoiceSetupCLITests {
    /// Review f-034eb903 R5 B2: the real `voice-status` text for a wrong key (engine listens, refuses every reply).
    /// `TODO_VOICE_STATUS_WRONG_KEY_OUT` keeps the output (with system voice) as evidence, `…_SILENT_OUT` without.
    @Test func voiceStatusNamesARefusedKey() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore()
        var config = VoiceConfig(modelFolder: "/models/x")
        config.externalTTS = ExternalTTSConfig(endpoint: URL(string: "http://127.0.0.1:8880")!)
        try config.save(to: f.state)
        try secrets.write("wrong-key", account: ExternalTTSConfig.apiKeyAccount)
        let env = ProcessInfo.processInfo.environment
        let fix = "(`todo-runner voice-setup --http-tts <URL>` mit dem richtigen TODO_RUNNER_VOICE_KEY erneut ausführen)"

        let output = CLITests.Output()
        let cli = RunnerCLI(context: context(f, output, secrets: secrets, session: WrongKeyEngine.session))
        #expect(try await cli.execute(["voice-status"]) == 0)
        if let path = env["TODO_VOICE_STATUS_WRONG_KEY_OUT"] { try output.out.write(toFile: path, atomically: true, encoding: .utf8) }
        #expect(output.out.contains("Externe Sprachausgabe: http://127.0.0.1:8880 (Modell tts-1, Stimme alloy), Schlüssel abgelehnt (HTTP 401): es spricht die Systemstimme \(fix)"))
        #expect(output.out.contains("Sprachausgabe: bereit (deutsche Systemstimme)"))
        #expect(!output.out.contains("bereit (externe Stimme)"))
        #expect(!output.out.contains("erreichbar"))

        let silentOut = CLITests.Output()
        let silent = FakeTTS(); silent.ready = false
        let none = RunnerCLI(context: context(f, silentOut, secrets: secrets, localVoice: silent, session: WrongKeyEngine.session))
        #expect(try await none.execute(["voice-status"]) == 1)
        if let path = env["TODO_VOICE_STATUS_WRONG_KEY_SILENT_OUT"] { try silentOut.out.write(toFile: path, atomically: true, encoding: .utf8) }
        #expect(silentOut.out.contains("Schlüssel abgelehnt (HTTP 401), und es gibt keine deutsche Systemstimme: niemand kann sprechen \(fix)"))
        #expect(silentOut.out.contains("Sprachausgabe: keine Stimme bereit (externe Sprachausgabe lehnt den Schlüssel ab, keine deutsche Systemstimme)"))
        #expect(silentOut.out.contains("Fähigkeit sprache: wird NICHT gemeldet"))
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
