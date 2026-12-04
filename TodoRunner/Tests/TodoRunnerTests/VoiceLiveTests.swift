import Foundation
import Testing
import CryptoKit
@testable import TodoRunner
import TodoRunnerWhisper

/// Real native backend (scripts/runner-voice-live.sh): account with virtual passkey, paired device token, real M4A recordings,
/// voice_in posted like the app does, the voice worker against /v1/runner/voice/*, result read back from the channel.
/// Real WhisperKit transcription runs only when RUNNER_VOICE_MODEL_FOLDER points at a downloaded model; otherwise the
/// speech-to-text engine is a fake and that test is skipped (reported as not proven).
actor VoiceLiveAdmin {
    static let shared = VoiceLiveAdmin()
    private var client: LiveBackend?
    func get() async throws -> LiveBackend {
        if let client { return client }
        let env = ProcessInfo.processInfo.environment
        let c = try await LiveBackend.register(baseURL: LiveBackend.fromEnvironment(),
                                               token: env["RUNNER_LIVE_BOOTSTRAP_TOKEN"] ?? "dev-bootstrap-only", displayName: "Voice E2E")
        client = c
        return c
    }
}

struct LiveVoiceDevice {
    let server: URLSessionVoiceServer
    static func pair(_ admin: LiveBackend, label: String) async throws -> LiveVoiceDevice {
        let pairing = try await admin.call("POST", "/v1/agents/devices", ["label": label])
        let device = try await URLSessionRunnerServer.pair(baseURL: admin.baseURL, code: pairing["code"] as! String)
        return LiveVoiceDevice(server: URLSessionVoiceServer(baseURL: admin.baseURL, token: device.token))
    }
}

@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["RUNNER_VOICE_LIVE"] == "1" && LiveBackend.configured))
struct VoiceLiveTests {
    static let modelFolder = ProcessInfo.processInfo.environment["RUNNER_VOICE_MODEL_FOLDER"]
    static let spoken = "Wie steht es um meine Aufgaben heute?"

