import Foundation
import Testing
import AVFoundation
@testable import TodoRunner

/// Records what reaches the cloud voice; fails on request.
final class FakeCloudTTS: TextToSpeech, @unchecked Sendable {
    var ready = true
    var error: Error?
    private let lock = NSLock()
    private var _texts: [String] = []
    var texts: [String] { lock.withLock { _texts } }
    var isReady: Bool { ready }
    func synthesize(_ text: String, to file: URL) async throws {
        lock.withLock { _texts.append(text) }
        if let error { throw error }
        try Data("cloud-audio".utf8).write(to: file)
    }
}

private func scratch(_ name: String) -> URL {
    URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("voice-fallback-\(name)-\(UUID().uuidString)").resolvingSymlinksInPath()
}

private let december = ISO8601DateFormatter().date(from: "2026-12-03T17:00:00Z")!
private let january = ISO8601DateFormatter().date(from: "2027-01-01T09:00:00Z")!

@Suite struct VoiceCostCapTests {
    @Test func ledgerBooksWithinTheLimitPersistsAndResetsEachMonth() throws {
        let dir = scratch("ledger"); defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = VoiceUsageLedger(directory: dir)
        #expect(ledger.reserve(60, limit: 100, now: december))
        #expect(ledger.reserve(40, limit: 100, now: december))
        #expect(!ledger.reserve(1, limit: 100, now: december), "the cap is a hard limit")
        #expect(ledger.used(now: december) == 100)
        // Survives a restart (file in the state directory).
        #expect(VoiceUsageLedger(directory: dir).used(now: december) == 100)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent(VoiceUsageLedger.fileName).path))
        // A new month starts at zero.
        #expect(VoiceUsageLedger(directory: dir).used(now: january) == 0)
        #expect(ledger.reserve(100, limit: 100, now: january))
    }

    private func tts(limit: Int = 1000, blocked: [String] = CloudTTSConfig.defaultBlockedTerms)
        -> (CappedCloudTextToSpeech, FakeCloudTTS, FakeTTS, VoiceUsageLedger, URL) {
        let dir = scratch("capped")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cloud = FakeCloudTTS(), local = FakeTTS(), ledger = VoiceUsageLedger(directory: dir)
        var capped = CappedCloudTextToSpeech(cloud: cloud, local: local, ledger: ledger,
                                             config: CloudTTSConfig(monthlyCharacterLimit: limit, blockedTerms: blocked))
        capped.now = { december }
        return (capped, cloud, local, ledger, dir)
    }

