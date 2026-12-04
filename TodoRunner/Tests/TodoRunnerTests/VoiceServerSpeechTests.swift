import AVFoundation
import Foundation
import Testing
@testable import TodoRunner

/// The server's answer to `POST …/speech`: a WAV (24 kHz, 16 bit, mono) with a quiet tone.
func serverWAV(seconds: Double) -> Data {
    let pcm = pcmTone(seconds: seconds)
    var out = Data("RIFF".utf8)
    func put32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { out.append(contentsOf: $0) } }
    func put16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { out.append(contentsOf: $0) } }
    put32(36 + pcm.count); out.append(Data("WAVEfmt ".utf8))
    put32(16); put16(1); put16(1); put32(24_000); put32(48_000); put16(2); put16(16)
    out.append(Data("data".utf8)); put32(pcm.count); out.append(pcm)
    return out
}

/// Card E0D21E27: the OpenAI voice comes from the user's server; the Mac has no key and counts nothing.
@Suite(.serialized) struct VoiceServerSpeechTests {
    private func rig(cloudVoice: Bool?) async -> VoiceRig {
        let rig = VoiceRig()
        await rig.server.set(reply: VoiceBrainReply(intent: "status", replyText: "Zwei Aufgaben laufen.", cloudVoice: cloudVoice))
        await rig.server.set(speechAudio: serverWAV(seconds: 0.5))
        await rig.server.enqueue(voiceJob())
        return rig
    }

    @Test func serverSpeechIsEncodedToM4AAndUploadedWithoutTheLocalVoice() async throws {
        let rig = await rig(cloudVoice: true); defer { rig.cleanup() }
        #expect(await rig.worker().pollOnce() == .done)
        #expect(await rig.server.speechCalls == [1])
        #expect(rig.tts.texts.isEmpty)
        let upload = try #require(await rig.server.uploads.first)
        #expect(upload.dropFirst(4).prefix(4) == Data("ftyp".utf8), "M4A container")
        #expect(rig.log.all.contains("Sprachausgabe: OpenAI über den Server"))
        #expect(rig.leftovers().isEmpty)
    }

    @Test(arguments: [Bool?.some(false), Bool?.none])
    func withoutTheServersPermissionOnlyTheLocalVoiceSpeaks(verdict: Bool?) async {
        let rig = await rig(cloudVoice: verdict); defer { rig.cleanup() }
        #expect(await rig.worker().pollOnce() == .done)
        #expect(await rig.server.speechCalls.isEmpty)
        #expect(rig.tts.texts == ["Zwei Aufgaben laufen."])
    }

    /// Limit reached, key rejected, OpenAI away, no key, older server without the endpoint, network: the local voice speaks.
    @Test(arguments: [(RunnerServerError.http(429, "speech_limit_reached"), "speech_limit_reached"),
                      (.http(502, "speech_key_invalid"), "speech_key_invalid"),
                      (.http(502, "speech_unreachable"), "speech_unreachable"),
                      (.http(503, "speech_not_configured"), "speech_not_configured"),
                      (.notFound, "notFound"),
                      (.transport("offline"), "transport")])
    func everyServerErrorFallsBackToTheLocalVoice(error: RunnerServerError, code: String) async {
        let rig = await rig(cloudVoice: true); defer { rig.cleanup() }
        await rig.server.set(speechError: error)
        #expect(await rig.worker().pollOnce() == .done)
        #expect(rig.tts.texts == ["Zwei Aufgaben laufen."])
        #expect(await rig.server.uploads == [Data("reply-audio".utf8)])
        #expect(rig.log.all.contains { $0.hasPrefix("Sprachausgabe: lokale Stimme (Server:") && $0.contains(code) }, "\(rig.log.all)")
    }

    @Test func unusableServerAudioFallsBackToTheLocalVoice() async {
        let rig = await rig(cloudVoice: true); defer { rig.cleanup() }
        await rig.server.set(speechAudio: Data("not audio".utf8))
        #expect(await rig.worker().pollOnce() == .done)
        #expect(rig.tts.texts == ["Zwei Aufgaben laufen."])
        #expect(await rig.server.uploads == [Data("reply-audio".utf8)])
    }
}

