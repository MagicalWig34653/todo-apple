import Foundation
import Testing
import CryptoKit
@testable import TodoRunner

// MARK: Fakes

actor FakeVoiceServer: VoiceServer {
    var queue: [VoiceJob] = []
    var audio = Data("recording-bytes".utf8)
    var claimError: RunnerServerError?
    var leaseError: RunnerServerError?
    var uploadError: RunnerServerError?
    var resultError: RunnerServerError?
    var downloadError: RunnerServerError?
    var transcriptError: RunnerServerError?
    static let forwarded = VoiceBrainReply(intent: "forwarded", replyText: "Verstanden, ich habe es an das Brain weitergegeben.")
    var reply = FakeVoiceServer.forwarded
    /// Order of the calls that matter for the pipeline (shared with the fake TTS).
    nonisolated let events: VoiceLogBox
    init(events: VoiceLogBox = VoiceLogBox()) { self.events = events }
    private(set) var transcripts: [(generation: Int, text: String)] = []
    private(set) var capabilityReports: [[String]] = []
    private(set) var claimCalls = 0
    private(set) var leaseCalls: [Int] = []
    private(set) var downloads: [Int] = []
    private(set) var uploads: [Data] = []
    private(set) var results: [(generation: Int, transcript: String?, replyText: String?, errorCode: String?)] = []

    func set(audio: Data) { self.audio = audio }
    func enqueue(_ job: VoiceJob) { queue.append(job) }
    func set(claimError e: RunnerServerError?) { claimError = e }
    func set(leaseError e: RunnerServerError?) { leaseError = e }
    func set(uploadError e: RunnerServerError?) { uploadError = e }
    func set(resultError e: RunnerServerError?) { resultError = e }
    func set(downloadError e: RunnerServerError?) { downloadError = e }
    func set(transcriptError e: RunnerServerError?) { transcriptError = e }
    func set(reply r: VoiceBrainReply) { reply = r }

    func heartbeat(capabilities: [String]) async throws -> [String] { capabilityReports.append(capabilities); return capabilities }
    func claimNext() async throws -> VoiceJob? {
        claimCalls += 1
        if let claimError { throw claimError }
        return queue.isEmpty ? nil : queue.removeFirst()
    }
    func heartbeat(jobID: UUID, generation: Int) async throws -> VoiceJob {
        leaseCalls.append(generation)
        if let leaseError { throw leaseError }
        return VoiceJob(id: jobID, generation: generation, leaseUntil: Date().addingTimeInterval(60))
    }
    func downloadAudio(jobID: UUID, generation: Int) async throws -> Data {
        downloads.append(generation)
        if let downloadError { throw downloadError }
        return audio
    }
    func transcript(jobID: UUID, generation: Int, transcript: String) async throws -> VoiceBrainReply {
        events.add("transcript")
        if let transcriptError { throw transcriptError }
        transcripts.append((generation, transcript))
        return reply
    }
    var speechAudio = Data()
    var speechError: RunnerServerError?
    private(set) var speechCalls: [Int] = []
    func set(speechAudio d: Data) { speechAudio = d }
    func set(speechError e: RunnerServerError?) { speechError = e }
    func speech(jobID: UUID, generation: Int) async throws -> Data {
        speechCalls.append(generation)
        if let speechError { throw speechError }
        return speechAudio
    }
    func uploadReplyAudio(jobID: UUID, generation: Int, audio: Data, mediaType: String) async throws {
        if let uploadError { throw uploadError }
        uploads.append(audio)
    }
    func result(jobID: UUID, generation: Int, transcript: String?, replyText: String?, errorCode: String?) async throws {
        if let resultError { throw resultError }
        results.append((generation, transcript, replyText, errorCode))
    }
}