    @Test func cloudSpeaksWithinTheCapAndBooksTheCharacters() async throws {
        let (capped, cloud, local, ledger, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("reply.m4a")
        try await capped.speak("Zwei Aufgaben laufen.", to: file, allowCloud: true)
        #expect(cloud.texts == ["Zwei Aufgaben laufen."] && local.texts.isEmpty)
        #expect(ledger.used(now: december) == "Zwei Aufgaben laufen.".count)
        #expect(try Data(contentsOf: file) == Data("cloud-audio".utf8))
    }

    @Test func overTheCapTheLocalVoiceSpeaksAndNothingIsSentToTheCloud() async throws {
        let (capped, cloud, local, ledger, dir) = tts(limit: 30); defer { try? FileManager.default.removeItem(at: dir) }
        try await capped.speak("Kurze Antwort.", to: dir.appendingPathComponent("a.m4a"), allowCloud: true)
        try await capped.speak("Diese Antwort passt nicht mehr in den Deckel.", to: dir.appendingPathComponent("b.m4a"), allowCloud: true)
        #expect(cloud.texts == ["Kurze Antwort."])
        #expect(local.texts == ["Diese Antwort passt nicht mehr in den Deckel."])
        #expect(ledger.used(now: december) == "Kurze Antwort.".count)
    }

    @Test(arguments: ["Im Projekt Kubus ist eine Frage offen.", "KUBUS-Website: zwei Reviews", "Termin bei kubus morgen"])
    func blockedTermsNeverGoToTheCloud(text: String) async throws {
        let (capped, cloud, local, ledger, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        try await capped.speak(text, to: dir.appendingPathComponent("r.m4a"), allowCloud: true)
        #expect(cloud.texts.isEmpty && local.texts == [text])
        #expect(ledger.used(now: december) == 0)
    }

    @Test func cloudFailureFallsBackToTheLocalVoice() async throws {
        let (capped, cloud, local, _, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        cloud.error = VoiceEngineError.engineUnavailable
        let file = dir.appendingPathComponent("r.m4a")
        try await capped.speak("Hallo.", to: file, allowCloud: true)
        #expect(cloud.texts == ["Hallo."] && local.texts == ["Hallo."])
        #expect(try Data(contentsOf: file) == Data("reply-audio".utf8))
    }

    @Test func withoutKeyTheCloudIsSkipped() async throws {
        let (capped, cloud, local, ledger, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        cloud.ready = false
        try await capped.speak("Hallo.", to: dir.appendingPathComponent("r.m4a"), allowCloud: true)
        #expect(cloud.texts.isEmpty && local.texts == ["Hallo."] && ledger.used(now: december) == 0)
    }

    /// Review f-034eb903 B1: the server decides per reply (`cloudVoice`); without its permission (also: an older server that
    /// does not send the field, or a plain `synthesize`) nothing goes to the cloud.
    @Test func withoutTheServersPermissionNothingGoesToTheCloud() async throws {
        let (capped, cloud, local, ledger, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        try await capped.speak("Eine Review wartet: Empfängerliste geprüft.", to: dir.appendingPathComponent("a.m4a"), allowCloud: false)
        try await capped.synthesize("Zwei Aufgaben laufen.", to: dir.appendingPathComponent("b.m4a"))
        #expect(cloud.texts.isEmpty)
        #expect(local.texts == ["Eine Review wartet: Empfängerliste geprüft.", "Zwei Aufgaben laufen."])
        #expect(ledger.used(now: december) == 0)
    }

    /// Review f-034eb903 B2: characters are only booked for audio that came back; a failed call is given back.
    @Test func failedCloudCallIsNotBooked() async throws {
        let (capped, cloud, local, ledger, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        cloud.error = VoiceEngineError.synthesisFailed("http 500")
        try await capped.speak("Hallo Lino.", to: dir.appendingPathComponent("r.m4a"), allowCloud: true)
        #expect(cloud.texts == ["Hallo Lino."] && local.texts == ["Hallo Lino."])
        #expect(ledger.used(now: december) == 0)
    }

    @Test func capabilityDependsOnTheLocalVoiceOnly() {
        let (capped, cloud, local, _, dir) = tts(); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(capped.isReady)
        local.ready = false
        #expect(!capped.isReady, "without a local fallback voice the runner must not report sprache")
        local.ready = true; cloud.ready = false
        #expect(capped.isReady)
    }
}

/// Shares the static URLProtocol guard with `VoiceNetworkTests`, so it runs inside that serialized suite.
extension VoiceNetworkTests {
    @Test func openAIPcmAnswerIsEncodedToM4AWithinTheServerLimits() async throws {
        let dir = scratch("openai"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        VoiceGuardProtocol.reset(body: pcmTone(seconds: 1.5))
        let tts = OpenAITextToSpeech(config: CloudTTSConfig(voice: "nova"), apiKey: "sk-x", session: VoiceGuardProtocol.session)
        let file = dir.appendingPathComponent("reply.m4a")
        try await tts.synthesize("Hallo Lino.", to: file)
        let request = try #require(VoiceGuardProtocol.requests.first)
        #expect(request.url == CloudTTSConfig.defaultEndpoint && request.httpMethod == "POST")
        let body = try #require(JSONSerialization.jsonObject(with: VoiceGuardProtocol.bodies[0]) as? [String: String])
        #expect(body == ["model": "gpt-4o-mini-tts", "voice": "nova", "input": "Hallo Lino.", "response_format": "pcm"])
        let data = try Data(contentsOf: file)
        #expect(data.dropFirst(4).prefix(4) == Data("ftyp".utf8), "M4A container like the app records")
        let audio = try AVAudioFile(forReading: file)
        let seconds = Double(audio.length) / audio.processingFormat.sampleRate
        #expect(seconds > 1.3 && seconds < 1.8)
    }

    @Test func serverReplyCarriesTheCloudVerdictAndAnOlderServerMeansLocal() throws {
        let allowed = try JSONDecoder().decode(VoiceBrainReply.self, from: Data(#"{"intent":"status","replyText":"x","cloudVoice":true}"#.utf8))
        #expect(allowed.cloudVoice == true)
        let blocked = try JSONDecoder().decode(VoiceBrainReply.self, from: Data(#"{"intent":"status","replyText":"x","cloudVoice":false}"#.utf8))
        #expect(blocked.cloudVoice == false)
        let older = try JSONDecoder().decode(VoiceBrainReply.self, from: Data(#"{"intent":"status","replyText":"x"}"#.utf8))
        #expect(older.cloudVoice == nil)
    }

    /// Review f-034eb903 B5: an external engine on this Mac speaks the OpenAI-compatible transcription API (as VoiceStudio
    /// does, ADR 0030): multipart upload of the file to `/v1/audio/transcriptions`, German, key as Bearer.
    @Test func httpEngineUsesTheOpenAICompatibleTranscriptionAPI() async throws {
        let dir = scratch("http-stt"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let input = dir.appendingPathComponent("in.m4a")
        try Data("m4a-bytes".utf8).write(to: input)
        VoiceGuardProtocol.reset(body: Data(#"{"text":"  Wie steht es?  "}"#.utf8))
        let stt = try HTTPSpeechToText(endpoint: URL(string: "http://127.0.0.1:3900")!, apiKey: "local-key", session: VoiceGuardProtocol.session)
        #expect(try await stt.transcribe(audioFile: input) == "Wie steht es?")
        let request = try #require(VoiceGuardProtocol.requests.first)
        #expect(request.httpMethod == "POST" && request.url?.absoluteString == "http://127.0.0.1:3900/v1/audio/transcriptions")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer local-key")
        let type = try #require(request.value(forHTTPHeaderField: "Content-Type"))
        #expect(type.hasPrefix("multipart/form-data; boundary="))
        let body = String(decoding: VoiceGuardProtocol.bodies[0], as: UTF8.self)
        #expect(body.contains(#"Content-Disposition: form-data; name="file"; filename="in.m4a""#))
        #expect(body.contains("m4a-bytes"))
        #expect(body.contains("name=\"language\"\r\n\r\nde\r\n"))
        #expect(body.contains("name=\"model\"\r\n\r\n"))
        #expect(body.contains("name=\"response_format\"\r\n\r\njson\r\n"))
        // Remote hosts stay refused.
        #expect(throws: VoiceEngineError.self) { try HTTPSpeechToText(endpoint: URL(string: "http://10.0.0.2:3900")!, apiKey: "k") }
    }

    @Test func openAIErrorStatusThrowsAndLeavesNoFile() async throws {
        let dir = scratch("openai-err"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        VoiceGuardProtocol.reset(status: 429, body: Data(#"{"error":{"message":"quota"}}"#.utf8))
        let tts = OpenAITextToSpeech(config: CloudTTSConfig(), apiKey: "sk-x", session: VoiceGuardProtocol.session)
        let file = dir.appendingPathComponent("reply.m4a")
        await #expect(throws: VoiceEngineError.self) { try await tts.synthesize("Hallo.", to: file) }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func openAITooLongAnswerIsRefused() async throws {
        let dir = scratch("openai-long"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        VoiceGuardProtocol.reset(body: pcmTone(seconds: VoiceLimits.maxSeconds + 1))
        let tts = OpenAITextToSpeech(config: CloudTTSConfig(), apiKey: "sk-x", session: VoiceGuardProtocol.session)
        let file = dir.appendingPathComponent("reply.m4a")
        await #expect(throws: VoiceEngineError.replyTooLong) { try await tts.synthesize("lang", to: file) }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }
}

@Suite(.serialized) struct SpeechToTextFallbackTests {
    @Test func fallbackTakesOverWhenThePrimaryIsMissingOrFails() async throws {
        let primary = FakeSTT(), fallback = FakeSTT()
        primary.transcript = "primär"; fallback.transcript = "whisper.cpp"
        let stt = FallbackSpeechToText(primary: primary, fallback: fallback)
        let file = URL(fileURLWithPath: "/tmp/x.m4a")
        #expect(try await stt.transcribe(audioFile: file) == "primär")
        primary.error = VoiceEngineError.engineUnavailable
        #expect(try await stt.transcribe(audioFile: file) == "whisper.cpp")
        primary.error = nil; primary.ready = false
        #expect(stt.isReady)
        #expect(try await stt.transcribe(audioFile: file) == "whisper.cpp")
        fallback.ready = false
        #expect(!stt.isReady)
        primary.ready = true
        #expect(stt.isReady)
    }

    /// A real M4A (AAC) with a tone, like the app records.
    private func m4a(in dir: URL) throws -> URL {
        let file = dir.appendingPathComponent("in.m4a")
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100, channels: 1, interleaved: false)!
        let out = try AVAudioFile(forWriting: file, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100,
                                                               AVNumberOfChannelsKey: 1], commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
        buffer.frameLength = 44_100
        for i in 0..<44_100 { buffer.floatChannelData![0][i] = Float(sin(Double(i) * 2 * .pi * 440 / 44_100) * 0.2) }
        try out.write(from: buffer)
        return file
    }

    /// whisper.cpp as a real process: a stand-in `whisper-cli` script checks the arguments and the converted 16 kHz WAV.
    @Test func whisperCppRunsLocallyOnA16kHzWavAndRemovesIt() async throws {
        let dir = scratch("whispercpp"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let model = dir.appendingPathComponent("ggml-small.bin")
        try Data("model".utf8).write(to: model)
        let seen = dir.appendingPathComponent("seen.txt")
        let binary = dir.appendingPathComponent("whisper-cli")
        try """
        #!/bin/sh
        echo "$@" > '\(seen.path)'
        while [ $# -gt 0 ]; do case "$1" in -f) wav="$2"; shift;; esac; shift; done
        afinfo "$wav" >> '\(seen.path)'
        echo " Hallo Welt, wie steht es? "
        """.write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        let stt = WhisperCppSpeechToText(binary: binary, model: model)
        #expect(stt.isReady)
        let input = try m4a(in: dir)
        #expect(try await stt.transcribe(audioFile: input) == "Hallo Welt, wie steht es?")
        let args = try String(contentsOf: seen, encoding: .utf8)
        #expect(args.contains("-m \(model.path)") && args.contains("-l de") && args.contains("-nt"))
        #expect(args.contains("16000 Hz") && args.contains("1 ch"), "converted to 16 kHz mono WAV: \(args)")
        // Only the input itself (the worker removes it) and our test files remain; the intermediate WAV is gone.
        let left = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
        #expect(left == ["ggml-small.bin", "in.m4a", "seen.txt", "whisper-cli"])
    }

    @Test func whisperCppNotReadyWithoutBinaryOrModelAndFailingProcessThrows() async throws {
        let dir = scratch("whispercpp-missing"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #expect(!WhisperCppSpeechToText(binary: dir.appendingPathComponent("nope"), model: dir.appendingPathComponent("m.bin")).isReady)
        let binary = dir.appendingPathComponent("whisper-cli"), model = dir.appendingPathComponent("m.bin")
        try "#!/bin/sh\nexit 3\n".write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        #expect(!WhisperCppSpeechToText(binary: binary, model: model).isReady, "model file missing")
        try Data("m".utf8).write(to: model)
        let stt = WhisperCppSpeechToText(binary: binary, model: model)
        #expect(stt.isReady)
        let input = try m4a(in: dir)
        await #expect(throws: VoiceEngineError.self) { try await stt.transcribe(audioFile: input) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() == ["in.m4a", "m.bin", "whisper-cli"])
    }
}

@Suite struct VoiceConfigFallbackTests {
    @Test func olderConfigWithoutFallbacksStillLoadsAndNewFieldsRoundTrip() throws {
        let dir = scratch("config"); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(#"{"engine":"whisperkit","model":"m","modelFolder":"/x"}"#.utf8).write(to: dir.appendingPathComponent(VoiceConfig.fileName))
        let old = try VoiceConfig.load(from: dir)
        #expect(old.cloudTTS == nil && old.whisperCpp == nil, "cloud voice stays off unless set up")
        var config = old
        config.cloudTTS = CloudTTSConfig(monthlyCharacterLimit: 5000)
        config.whisperCpp = WhisperCppConfig(binary: "/opt/homebrew/bin/whisper-cli", model: "/models/ggml-small.bin")
        try config.save(to: dir)
        #expect(try VoiceConfig.load(from: dir) == config)
        #expect(config.cloudTTS?.blockedTerms == ["kubus"])
    }
}

@Suite(.serialized) struct VoiceSetupCLITests {
    func context(_ f: Fixture, _ output: CLITests.Output, secrets: MemorySecretStore, env: [String: String] = [:],
                 localVoice: FakeTTS = FakeTTS(), session: URLSession = .shared,
                 whisperKit: @escaping @Sendable (URL) -> any SpeechToText = { _ in FakeSTT() }) -> CLIContext {
        CLIContext(directory: f.state, secrets: secrets, claudeExecutable: URL(fileURLWithPath: "/bin/sh"),
                   executablePath: "/usr/local/bin/todo-runner", environment: env.merging(["TODO_RUNNER_HOME": f.state.path]) { a, _ in a },
                   interval: .milliseconds(20), makeProvider: { _ in FakeProvider() },
                   makeVoiceEngines: { config, directory, secrets in
                       try VoiceEngines.make(config: config, directory: directory, secrets: secrets, localVoice: localVoice, session: session, whisperKit: whisperKit)
                   },
                   out: { output.addOut($0) }, err: { output.addErr($0) })
    }

    @Test func cloudVoiceIsOptInWithKeyInTheSecretStoreAndCanBeSwitchedOff() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore(), output = CLITests.Output()
        try VoiceConfig(modelFolder: "/models/x").save(to: f.state)
        // Default: local voice only.
        var engines = try VoiceEngines.make(config: try VoiceConfig.load(from: f.state), directory: f.state, secrets: secrets,
                                            localVoice: FakeTTS()) { _ in FakeSTT() }
        #expect(engines.tts is FakeTTS)

        let noKey = RunnerCLI(context: context(f, output, secrets: secrets))
        #expect(try await noKey.execute(["voice-setup", "--cloud-tts"]) == 1)
        #expect(output.err.contains("OPENAI_API_KEY"))

        let cli = RunnerCLI(context: context(f, output, secrets: secrets, env: ["OPENAI_API_KEY": "sk-secret-123"]))
        #expect(try await cli.execute(["voice-setup", "--cloud-tts", "--limit", "5000", "--voice", "nova"]) == 0)
        #expect(try secrets.read(account: CloudTTSConfig.apiKeyAccount) == "sk-secret-123")
        let saved = try VoiceConfig.load(from: f.state)
        #expect(saved.cloudTTS == CloudTTSConfig(voice: "nova", monthlyCharacterLimit: 5000))
        #expect(!(try String(contentsOf: f.state.appendingPathComponent(VoiceConfig.fileName), encoding: .utf8)).contains("sk-secret"),
                "the key never lands in voice.json")
        #expect(!output.out.contains("sk-secret"))
        engines = try VoiceEngines.make(config: saved, directory: f.state, secrets: secrets, localVoice: FakeTTS()) { _ in FakeSTT() }
        #expect(engines.tts is CappedCloudTextToSpeech)

        #expect(try await cli.execute(["voice-status"]) == 0)
        #expect(output.out.contains("OpenAI-Sprachausgabe: an, diesen Monat 0 von 5000 Zeichen"))

        try secrets.delete(account: CloudTTSConfig.apiKeyAccount)
        #expect(try await cli.execute(["voice-status"]) == 0)
        #expect(output.out.contains("OpenAI-Sprachausgabe: eingerichtet, aber Schlüssel fehlt; es spricht die lokale Stimme (`todo-runner voice-setup --cloud-tts` mit OPENAI_API_KEY erneut ausführen)"))
        try secrets.write("sk-secret-123", account: CloudTTSConfig.apiKeyAccount)

        #expect(try await cli.execute(["voice-setup", "--cloud-tts", "off"]) == 0)
        #expect(try VoiceConfig.load(from: f.state).cloudTTS == nil)
        #expect(try secrets.read(account: CloudTTSConfig.apiKeyAccount) == nil)
    }

    @Test func whisperCppFallbackIsWiredAndCanStandAlone() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore(), output = CLITests.Output()
        let binary = f.directory.appendingPathComponent("whisper-cli"), model = f.directory.appendingPathComponent("ggml.bin")
        try "#!/bin/sh\necho hallo\n".write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        try Data("m".utf8).write(to: model)
        try VoiceConfig(modelFolder: "/models/x").save(to: f.state)
        let cli = RunnerCLI(context: context(f, output, secrets: secrets))
        #expect(try await cli.execute(["voice-setup", "--whisper-cpp", "/nonexistent/whisper-cli", model.path]) == 1)
        #expect(try await cli.execute(["voice-setup", "--whisper-cpp", binary.path, model.path]) == 0)
        var config = try VoiceConfig.load(from: f.state)
        #expect(config.whisperCpp == WhisperCppConfig(binary: binary.path, model: model.path))
        #expect(try VoiceEngines.make(config: config, directory: f.state, secrets: secrets, localVoice: FakeTTS()) { _ in FakeSTT() }.stt
                is FallbackSpeechToText)
        // Without a WhisperKit model, whisper.cpp alone carries the capability.
        config.modelFolder = nil
        let alone = try VoiceEngines.make(config: config, directory: f.state, secrets: secrets, localVoice: FakeTTS()) { _ in FakeSTT() }
        #expect(alone.stt is WhisperCppSpeechToText && alone.stt.isReady)
    }
}