    private func scratch() -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("voice-live-\(UUID().uuidString)").resolvingSymlinksInPath()
    }

    /// A real German M4A recording (system voice).
    private func recording(_ text: String, in directory: URL) async throws -> Data {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("spoken.m4a")
        try await AVSpeechTextToSpeech().synthesize(text, to: file)
        return try Data(contentsOf: file)
    }

    /// The person's side: upload the recording as a task-less voice attachment and post voice_in. Returns the message id.
    private func postVoice(_ admin: LiveBackend, _ audio: Data) async throws -> String {
        let begin = try await admin.call("POST", "/v1/attachments/begin", [
            "filename": "voice.m4a", "role": "voice", "mediaType": "audio/mp4", "size": audio.count,
            "checksum": SHA256.hash(data: audio).map { String(format: "%02x", $0) }.joined()])
        var put = URLRequest(url: admin.baseURL.appending(path: (begin["uploadURL"] as! String)))
        put.httpMethod = "PUT"
        put.setValue("Bearer \(begin["token"] as! String)", forHTTPHeaderField: "Authorization")
        put.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (_, response) = try await URLSession.shared.upload(for: put, from: audio)
        #expect((response as? HTTPURLResponse)?.statusCode == 200 || (response as? HTTPURLResponse)?.statusCode == 204)
        let attachmentID = begin["attachmentID"] as! String
        try await admin.call("POST", "/v1/attachments/\(attachmentID)/complete")
        let message = try await admin.call("POST", "/v1/channels/brain/messages", [
            "kind": "voice_in", "attachmentID": attachmentID, "clientUUID": UUID().uuidString.lowercased()])
        return message["id"] as! String
    }

    private func messages(_ admin: LiveBackend) async throws -> [[String: Any]] {
        (try await admin.call("GET", "/v1/channels/brain/messages"))["items"] as! [[String: Any]]
    }

    private func worker(_ device: LiveVoiceDevice, stt: any SpeechToText, tts: any TextToSpeech, work: URL,
                        lease: Duration = .seconds(30), log: VoiceLogBox? = nil) -> VoiceWorker {
        var settings = VoiceWorkerSettings(workDirectory: work.appendingPathComponent("work"))
        settings.leaseInterval = lease
        if let log { settings.log = { line in log.add(line); if line.hasPrefix("Zeiten") { print("LIVE-" + line) } } }
        return VoiceWorker(server: device.server, stt: stt, tts: tts, settings: settings)
    }

    @Test func fakeSpeechEngineEndToEndWithRealTTSAndBackend() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let device = try await LiveVoiceDevice.pair(admin, label: "voice live Mac")
        let stt = FakeSTT(); stt.transcript = "Live Testsatz fuer den Brain Kanal"
        let w = worker(device, stt: stt, tts: AVSpeechTextToSpeech(), work: dir)
        try #require(w.capabilities() == ["sprache"], "needs a German system voice")
        _ = await w.reportCapabilities()
        let messageID = try await postVoice(admin, try await recording(Self.spoken, in: dir))

        #expect(await w.pollOnce() == .done)
        let items = try await messages(admin)
        let incoming = try #require(items.first { $0["id"] as? String == messageID })
        #expect(incoming["text"] as? String == stt.transcript)
        let reply = try #require(items.first { $0["kind"] as? String == "voice_out" })
        // The server's answer from /transcript (intent forwarded) is what the runner spoke.
        #expect(reply["text"] as? String == "Verstanden, ich habe es an das Brain weitergegeben. Die Antwort kommt hier im Kanal.")
        let replyAudio = try #require(reply["attachmentID"] as? String)
        var download = URLRequest(url: admin.baseURL.appending(path: "/v1/attachments/\(replyAudio)/download"))
        download.setValue("Bearer \(admin.session!)", forHTTPHeaderField: "Authorization")
        let (bytes, response) = try await URLSession.shared.data(for: download)
        #expect((response as? HTTPURLResponse)?.statusCode == 200 && bytes.count > 1000)
        #expect(bytes.dropFirst(4).prefix(4) == Data("ftyp".utf8))
        #expect((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("work").path))?.isEmpty ?? true)
    }

    /// "wie steht es" is answered by the server (intent status) and spoken; "lösche …" (class C) is refused and nothing is deleted.
    @Test func statusQuestionIsAnsweredAndClassCIsRefusedWithoutAction() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let device = try await LiveVoiceDevice.pair(admin, label: "voice live intents")
        let project = try await admin.call("POST", "/v1/projects", ["name": "Garten Sprachtest"])
        let projectID = try #require(project["id"] as? String)
        let tts = RecordingTTS(inner: AVSpeechTextToSpeech())
        for (spoken, check) in [("Wie steht es?", "status"), ("Lösche das Projekt Garten Sprachtest", "refused")] {
            let stt = FakeSTT(); stt.transcript = spoken
            let w = worker(device, stt: stt, tts: tts, work: dir)
            _ = await w.reportCapabilities()
            let messageID = try await postVoice(admin, try await recording("Test.", in: dir))
            #expect(await w.pollOnce() == .done, "\(check)")
            let items = try await messages(admin)
            #expect((items.first { $0["id"] as? String == messageID })?["text"] as? String == spoken)
            let spokenReply = try #require(tts.texts.last)
            #expect(items.contains { $0["kind"] as? String == "voice_out" && $0["text"] as? String == spokenReply })
            if check == "refused" { #expect(spokenReply.contains("App"), "refusal points to the app") }
            else { #expect(!spokenReply.contains("weitergegeben"), "status is answered, not forwarded") }
        }
        // The project still exists (its structure is readable): voice never deletes.
        _ = try await admin.call("GET", "/v1/projects/\(projectID)/structure")
    }

    /// Review f-034eb903 B2/B7: a full status (> 2000 characters) is spoken shortened with a hint, the channel keeps the full
    /// text, and the job logs the duration of every step.
    @Test func longStatusAnswerIsSpokenShortenedAndTimed() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let device = try await LiveVoiceDevice.pair(admin, label: "voice live long")
        let project = try await admin.call("POST", "/v1/projects", ["name": "Lage Sprachtest"])
        let projectID = try #require(project["id"] as? String)
        for i in 1...14 {
            let task = try await admin.call("POST", "/v1/tasks", ["projectID": projectID, "title": "Aufgabe \(i) für die lange Lage"])
            let taskID = try #require(task["id"] as? String)
            _ = try await admin.call("POST", "/v1/tasks/\(taskID)/questions", ["prompt":
                "Frage \(i): Sollen wir die Startseite mit dem neuen Layout und den überarbeiteten Texten schon ausliefern oder erst nach dem Test mit echten Nutzern am Freitag, wenn die Rückmeldungen da sind?"])
        }
        let tts = RecordingTTS(inner: AVSpeechTextToSpeech())
        let stt = FakeSTT(); stt.transcript = "Wie steht es?"
        let log = VoiceLogBox()
        let w = worker(device, stt: stt, tts: tts, work: dir, log: log)
        _ = await w.reportCapabilities()
        _ = try await postVoice(admin, try await recording("Test.", in: dir))
        #expect(await w.pollOnce() == .done)
        let latest = try await messages(admin).first { $0["kind"] as? String == "voice_out" }
        let reply = try #require(latest, "no voice_out")
        #expect((reply["text"] as? String ?? "").count > 2000, "status length \((reply["text"] as? String ?? "").count)")
        let full = try #require(reply["text"] as? String)
        let spoken = try #require(tts.texts.last)
        print("LIVE-STATUS-LENGTH \(full.count) LIVE-SPOKEN-LENGTH \(spoken.count)")
        #expect(spoken.count <= VoiceWorker.maxSpokenCharacters && spoken.hasSuffix(VoiceWorker.restInChannelHint))
        #expect(full.hasPrefix(String(spoken.dropLast(VoiceWorker.restInChannelHint.count)).trimmingCharacters(in: .whitespaces)))
        #expect(reply["attachmentID"] as? String != nil, "the long status has a voice reply")
        #expect(log.all.contains { $0.hasPrefix("Zeiten") && $0.contains("Sprachausgabe") })
    }

    /// Review f-034eb903 B1: the real server marks a status with content from a project below "Kubus …" as local only, even when
    /// the spoken text never says "Kubus" (review in the subproject "newsletter").
    @Test func kubusContentIsNeverMarkedForTheCloud() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let device = try await LiveVoiceDevice.pair(admin, label: "voice live kubus")
        let kubus = try #require(try await admin.call("POST", "/v1/projects", ["name": "Kubus Website"])["id"] as? String)
        let newsletter = try #require(try await admin.call("POST", "/v1/projects", ["name": "newsletter", "parentID": kubus])["id"] as? String)
        let task = try #require(try await admin.call("POST", "/v1/tasks", ["projectID": newsletter, "title": "Versand"])["id"] as? String)
        _ = try await admin.call("POST", "/v1/tasks/\(task)/review", ["summary": "Empfängerliste geprüft"])
        let tts = RecordingTTS(inner: AVSpeechTextToSpeech())
        let stt = FakeSTT(); stt.transcript = "Wie steht es?"
        let log = VoiceLogBox()
        let w = worker(device, stt: stt, tts: tts, work: dir, log: log)
        _ = await w.reportCapabilities()
        _ = try await postVoice(admin, try await recording("Test.", in: dir))
        #expect(await w.pollOnce() == .done)
        // The live tests share one account: after the long status the review may lie behind the spoken cut, so the channel
        // text is checked. The verdict covers the whole reply, not only the spoken part.
        let reply = try #require(try await messages(admin).first { $0["kind"] as? String == "voice_out" })
        #expect((reply["text"] as? String ?? "").contains("Empfängerliste geprüft (Versand, newsletter)"))
        #expect(!(reply["text"] as? String ?? "").localizedCaseInsensitiveContains("kubus"), "the reply never names Kubus")
        #expect(!tts.texts.isEmpty && !log.all.contains("Sprachausgabe: OpenAI über den Server"), "Kubus content is spoken on this Mac")
    }

    /// Card E0D21E27: runner -> real todolino server -> OpenAI (here the loopback stub of scripts/voice-live.sh). The server
    /// holds the key; the runner gets WAV, uploads M4A and the app side receives the reply audio.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RUNNER_LIVE_OPENAI_STUB"] == "1"))
    func runnerFetchesTheOpenAIVoiceThroughTheServer() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let device = try await LiveVoiceDevice.pair(admin, label: "voice live openai")
        let stt = FakeSTT(); stt.transcript = "Wie steht es?"
        let local = FakeTTS(), log = VoiceLogBox()
        let w = worker(device, stt: stt, tts: local, work: dir, log: log)
        _ = await w.reportCapabilities()
        _ = try await postVoice(admin, try await recording("Test.", in: dir))
        #expect(await w.pollOnce() == .done)
        for line in log.all where line.hasPrefix("Sprach") { print("LIVE-LOG", line) }
        #expect(log.all.contains("Sprachausgabe: OpenAI über den Server"), "\(log.all)")
        #expect(local.texts.isEmpty, "the local voice did not speak")
        let reply = try #require(try await messages(admin).first { $0["kind"] as? String == "voice_out" })
        var download = URLRequest(url: admin.baseURL.appending(path: "/v1/attachments/\(try #require(reply["attachmentID"] as? String))/download"))
        download.setValue("Bearer \(admin.session!)", forHTTPHeaderField: "Authorization")
        let (bytes, response) = try await URLSession.shared.data(for: download)
        #expect((response as? HTTPURLResponse)?.statusCode == 200 && bytes.dropFirst(4).prefix(4) == Data("ftyp".utf8))
        print("LIVE-LOG reply audio from the server voice: \(bytes.count) bytes M4A")
    }

    @Test func secondRunnerCannotTakeAJobWhileTheFirstHoldsTheLease() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let a = try await LiveVoiceDevice.pair(admin, label: "voice live A"), b = try await LiveVoiceDevice.pair(admin, label: "voice live B")
        let slow = FakeSTT(); slow.delay = .seconds(2)
        let first = worker(a, stt: slow, tts: FakeTTS(), work: dir.appendingPathComponent("a"), lease: .milliseconds(300))
        let second = worker(b, stt: FakeSTT(), tts: FakeTTS(), work: dir.appendingPathComponent("b"))
        _ = await first.reportCapabilities(); _ = await second.reportCapabilities()
        _ = try await postVoice(admin, try await recording("Zweiter Runner Test.", in: dir))
        async let firstOutcome = first.pollOnce()
        try await Task.sleep(for: .milliseconds(700))
        #expect(await second.pollOnce() == nil, "the lease of runner A (kept alive by heartbeats) blocks runner B")
        #expect(await firstOutcome == .done)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("a/work").path))?.isEmpty ?? true)
    }

    @Test(.enabled(if: VoiceLiveTests.modelFolder != nil)) func realWhisperKitTranscribesTheRecordingLocally() async throws {
        let admin = try await VoiceLiveAdmin.shared.get()
        let dir = scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let device = try await LiveVoiceDevice.pair(admin, label: "voice live whisper")
        let stt = WhisperKitSpeechToText(modelFolder: URL(fileURLWithPath: Self.modelFolder!))
        try #require(stt.isReady)
        let w = worker(device, stt: stt, tts: AVSpeechTextToSpeech(), work: dir, log: VoiceLogBox())
        _ = await w.reportCapabilities()
        let messageID = try await postVoice(admin, try await recording(Self.spoken, in: dir))
        #expect(await w.pollOnce() == .done)
        let items = try await messages(admin)
        let text = ((try #require(items.first { $0["id"] as? String == messageID }))["text"] as? String ?? "").lowercased()
        print("LIVE-TRANSCRIPT-LENGTH", text.count)
        #expect(text.contains("aufgaben") && text.contains("heute"), "transcript did not contain the spoken keywords")
        #expect(items.contains { $0["kind"] as? String == "voice_out" })
    }
}

/// Real system voice that remembers what it spoke.
final class RecordingTTS: TextToSpeech, @unchecked Sendable {
    let inner: any TextToSpeech
    private let lock = NSLock()
    private var _texts: [String] = []
    var texts: [String] { lock.withLock { _texts } }
    init(inner: any TextToSpeech) { self.inner = inner }
    var isReady: Bool { inner.isReady }
    func synthesize(_ text: String, to file: URL) async throws {
        lock.withLock { _texts.append(text) }
        try await inner.synthesize(text, to: file)
    }
}