final class FakeSTT: SpeechToText, @unchecked Sendable {
    var ready = true
    var transcript = "Das ist ein geheimer Testsatz."
    var delay: Duration = .zero
    /// Keeps transcribing until this holds (bounded), so timing tests do not depend on machine load.
    var until: (@Sendable () async -> Bool)?
    var error: Error?
    private let lock = NSLock()
    private var _seen: [(path: String, existed: Bool)] = []
    var seen: [(path: String, existed: Bool)] { lock.withLock { _seen } }
    var isReady: Bool { ready }
    func transcribe(audioFile: URL) async throws -> String {
        lock.withLock { _seen.append((audioFile.path, FileManager.default.fileExists(atPath: audioFile.path))) }
        if delay != .zero { try await Task.sleep(for: delay) }
        if let until {
            let end = ContinuousClock.now + .seconds(20)
            while await !until(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        }
        if let error { throw error }
        return transcript
    }
}

final class FakeTTS: TextToSpeech, @unchecked Sendable {
    var ready = true
    var error: Error?
    private let lock = NSLock()
    private var _files: [String] = []
    var files: [String] { lock.withLock { _files } }
    var events: VoiceLogBox?
    private var _texts: [String] = []
    var texts: [String] { lock.withLock { _texts } }
    /// Texts longer than this fail like a voice that runs over the 120 s limit.
    var tooLongAbove: Int?
    private var _allowCloud: [Bool] = []
    var allowCloud: [Bool] { lock.withLock { _allowCloud } }
    var isReady: Bool { ready }
    func speak(_ text: String, to file: URL, allowCloud: Bool) async throws {
        lock.withLock { _allowCloud.append(allowCloud) }
        try await synthesize(text, to: file)
    }
    func synthesize(_ text: String, to file: URL) async throws {
        events?.add("synthesize")
        if let error { throw error }
        if let tooLongAbove, text.count > tooLongAbove {
            lock.withLock { _texts.append(text) }
            throw VoiceEngineError.replyTooLong
        }
        lock.withLock { _files.append(file.path); _texts.append(text) }
        try Data("reply-audio".utf8).write(to: file)
    }
}

final class VoiceLogBox: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var all: [String] { lock.withLock { lines } }
}

func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

func voiceJob(generation: Int = 1, audio: Data = Data("recording-bytes".utf8), checksum: String? = nil) -> VoiceJob {
    VoiceJob(generation: generation, leaseUntil: Date().addingTimeInterval(60),
             audio: VoiceAudioInfo(mediaType: "audio/mp4", size: audio.count, checksum: checksum ?? sha(audio)))
}

struct VoiceRig {
    let events = VoiceLogBox()
    let server: FakeVoiceServer
    let stt = FakeSTT()
    let tts = FakeTTS()
    let log = VoiceLogBox()
    let work: URL
    init() {
        work = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("voice-test-\(UUID().uuidString)").resolvingSymlinksInPath()
        server = FakeVoiceServer(events: events)
        tts.events = events
    }
    func worker(lease: Duration = .milliseconds(30)) -> VoiceWorker {
        var settings = VoiceWorkerSettings(workDirectory: work)
        settings.leaseInterval = lease; settings.capabilityInterval = .milliseconds(30); settings.pollInterval = .milliseconds(10)
        let log = log
        settings.log = { log.add($0) }
        return VoiceWorker(server: server, stt: stt, tts: tts, settings: settings)
    }
    func leftovers() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? [] }
    func cleanup() { try? FileManager.default.removeItem(at: work) }
}

// MARK: Tests