/// In `VoiceNetworkTests` (serialized): shares the fake network.
extension VoiceNetworkTests {
    @Test func speechRequestGoesToTheUsersServerWithTheGeneration() async throws {
        VoiceGuardProtocol.reset(body: Data("wav".utf8))
        let server = URLSessionVoiceServer(baseURL: URL(string: "https://todo.example/")!, token: "device-token", session: VoiceGuardProtocol.session)
        let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        #expect(try await server.speech(jobID: id, generation: 4) == Data("wav".utf8))
        let request = try #require(VoiceGuardProtocol.requests.first)
        #expect(request.httpMethod == "POST" && request.url?.path == "/v1/runner/voice/jobs/11111111-1111-1111-1111-111111111111/speech")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer device-token")
        let body = try #require(JSONSerialization.jsonObject(with: VoiceGuardProtocol.bodies[0]) as? [String: Any])
        #expect(body["generation"] as? Int == 4 && body.count == 1, "no text: the server speaks only its own reply")
    }
}

@Suite(.serialized) struct VoiceCloudSetupRemovedTests {
    /// The old command must not fall through to the model download.
    @Test func cloudTTSSetupIsGoneAndSaysWhereTheVoiceComesFrom() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let output = CLITests.Output()
        let cli = RunnerCLI(context: VoiceSetupCLITests().context(f, output, secrets: MemorySecretStore(), env: ["OPENAI_API_KEY": "sk-unused"]))
        #expect(try await cli.execute(["voice-setup", "--cloud-tts"]) == 1)
        #expect(output.err.contains("Server"), "\(output.err)")
        #expect((try? VoiceConfig.load(from: f.state)) == nil)
    }
}

/// Acceptance f-af159cb8 B4: `voice-status` says whether the server's voice worked the last time, and if not, why.
@Suite(.serialized) struct VoiceServerSpeechStatusTests {
    private func status(after error: RunnerServerError?, attempt: Bool = true) async throws -> String {
        let f = try Fixture(); defer { f.cleanup() }
        try VoiceConfig(modelFolder: "/models/x").save(to: f.state)
        if attempt {
            let rig = VoiceRig(); defer { rig.cleanup() }
            await rig.server.set(reply: VoiceBrainReply(intent: "status", replyText: "Zwei Aufgaben laufen.", cloudVoice: true))
            await rig.server.set(speechAudio: serverWAV(seconds: 0.5))
            await rig.server.set(speechError: error)
            await rig.server.enqueue(voiceJob())
            var settings = VoiceWorkerSettings(workDirectory: rig.work)
            settings.speechStatusFile = f.state.appendingPathComponent(VoiceWorkerSettings.speechStatusName)
            #expect(await VoiceWorker(server: rig.server, stt: rig.stt, tts: rig.tts, settings: settings).pollOnce() == .done)
        }
        let output = CLITests.Output()
        let cli = RunnerCLI(context: VoiceSetupCLITests().context(f, output, secrets: MemorySecretStore()))
        _ = try await cli.execute(["voice-status"])
        return output.out.split(separator: "\n").first { $0.hasPrefix("OpenAI-Stimme") }.map(String.init) ?? ""
    }

    @Test func beforeTheFirstRequestItSaysSo() async throws {
        let line = try await status(after: nil, attempt: false)
        #expect(line.contains("noch nicht abgerufen"), "\(line)")
    }

    @Test(arguments: [(RunnerServerError?.none, "bereit"),
                      (.http(503, "speech_not_configured"), "kein Schlüssel auf dem Server"),
                      (.http(429, "speech_limit_reached"), "Monatsgrenze erreicht"),
                      (.http(502, "speech_key_invalid"), "Schlüssel abgelehnt"),
                      (.http(502, "speech_unreachable"), "OpenAI nicht erreichbar"),
                      (.notFound, "Server kennt die Stimme noch nicht"),
                      (.transport("offline"), "Server nicht erreichbar")])
    func theLastRequestDecidesTheLine(error: RunnerServerError?, expected: String) async throws {
        let line = try await status(after: error)
        #expect(line.contains(expected) && line.contains("zuletzt"), "\(line)")
    }
}
