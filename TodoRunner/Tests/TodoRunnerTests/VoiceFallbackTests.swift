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

/// In `VoiceNetworkTests` (serialized): they share the fake network.
extension VoiceNetworkTests {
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
        try Data(#"{"engine":"whisperkit","model":"m","modelFolder":"/x","cloudTTS":{"voice":"nova","monthlyCharacterLimit":5000}}"#.utf8).write(to: dir.appendingPathComponent(VoiceConfig.fileName))
        let old = try VoiceConfig.load(from: dir)
        #expect(old.whisperCpp == nil && old.modelFolder == "/x", "a config with the removed OpenAI voice still loads")
        var config = old
        config.whisperCpp = WhisperCppConfig(binary: "/opt/homebrew/bin/whisper-cli", model: "/models/ggml-small.bin")
        try config.save(to: dir)
        #expect(try VoiceConfig.load(from: dir) == config)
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