@Suite struct VoiceWorkerTests {
    @Test func capabilityNeedsSpeechModelAndVoice() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let worker = rig.worker()
        #expect(worker.capabilities() == ["sprache"])
        rig.stt.ready = false
        #expect(worker.capabilities() == [])
        rig.stt.ready = true; rig.tts.ready = false
        #expect(worker.capabilities() == [])
        rig.tts.ready = false; rig.stt.ready = false
        #expect(worker.capabilities() == [])
    }

    @Test func capabilityHeartbeatReportsWhatIsAvailable() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let worker = rig.worker()
        _ = await worker.reportCapabilities()
        rig.tts.ready = false
        _ = await worker.reportCapabilities()
        #expect(await rig.server.capabilityReports == [["sprache"], []])
    }

    @Test func noClaimWithoutCapability() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.stt.ready = false
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == nil)
        #expect(await rig.server.claimCalls == 0)
    }

    @Test func happyPathDeliversTranscriptServerReplyAndAudioAndCleansUp() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.enqueue(voiceJob(generation: 3))
        let outcome = await rig.worker().pollOnce()
        #expect(outcome == .done)
        let results = await rig.server.results
        #expect(results.count == 1)
        #expect(results[0].generation == 3 && results[0].transcript == rig.stt.transcript)
        #expect(results[0].replyText == FakeVoiceServer.forwarded.replyText && results[0].errorCode == nil)
        // The transcript went to /transcript first (generation-fenced); the spoken text is the server's reply.
        #expect(await rig.server.transcripts.map(\.generation) == [3])
        #expect(await rig.server.transcripts.map(\.text) == [rig.stt.transcript])
        #expect(rig.tts.texts == [FakeVoiceServer.forwarded.replyText])
        #expect(rig.events.all == ["transcript", "synthesize"], "transcript is reported before speech output")
        #expect(await rig.server.uploads == [Data("reply-audio".utf8)])
        #expect(await rig.server.downloads == [3])
        // The engine got a real file, and nothing is left behind afterwards.
        let seen = try #require(rig.stt.seen.first)
        #expect(seen.existed)
        #expect(!FileManager.default.fileExists(atPath: seen.path))
        #expect(!FileManager.default.fileExists(atPath: try #require(rig.tts.files.first)))
        #expect(rig.leftovers().isEmpty)
    }

    /// German sentences, `count` characters long (a full status answer from the server).
    static func longReply(_ count: Int) -> String {
        var text = ""
        var i = 0
        while text.count < count { i += 1; text += "Frage \(i) zur Startseite wartet auf eine Antwort. " }
        return String(text.prefix(count))
    }

    /// Review f-034eb903 B2: a long status answer (up to 4000 characters) is still spoken. The runner speaks a shortened
    /// version that fits the 120 s audio limit and says where the rest is; the channel gets the full text.
    @Test func longReplyIsSpokenShortenedWithAHintAndTheChannelGetsTheFullText() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let full = Self.longReply(4000)
        await rig.server.set(reply: VoiceBrainReply(intent: "status", replyText: full))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .done)
        let spoken = try #require(rig.tts.texts.first)
        #expect(rig.tts.texts.count == 1)
        #expect(spoken.count <= VoiceWorker.maxSpokenCharacters)
        #expect(spoken.hasSuffix(VoiceWorker.restInChannelHint))
        #expect(full.hasPrefix(spoken.dropLast(VoiceWorker.restInChannelHint.count).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(spoken.dropLast(VoiceWorker.restInChannelHint.count).trimmingCharacters(in: .whitespaces).hasSuffix("."), "cut at a sentence end")
        #expect(await rig.server.uploads.count == 1)
        #expect(await rig.server.results.first?.replyText == full)
        // A short answer is spoken unchanged.
        #expect(VoiceWorker.spokenText("Zwei Aufgaben laufen.") == "Zwei Aufgaben laufen.")
    }

    @Test func whenTheVoiceStillRunsOverTheLimitAShortHintIsSpoken() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.tts.tooLongAbove = 200
        await rig.server.set(reply: VoiceBrainReply(intent: "status", replyText: Self.longReply(900)))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .done)
        #expect(rig.tts.texts.last == VoiceWorker.tooLongHint)
        #expect(await rig.server.uploads.count == 1, "the person hears that the answer is in the channel")
        #expect(rig.leftovers().isEmpty)
    }

    /// Review f-034eb903 B1: the cloud voice is allowed only when the server says so for this reply.
    @Test(arguments: [(Bool?.some(true), true), (Bool?.some(false), false), (Bool?.none, false)])
    func cloudVoiceOnlyWithTheServersVerdict(verdict: Bool?, expected: Bool) async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.set(reply: VoiceBrainReply(intent: "status", replyText: "Zwei Aufgaben laufen.", cloudVoice: verdict))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .done)
        #expect(rig.tts.allowCloud == [expected])
    }

    /// Review f-034eb903 B7: every job logs how long each step took (numbers only, no content).
    @Test func eachJobLogsTheDurationOfEveryStep() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .done)
        let line = try #require(rig.log.all.first { $0.hasPrefix("Zeiten") })
        for part in ["Laden", "Erkennung", "Antwort", "Sprachausgabe", "Hochladen", "gesamt"] { #expect(line.contains(part), "\(line)") }
        #expect(!line.contains(rig.stt.transcript) && !line.contains(FakeVoiceServer.forwarded.replyText))
    }

    @Test func claimRaceLoserDoesNothing() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.set(claimError: .conflict("voice_job_running"))
        #expect(await rig.worker().pollOnce() == nil)
        await rig.server.set(claimError: .gone("job_ended"))
        #expect(await rig.worker().pollOnce() == nil)
        await rig.server.set(claimError: nil)  // nothing queued: 204
        #expect(await rig.worker().pollOnce() == nil)
        #expect(rig.stt.seen.isEmpty)
        #expect(await rig.server.results.isEmpty && rig.leftovers().isEmpty)
    }

    @Test func leaseHeartbeatsRunWithTheClaimedGenerationWhileWorking() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let server = rig.server
        rig.stt.until = { await server.leaseCalls.count >= 3 }
        await rig.server.enqueue(voiceJob(generation: 7))
        #expect(await rig.worker(lease: .milliseconds(40)).pollOnce() == .done)
        let beats = await rig.server.leaseCalls
        #expect(beats.count >= 3 && Set(beats) == [7])
    }

    @Test func lostLeaseStopsPublishingAndCleansUp() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.stt.delay = .seconds(5)
        await rig.server.set(leaseError: .gone("lease_lost"))
        await rig.server.enqueue(voiceJob())
        let started = Date()
        #expect(await rig.worker(lease: .milliseconds(30)).pollOnce() == .leaseLost)
        #expect(Date().timeIntervalSince(started) < 3, "the slow engine must be cancelled")
        #expect(await rig.server.results.isEmpty)
        #expect(await rig.server.uploads.isEmpty)
        #expect(rig.leftovers().isEmpty)
    }

    @Test func staleGenerationOnHeartbeatIsLeaseLossToo() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.stt.delay = .seconds(5)
        await rig.server.set(leaseError: .conflict("stale_generation"))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker(lease: .milliseconds(30)).pollOnce() == .leaseLost)
        #expect(await rig.server.results.isEmpty && rig.leftovers().isEmpty)
    }

    @Test func conflictOnResultOrUploadMeansLeaseLost() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.set(resultError: .gone("lease_lost"))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .leaseLost)
        #expect(rig.leftovers().isEmpty)

        await rig.server.set(resultError: nil)
        await rig.server.set(uploadError: .conflict("stale_generation"))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .leaseLost)
        #expect(await rig.server.results.isEmpty, "no result after a fenced upload")
        #expect(rig.leftovers().isEmpty)
    }

    @Test func downloadFencedOrNetworkDown() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.set(downloadError: .gone("lease_lost"))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .leaseLost)
        await rig.server.set(downloadError: .transport("offline"))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .undelivered)
        #expect(rig.stt.seen.isEmpty && rig.leftovers().isEmpty)
    }

    @Test func engineFailureIsReportedAsErrorCodeAndFilesAreRemoved() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.stt.error = VoiceEngineError.engineUnavailable
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .reportedFailure("transcription_failed"))
        let result = try #require(await rig.server.results.first)
        #expect(result.errorCode == "transcription_failed" && result.transcript == nil && result.replyText == nil)
        #expect(!FileManager.default.fileExists(atPath: try #require(rig.stt.seen.first).path))
        #expect(rig.leftovers().isEmpty)
    }

    @Test func transcriptCallFailureIsReportedAndFencingIsLeaseLoss() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.set(transcriptError: .http(500, ""))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .reportedFailure("reply_failed"))
        #expect(rig.tts.texts.isEmpty && rig.leftovers().isEmpty)

        await rig.server.set(transcriptError: .gone("lease_lost"))
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .leaseLost)
        #expect(await rig.server.results.count == 1, "no second result after fencing")
        #expect(rig.tts.texts.isEmpty && rig.leftovers().isEmpty)
    }

    /// Class C ("lösche Projekt X"): the server refuses, the runner only speaks the refusal and reports it. The voice API is the
    /// only thing the worker can call, so nothing else (no agent job, no shell) can be triggered by voice.
    @Test func refusedClassCOnlySpeaksTheRefusal() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.stt.transcript = "Lösche das Projekt Garten"
        let refusal = VoiceBrainReply(intent: "refused", replyText: "Das mache ich per Sprache nicht. Bitte in der App.")
        await rig.server.set(reply: refusal)
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .done)
        #expect(rig.tts.texts == [refusal.replyText])
        let result = try #require(await rig.server.results.first)
        #expect(result.replyText == refusal.replyText && result.transcript == rig.stt.transcript)
        #expect(rig.events.all == ["transcript", "synthesize"])
    }

    @Test func corruptDownloadIsRejectedBeforeAnyEngineSeesIt() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.enqueue(voiceJob(checksum: String(repeating: "0", count: 64)))
        #expect(await rig.worker().pollOnce() == .reportedFailure("audio_corrupt"))
        #expect(rig.stt.seen.isEmpty && rig.leftovers().isEmpty)
    }

    @Test func missingSynthesisStillDeliversTextOnly() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.tts.error = VoiceEngineError.synthesisFailed("x")
        await rig.server.enqueue(voiceJob())
        #expect(await rig.worker().pollOnce() == .done)
        #expect(await rig.server.uploads.isEmpty)
        let result = try #require(await rig.server.results.first)
        #expect(result.replyText == FakeVoiceServer.forwarded.replyText)
        #expect(rig.leftovers().isEmpty)
    }

    @Test func logsNeverContainTranscriptsOrReplyTexts() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        rig.stt.transcript = "STRENGGEHEIMER-SATZ-4711"
        await rig.server.enqueue(voiceJob())
        _ = await rig.worker().pollOnce()
        rig.stt.error = VoiceEngineError.engineUnavailable
        await rig.server.enqueue(voiceJob())
        _ = await rig.worker().pollOnce()
        let joined = rig.log.all.joined(separator: "\n")
        #expect(!rig.log.all.isEmpty)
        #expect(!joined.contains("STRENGGEHEIMER") && !joined.contains(FakeVoiceServer.forwarded.replyText))
    }

    @Test func startupSweepRemovesLeftoversOfACrash() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let stale = rig.work.appendingPathComponent("old-job-1")
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: stale.appendingPathComponent("in.m4a"))
        await rig.worker().sweepWorkDirectory()
        #expect(rig.leftovers().isEmpty)
    }

    @Test func runLoopReportsCapabilitiesAndWorksQueuedJobs() async {
        let rig = VoiceRig(); defer { rig.cleanup() }
        await rig.server.enqueue(voiceJob())
        let worker = rig.worker()
        let task = Task { await worker.runLoop() }
        let done = await eventually { await rig.server.results.count == 1 }
        task.cancel()
        await task.value
        #expect(done)
        #expect(await rig.server.capabilityReports.first == ["sprache"])
        #expect(rig.leftovers().isEmpty)
    }
}

// MARK: Network guard

/// Records every request that reaches the "network"; answers like the voice API of a user's server.
final class VoiceGuardProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requests: [URLRequest] = []
    /// Request bodies in the order of `requests` (read from the body stream; empty for upload tasks and GET).
    nonisolated(unsafe) static var bodies: [Data] = []
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var body = Data("{}".utf8)
    /// Answers by path suffix (first match), otherwise `body`.
    nonisolated(unsafe) static var routes: [(suffix: String, body: Data)] = []
    static func reset(status: Int = 200, body: Data = Data("{}".utf8)) {
        requests = []; bodies = []; routes = []; self.status = status; self.body = body
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests.append(request)
        Self.bodies.append(Self.read(request))
        let path = request.url?.path ?? ""
        let answer = Self.routes.first { path.hasSuffix($0.suffix) }?.body ?? Self.body
        let status = path.hasSuffix("/claim") && answer.isEmpty ? 204 : Self.status
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static func read(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open(); defer { stream.close() }
        var data = Data(); var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(buffer, count: n) }
        return data
    }
    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [VoiceGuardProtocol.self]
        return URLSession(configuration: configuration)
    }
}

@Suite(.serialized) struct VoiceNetworkTests {
    let base = URL(string: "https://todo.example/")!
    func server(status: Int = 200, body: String = "{}") -> URLSessionVoiceServer {
        VoiceGuardProtocol.reset(status: status, body: Data(body.utf8))
        return URLSessionVoiceServer(baseURL: base, token: "device-token", session: VoiceGuardProtocol.session)
    }

    @Test func requestShapesFollowTheContract() async throws {
        let s = server(body: #"{"capabilities":["sprache"]}"#)
        let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        #expect(try await s.heartbeat(capabilities: ["sprache"]) == ["sprache"])
        VoiceGuardProtocol.body = Data(#"{"id":"11111111-1111-1111-1111-111111111111","state":"claimed","generation":4,"messageID":"22222222-2222-2222-2222-222222222222","attachmentID":"33333333-3333-3333-3333-333333333333","leaseUntil":"2026-11-13T12:00:00.500Z","audio":{"mediaType":"audio/mp4","size":3,"checksum":"abc"}}"#.utf8)
        let job = try #require(try await s.claimNext())
        #expect(job.generation == 4 && job.audio?.size == 3)
        _ = try await s.heartbeat(jobID: id, generation: 4)
        _ = try await s.downloadAudio(jobID: id, generation: 4)
        VoiceGuardProtocol.routes = [("/transcript", Data(#"{"intent":"status","replyText":"Zwei Aufgaben laufen."}"#.utf8))]
        #expect(try await s.transcript(jobID: id, generation: 4, transcript: "wie steht es") == VoiceBrainReply(intent: "status", replyText: "Zwei Aufgaben laufen."))
        VoiceGuardProtocol.routes = []
        try await s.uploadReplyAudio(jobID: id, generation: 4, audio: Data("a".utf8), mediaType: "audio/mp4")
        try await s.result(jobID: id, generation: 4, transcript: "t", replyText: "r", errorCode: nil)
        let seen = VoiceGuardProtocol.requests
        #expect(seen.map { "\($0.httpMethod!) \($0.url!.path)" } == [
            "POST /v1/runner/voice/heartbeat", "POST /v1/runner/voice/claim",
            "POST /v1/runner/voice/jobs/11111111-1111-1111-1111-111111111111/heartbeat",
            "GET /v1/runner/voice/jobs/11111111-1111-1111-1111-111111111111/audio",
            "POST /v1/runner/voice/jobs/11111111-1111-1111-1111-111111111111/transcript",
            "PUT /v1/runner/voice/jobs/11111111-1111-1111-1111-111111111111/reply-audio",
            "POST /v1/runner/voice/jobs/11111111-1111-1111-1111-111111111111/result"])
        #expect(seen.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer device-token" })
        #expect(seen[3].url?.query == "generation=4" && seen[5].url?.query == "generation=4")
        let transcriptBody = try #require(JSONSerialization.jsonObject(with: VoiceGuardProtocol.bodies[4]) as? [String: Any])
        #expect(transcriptBody["generation"] as? Int == 4 && transcriptBody["transcript"] as? String == "wie steht es")
        #expect(seen[5].value(forHTTPHeaderField: "Content-Type") == "audio/mp4")
    }

    @Test func noContentMeansNoJobAndFencingStatusesAreMapped() async throws {
        let s = server(body: "")
        #expect(try await s.claimNext() == nil)
        let id = UUID()
        for (status, expected) in [(409, RunnerServerError.conflict("")), (410, .gone("")), (404, .notFound), (401, .unauthorized)] {
            let failing = server(status: status, body: "{}")
            await #expect(throws: expected) { try await failing.heartbeat(jobID: id, generation: 1) }
        }
    }

    /// The whole job goes through a real `URLSessionVoiceServer`; every request must go to the user's server and to nothing else.
    @Test func jobProcessingTouchesOnlyTheUsersServer() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let audio = Data("recording-bytes".utf8)
        VoiceGuardProtocol.reset(body: Self.claimed(audio))
        VoiceGuardProtocol.routes = [("/transcript", Data(#"{"intent":"forwarded","replyText":"Verstanden."}"#.utf8))]
        let server = URLSessionVoiceServer(baseURL: URL(string: "https://todo.example/")!, token: "t", session: VoiceGuardProtocol.session)
        var settings = VoiceWorkerSettings(workDirectory: rig.work); settings.leaseInterval = .seconds(30)
        // The audio download returns the JSON above, so serve the right bytes for that one path.
        let worker = VoiceWorker(server: GuardedAudio(inner: server, audio: audio), stt: rig.stt, tts: rig.tts, settings: settings)
        #expect(await worker.pollOnce() == .done)
        let hosts = Set(VoiceGuardProtocol.requests.compactMap { $0.url?.host })
        #expect(hosts == ["todo.example"])
        #expect(VoiceGuardProtocol.requests.allSatisfy { $0.url!.path.hasPrefix("/v1/runner/voice/") })
    }

    static func claimed(_ audio: Data) -> Data {
        Data(#"{"id":"11111111-1111-1111-1111-111111111111","state":"claimed","generation":2,"messageID":"22222222-2222-2222-2222-222222222222","attachmentID":"33333333-3333-3333-3333-333333333333","audio":{"mediaType":"audio/mp4","size":\#(audio.count),"checksum":"\#(sha(audio))"}}"#.utf8)
    }

    /// With the optional OpenAI voice: the cloud receives exactly the server's reply text as JSON, never the recording or the
    /// transcript; every other request goes to the user's server. Real `URLSessionVoiceServer`, real `OpenAITextToSpeech`
    /// (its PCM answer is encoded to M4A locally) and the real cost cap.
    @Test func cloudVoiceGetsOnlyTheReplyTextAndNeverAudioOrTranscript() async throws {
        let rig = VoiceRig(); defer { rig.cleanup() }
        let audio = Data("recording-bytes-UNIQUE-4711".utf8)
        rig.stt.transcript = "GEHEIMES-TRANSKRIPT-0815"
        let reply = "Zwei Aufgaben laufen, eine Frage ist offen."
        VoiceGuardProtocol.reset(body: Self.claimed(audio))
        VoiceGuardProtocol.routes = [("/transcript", Data(#"{"intent":"status","replyText":"\#(reply)","cloudVoice":true}"#.utf8)),
                                     ("/v1/audio/speech", pcmTone(seconds: 0.5))]
        let session = VoiceGuardProtocol.session
        let server = URLSessionVoiceServer(baseURL: URL(string: "https://todo.example/")!, token: "t", session: session)
        let config = CloudTTSConfig()
        let tts = CappedCloudTextToSpeech(cloud: OpenAITextToSpeech(config: config, apiKey: "sk-test", session: session), local: rig.tts,
                                          ledger: VoiceUsageLedger(directory: rig.work.appendingPathComponent("state")), config: config)
        var settings = VoiceWorkerSettings(workDirectory: rig.work.appendingPathComponent("work")); settings.leaseInterval = .seconds(30)
        let worker = VoiceWorker(server: GuardedAudio(inner: server, audio: audio), stt: rig.stt, tts: tts, settings: settings)
        #expect(await worker.pollOnce() == .done)

        let requests = VoiceGuardProtocol.requests
        #expect(Set(requests.compactMap { $0.url?.host }) == ["todo.example", "api.openai.com"])
        let cloud = requests.indices.filter { requests[$0].url?.host == "api.openai.com" }
        #expect(cloud.count == 1)
        let index = try #require(cloud.first)
        #expect(requests[index].value(forHTTPHeaderField: "Authorization") == "Bearer sk-test")
        let body = try #require(JSONSerialization.jsonObject(with: VoiceGuardProtocol.bodies[index]) as? [String: Any])
        #expect(body["input"] as? String == reply && body["response_format"] as? String == "pcm")
        #expect(Set(body.keys) == ["model", "voice", "input", "response_format"])
        for data in VoiceGuardProtocol.bodies {
            #expect(data.range(of: audio) == nil, "the recording is never uploaded anywhere")
        }
        #expect(VoiceGuardProtocol.bodies[index].range(of: Data(rig.stt.transcript.utf8)) == nil)
        #expect(rig.tts.texts.isEmpty, "the local voice was not needed")
        #expect((try? FileManager.default.contentsOfDirectory(atPath: rig.work.appendingPathComponent("work").path))?.isEmpty ?? true)
    }

    @Test func externalEnginesMustBeOnLoopback() throws {
        #expect(throws: VoiceEngineError.notLoopback("voice.example.com")) {
            try HTTPSpeechToText(endpoint: URL(string: "https://voice.example.com")!, apiKey: "k")
        }
        #expect(throws: VoiceEngineError.notLoopback("192.168.1.20")) {
            try HTTPSpeechToText(endpoint: URL(string: "http://192.168.1.20:8080")!, apiKey: "k")
        }
        _ = try HTTPSpeechToText(endpoint: URL(string: "http://127.0.0.1:8080")!, apiKey: "k")
        _ = try HTTPSpeechToText(endpoint: URL(string: "http://localhost:8080")!, apiKey: "k")
    }

    @Test func voiceConfigRoundTripsAndDefaultsToWhisperKit() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("voice-config-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(!VoiceConfig.exists(in: dir))
        try VoiceConfig(modelFolder: "/models/x").save(to: dir)
        let loaded = try VoiceConfig.load(from: dir)
        #expect(loaded.engine == .whisperKit && loaded.model == VoiceConfig.defaultModel && loaded.modelFolder == "/models/x")
    }
}

/// Wraps a real `URLSessionVoiceServer` but returns real audio bytes for the download (the guard protocol answers JSON for all paths).
struct GuardedAudio: VoiceServer {
    let inner: URLSessionVoiceServer
    let audio: Data
    func heartbeat(capabilities: [String]) async throws -> [String] { try await inner.heartbeat(capabilities: capabilities) }
    func claimNext() async throws -> VoiceJob? { try await inner.claimNext() }
    func heartbeat(jobID: UUID, generation: Int) async throws -> VoiceJob { try await inner.heartbeat(jobID: jobID, generation: generation) }
    func downloadAudio(jobID: UUID, generation: Int) async throws -> Data {
        _ = try await inner.downloadAudio(jobID: jobID, generation: generation)  // the request itself still goes through the guard
        return audio
    }
    func transcript(jobID: UUID, generation: Int, transcript: String) async throws -> VoiceBrainReply {
        try await inner.transcript(jobID: jobID, generation: generation, transcript: transcript)
    }
    func speech(jobID: UUID, generation: Int) async throws -> Data { try await inner.speech(jobID: jobID, generation: generation) }
    func uploadReplyAudio(jobID: UUID, generation: Int, audio: Data, mediaType: String) async throws {
        try await inner.uploadReplyAudio(jobID: jobID, generation: generation, audio: audio, mediaType: mediaType)
    }
    func result(jobID: UUID, generation: Int, transcript: String?, replyText: String?, errorCode: String?) async throws {
        try await inner.result(jobID: jobID, generation: generation, transcript: transcript, replyText: replyText, errorCode: errorCode)
    }
}

/// Raw 16-bit little-endian mono PCM at 24 kHz (OpenAI `response_format: pcm`): a quiet 440 Hz tone.
func pcmTone(seconds: Double, rate: Double = 24_000) -> Data {
    var data = Data()
    for i in 0..<Int(seconds * rate) {
        var sample = Int16(sin(Double(i) * 2 * .pi * 440 / rate) * 3000).littleEndian
        withUnsafeBytes(of: &sample) { data.append(contentsOf: $0) }
    }
    return data
}
