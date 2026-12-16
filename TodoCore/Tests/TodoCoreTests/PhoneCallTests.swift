import Foundation
import Network
import XCTest
@testable import TodoCore

private let itemID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
private let callID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

private func event(_ json: String) -> PhoneServerEvent { PhoneServerEvent.decode(Data(json.utf8))! }

private let itemJSON = """
{"type":"item","kind":"question","id":"11111111-1111-1111-1111-111111111111","project":"Todolino","task":"Entschlacken",
 "text":"Welche Variante?","options":[{"key":"A","label":"Entschlacken (Empfehlung)"},{"key":"B","label":"So lassen"}],"recommended":"A","blocking":true,"position":1,"total":3}
"""

final class PhoneProtocolTests: XCTestCase {
    func testItemKeepsServerOrderLettersAndRecommendation() throws {
        guard case let .item(item) = event(itemJSON) else { return XCTFail("kein Eintrag") }
        XCTAssertEqual(item.options.map(\.letter), ["A", "B"])
        XCTAssertEqual(item.options.map(\.label), ["Entschlacken (Empfehlung)", "So lassen"])
        XCTAssertEqual(item.recommended, "A")
        XCTAssertEqual([item.position, item.total], [1, 3])
        XCTAssertEqual(item.project, "Todolino")
    }

    /// Field names as the server sends them (AgendaItemDTO, server commit b4d7dfd4).
    func testServerFieldNames() {
        let review = #"{"type":"item","kind":"review","id":"11111111-1111-1111-1111-111111111111","project":"P","task":"K","text":"T","options":[{"key":"A","label":"Annehmen"},{"key":"B","label":"Änderungen anfordern"}],"blocking":false,"position":2,"total":2}"#
        guard case let .item(item) = event(review) else { return XCTFail() }
        XCTAssertEqual(item.options.map(\.letter), ["A", "B"])
        XCTAssertNil(item.recommended)
        XCTAssertFalse(item.blocking)
        guard case let .item(first) = event(itemJSON) else { return XCTFail() }
        XCTAssertTrue(first.blocking)
    }

    func testClientMessages() throws {
        func object(_ m: PhoneClientMessage) throws -> [String: AnyHashable] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: m.json) as? [String: AnyHashable])
        }
        XCTAssertEqual(try object(.control(.next)), ["type": "control", "action": "next"])
        XCTAssertEqual(try object(.control(.later)), ["type": "control", "action": "later"])
        XCTAssertEqual(try object(.control(.explain)), ["type": "control", "action": "explain"])
        XCTAssertEqual(try object(.mute(true)), ["type": "mute", "on": true])
        XCTAssertEqual(try object(.audio(Data([1, 2]))), ["type": "audio", "audio": "AQI="])
        XCTAssertEqual(try object(.end), ["type": "end"])
    }

    func testProposalIsOnlySavedAfterSavedEvent() {
        var state = PhoneCallState()
        state.apply(event(itemJSON))
        state.apply(event(#"{"type":"proposed","confirm":"Also A, Entschlacken, richtig?"}"#))
        XCTAssertEqual(state.proposal, "Also A, Entschlacken, richtig?")
        XCTAssertEqual(state.savedCount, 0)
        let saved = event(#"{"type":"saved","kind":"question","id":"11111111-1111-1111-1111-111111111111","answer":"Entschlacken"}"#)
        state.apply(saved)
        state.apply(saved)
        XCTAssertNil(state.proposal)
        XCTAssertEqual(state.savedCount, 1, "doppelt gemeldet zählt einmal")
    }

    func testStatesLaterSummaryAndUsage() {
        var state = PhoneCallState()
        XCTAssertEqual(state.phase, .connecting)
        for (code, phase) in [("Z2", PhonePhase.listening), ("Z3", .speaking), ("Z4", .waiting), ("Z5", .speaking),
                              ("Z6", .listening), ("Z10", .reconnecting), ("Z11", .ended)] {
            state = PhoneCallState()
            state.apply(.state(code))
            XCTAssertEqual(state.phase, phase, code)
        }
        state = PhoneCallState()
        state.apply(event(itemJSON))
        state.apply(event(#"{"type":"later","kind":"question","id":"11111111-1111-1111-1111-111111111111"}"#))
        XCTAssertEqual(state.laterCount, 1)
        state.apply(event(#"{"type":"usage","usedCents":410,"limitCents":500,"warning":true,"reached":false,"label":"4,10 € von 5 €"}"#))
        XCTAssertEqual(state.usage?.remainingCents, 90)
        state.apply(event(#"{"type":"summary","text":"1 beantwortet, 1 später."}"#))
        state.apply(event(#"{"type":"ended","reason":"person"}"#))
        XCTAssertEqual(state.summary, "1 beantwortet, 1 später.")
        XCTAssertEqual(state.endReason, "person")
        XCTAssertEqual(state.phase, .ended)
        state.apply(.state("Z2"))
        XCTAssertEqual(state.phase, .ended, "ein beendetes Gespräch lebt nicht wieder auf")
    }
}

// MARK: Free conversation

final class PhoneAnswerTests: XCTestCase {
    func testAnswerTextOfAFreeQuestionStaysUntilTheNextEntry() {
        var state = PhoneCallState()
        state.apply(event(#"{"type":"answer","text":"Zwei Karten laufen."}"#))
        XCTAssertEqual(state.answer, "Zwei Karten laufen.")
        state.apply(event(itemJSON))
        XCTAssertNil(state.answer)
    }

    func testTheAnswerCarriesTheHeardSentenceAndGivesWayToAProposal() {
        var state = PhoneCallState()
        state.apply(event(itemJSON))
        state.apply(event(#"{"type":"answer","text":"Zwei Karten laufen.","question":"Wie steht es?"}"#))
        XCTAssertEqual(state.question, "Wie steht es?")
        state.apply(event(#"{"type":"proposed","confirm":"A, richtig?"}"#))
        XCTAssertNil(state.answer)
    }
}

// MARK: Test doubles

private actor FakeStream: PhoneStream {
    private(set) var sent: [PhoneClientMessage] = []
    private var queue: [Result<PhoneServerEvent, any Error>] = []
    private var waiter: CheckedContinuation<PhoneServerEvent, any Error>?
    private(set) var closed = false

    func push(_ result: Result<PhoneServerEvent, any Error>) {
        if let waiter { self.waiter = nil; waiter.resume(with: result) } else { queue.append(result) }
    }
    func send(_ message: PhoneClientMessage) async throws {
        sent.append(message)
        if message == .end {
            push(.success(.summary("1 beantwortet.")))
            push(.success(.state("Z11")))
            push(.success(.ended("person")))
        }
    }
    func receive() async throws -> PhoneServerEvent {
        if !queue.isEmpty { return try queue.removeFirst().get() }
        if closed { throw CancellationError() }
        return try await withCheckedThrowingContinuation { waiter = $0 }
    }
    func close() async {
        closed = true
        waiter?.resume(throwing: CancellationError()); waiter = nil
    }
}

private actor FakeBackend: PhoneBackend {
    var calls: [String] = []
    var streams: [FakeStream]
    var startError: APIError?
    init(streams: [FakeStream], startError: APIError? = nil) { self.streams = streams; self.startError = startError }
    func startPhoneCall(focus: PhoneFocus?, callID _: UUID?) async throws -> PhoneStart {
        if let startError { throw startError }
        calls.append("start")
        return PhoneStart(id: callID, streamPath: "/v1/voice/conversations/x/stream")
    }
    func openPhoneStream(_ path: String) async throws -> any PhoneStream {
        calls.append("open")
        guard !streams.isEmpty else { throw APIError.transport("offline") }
        return streams.removeFirst()
    }
    func proposePhoneAnswer(call: UUID, kind: String, item: UUID, option: String?, text: String?) async throws -> String {
        calls.append("propose \(kind) \(option ?? "-") \(text ?? "-")")
        return "Also \(option ?? text ?? ""), richtig?"
    }
    func confirmPhoneAnswer(call: UUID, kind: String, item: UUID) async throws { calls.append("confirm") }
    func endPhoneCall(_ id: UUID) async throws { calls.append("end") }
    var reports: [PhoneTurnTiming] = []
    func reportPhoneTurn(call: UUID, timing: PhoneTurnTiming) async throws { reports.append(timing) }
}

@MainActor private final class FakeAudio: PhoneAudio {
    var onChunk: (@Sendable (Data) -> Void)?
    var played: [Data] = []
    var flushes = 0
    var stopped = false
    var denied = false
    func start(onChunk: @escaping @Sendable (Data) -> Void) async throws {
        if denied { throw PhoneFailure.microphone }
        self.onChunk = onChunk
    }
    func play(_ pcm: Data) { played.append(pcm) }
    func flush() { flushes += 1 }
    func stop() { stopped = true }
}

/// Abnahme f-5ba5a096 (B3, B7): limit reached is visible, a call that never started is told apart.
@MainActor final class PhoneLimitAndStartFailureTests: XCTestCase {
    func testLimitReachedByUsageOrEndReason() {
        var state = PhoneCallState()
        XCTAssertFalse(state.limitReached)
        state.apply(.usage(PhoneUsage(usedCents: 410, limitCents: 500, warning: true)))
        XCTAssertFalse(state.limitReached)
        state.apply(.usage(PhoneUsage(usedCents: 500, limitCents: 500, warning: true, reached: true)))
        XCTAssertTrue(state.limitReached)
        var ended = PhoneCallState()
        ended.apply(.ended("grenze"))
        XCTAssertTrue(ended.limitReached)
    }

    func testOnlyFailuresBeforeTheCallCountAsStartFailure() {
        XCTAssertTrue([PhoneFailure.notAllowed, .noRoute, .serverTooOld, .microphone, .unreachable].allSatisfy(\.preventsStart))
        XCTAssertFalse(PhoneFailure.disconnected.preventsStart)
        XCTAssertFalse(PhoneFailure.actionFailed.preventsStart)
    }
}

/// Abnahme f-5ba5a096 Runde 2 (N10): the month's state is read before any call.
/// 0612 (AB95EE20): a retry is offered after a failed call, except where it cannot help.
final class PhoneRetryTests: XCTestCase {
    func testRetryOnlyWhereItCanHelp() {
        for failure in [PhoneFailure.unreachable, .refused(code: 502), .streamBlocked(code: 521), .provider, .disconnected, .microphone, .noRoute] {
            XCTAssertTrue(failure.canRetry, "\(failure)")
        }
        for failure in [PhoneFailure.signedOut, .notAllowed, .serverTooOld] { XCTAssertFalse(failure.canRetry, "\(failure)") }
    }
}

final class PhoneAccountTests: XCTestCase {
    func testDecodesRightUsageAndWhoRaisesTheLimit() throws {
        let json = #"{"allowed":true,"usage":{"usedCents":500,"limitCents":500,"warning":true,"reached":true,"label":"5 € von 5 €"},"limitManagedBy":"Kim"}"#
        let account = try JSONDecoder().decode(PhoneAccount.self, from: Data(json.utf8))
        XCTAssertTrue(account.allowed)
        XCTAssertEqual(account.usage?.reached, true)
        XCTAssertEqual(account.limitManagedBy, "Kim")
    }

    func testWithoutTheRightThereIsNoUsage() throws {
        let account = try JSONDecoder().decode(PhoneAccount.self, from: Data(#"{"allowed":false}"#.utf8))
        XCTAssertNil(account.usage)
        XCTAssertNil(account.limitManagedBy)
    }
}

@MainActor final class PhoneCallTests: XCTestCase {
    private func wait(_ what: String, _ condition: () async -> Bool) async {
        for _ in 0..<400 { if await condition() { return }; try? await Task.sleep(for: .milliseconds(5)) }
        XCTFail("Zeit abgelaufen: \(what)")
    }

    private func running() async -> (PhoneCall, FakeBackend, FakeStream, FakeAudio) {
        let stream = FakeStream(), audio = FakeAudio()
        let backend = FakeBackend(streams: [stream])
        let call = PhoneCall(backend: backend, audio: audio)
        await call.start()
        await stream.push(.success(.state("Z2")))
        await stream.push(.success(event(itemJSON)))
        await wait("Eintrag") { call.state.item != nil }
        return (call, backend, stream, audio)
    }

    func testAudioFlowsBothWaysAndStopDiscardsPlayback() async {
        let (call, _, stream, audio) = await running()
        audio.onChunk?(Data([7]))
        await wait("Ton gesendet") { await stream.sent.contains(.audio(Data([7]))) }
        await stream.push(.success(.audio(Data([9]))))
        await stream.push(.success(.stop))
        await wait("Stopp") { audio.flushes == 1 }
        XCTAssertEqual(audio.played, [Data([9])])
        await call.toggleMute()
        XCTAssertTrue(call.state.muted)
        audio.onChunk?(Data([8]))
        try? await Task.sleep(for: .milliseconds(50))
        let sent = await stream.sent
        XCTAssertFalse(sent.contains(.audio(Data([8]))), "stumm schickt nichts")
        XCTAssertTrue(sent.contains(.mute(true)))
        await call.end()
    }

    func testControlButtonsGoToServer() async {
        let (call, _, stream, _) = await running()
        await call.control(.next); await call.control(.later); await call.control(.explain)
        let sent = await stream.sent
        XCTAssertEqual(sent, [.control(.next), .control(.later), .control(.explain)])
        await call.end()
    }

    func testOptionIsSavedOnlyAfterYes() async {
        let (call, backend, _, _) = await running()
        await call.choose("A")
        XCTAssertEqual(call.state.proposal, "Also A, richtig?")
        var calls = await backend.calls
        XCTAssertFalse(calls.contains("confirm"))
        await call.confirm()
        calls = await backend.calls
        XCTAssertEqual(calls.suffix(2), ["propose question A -", "confirm"])
        XCTAssertEqual(call.state.savedCount, 1)
        XCTAssertNil(call.state.proposal)
        await call.end()
    }

    func testFreeTextAndNoDiscardsProposal() async {
        let (call, backend, _, _) = await running()
        await call.answer("  Beides erst nächste Woche ")
        call.reject()
        await call.confirm()
        let calls = await backend.calls
        XCTAssertEqual(calls.last, "propose question - Beides erst nächste Woche")
        XCTAssertEqual(call.state.savedCount, 0)
        await call.end()
    }

    func testEndKeepsSummaryAndReleasesEverything() async {
        let (call, backend, stream, audio) = await running()
        await call.end()
        XCTAssertEqual(call.state.phase, .ended)
        XCTAssertEqual(call.state.summary, "1 beantwortet.")
        XCTAssertTrue(audio.stopped)
        let calls = await backend.calls, closed = await stream.closed
        XCTAssertEqual(calls.last, "end")
        XCTAssertTrue(closed)
    }

    /// The server sends summary, state, then `ended`: the reason must survive.
    func testLimitReasonArrivesAfterFinalState() async {
        let (call, _, stream, audio) = await running()
        await stream.push(.success(.summary("S")))
        await stream.push(.success(.state("Z8")))
        await stream.push(.success(.ended("grenze")))
        await wait("Grund") { call.state.endReason == "grenze" }
        await wait("freigegeben") { audio.stopped }
        XCTAssertNil(call.failure)
    }

    /// Card 6135A4BD: an answered call starts the conversation itself, the screen's `.task` then only joins it.
    func testASecondStartJoinsTheFirst() async {
        let backend = FakeBackend(streams: [FakeStream(), FakeStream()])
        let call = PhoneCall(backend: backend, audio: FakeAudio())
        async let first: Void = call.start()
        async let second: Void = call.start()
        _ = await (first, second)
        await call.start()
        let calls = await backend.calls
        XCTAssertEqual(calls, ["start", "open"])
        await call.end()
    }

    /// Card 6135A4BD: CallKit's call ends with the conversation, however it ends, and only once.
    func testOnEndFiresOnceHoweverTheCallEnds() async {
        var ended = 0
        let (hungUp, _, _, _) = await running()
        hungUp.onEnd = { ended += 1 }
        await hungUp.end()
        await hungUp.end()
        XCTAssertEqual(ended, 1, "hung up")

        let (byServer, _, stream, _) = await running()
        byServer.onEnd = { ended += 1 }
        await stream.push(.success(.ended("person")))
        await wait("Ende vom Server") { ended == 2 }
        await byServer.end()
        XCTAssertEqual(ended, 2, "ended by the server")

        let failing = PhoneCall(backend: FakeBackend(streams: [], startError: .notFound), audio: FakeAudio())
        failing.onEnd = { ended += 1 }
        await failing.start()
        XCTAssertEqual(ended, 3, "never started")
    }

    func testStartFailuresAreExplained() async {
        for (error, failure) in [(APIError.forbidden(reason: "voice_not_allowed"), PhoneFailure.notAllowed),
                                 (.conflict(reason: "no_route"), .noRoute), (.notFound, .serverTooOld),
                                 (.transport("x"), .unreachable),
                                 // 0612 (AB95EE20): an answer with an error is not „Server nicht erreichbar“.
                                 (.server(status: 500, reason: nil), .refused(code: 500)),
                                 (.server(status: 502, reason: nil), .refused(code: 502)),
                                 (.unauthorized(reason: nil), .signedOut),
                                 (.decoding("x"), .refused(code: nil))] {
            let call = PhoneCall(backend: FakeBackend(streams: [], startError: error), audio: FakeAudio())
            await call.start()
            XCTAssertEqual(call.failure, failure)
            XCTAssertEqual(call.state.phase, .ended)
        }
    }

    func testNoMicrophoneStartsNoCallOnServer() async {
        let audio = FakeAudio(); audio.denied = true
        let backend = FakeBackend(streams: [FakeStream()])
        let call = PhoneCall(backend: backend, audio: audio)
        await call.start()
        XCTAssertEqual(call.failure, .microphone)
        let calls = await backend.calls
        XCTAssertEqual(calls, [])
    }

    func testDroppedConnectionReconnectsThenGivesUp() async {
        let first = FakeStream(), second = FakeStream()
        let call = PhoneCall(backend: FakeBackend(streams: [first, second]), audio: FakeAudio(), retryDelay: .milliseconds(5))
        await call.start()
        await first.push(.success(.state("Z2")))
        await first.push(.failure(APIError.transport("weg")))
        await second.push(.success(.state("Z5")))
        await wait("wieder da") { call.state.phase == .speaking }
        await second.push(.failure(APIError.transport("weg")))
        await wait("aufgegeben") { call.state.phase == .ended }
        XCTAssertEqual(call.failure, .disconnected)
    }
}

/// 0612 (AB95EE20): Lino saw only „Keine Verbindung“ whatever failed. Each step now says what failed.
@MainActor final class PhoneFailureDiagnosisTests: XCTestCase {
    private func wait(_ what: String, _ condition: () async -> Bool) async {
        for _ in 0..<600 { if await condition() { return }; try? await Task.sleep(for: .milliseconds(5)) }
        XCTFail("Zeit abgelaufen: \(what)")
    }

    func testRefusedHandshakeWithTheStatusOfTheProxyEndsAtOnceWithItsCode() async {
        for status in [401, 403, 404] {
            let stream = FakeStream()
            let backend = FakeBackend(streams: [stream])
            let call = PhoneCall(backend: backend, audio: FakeAudio(), retryDelay: .milliseconds(5))
            await call.start()
            await stream.push(.failure(PhoneStreamError.handshake(status: status)))
            await wait("Abbruch \(status)") { call.state.phase == .ended }
            XCTAssertEqual(call.failure, .streamBlocked(code: status))
            XCTAssertTrue(call.failure?.preventsStart == true, "ein Gespräch, das nie begann, zeigt das Blatt")
            let calls = await backend.calls
            XCTAssertEqual(calls, ["start", "open", "end"], "kein Wiederholen bei \(status), es hilft nicht")
        }
    }

    func testProxyErrorsAreRetriedThenReportedAsBlockedChannelNotAsDrop() async {
        let streams = (0..<6).map { _ in FakeStream() }
        for s in streams { await s.push(.failure(PhoneStreamError.handshake(status: 503))) }
        let call = PhoneCall(backend: FakeBackend(streams: streams), audio: FakeAudio(), retryDelay: .milliseconds(5))
        await call.start()
        await wait("aufgegeben") { call.state.phase == .ended }
        XCTAssertEqual(call.failure, .streamBlocked(code: 503))
    }

    func testChannelThatNeverSaidAnythingIsBlockedNotDisconnected() async {
        let streams = (0..<6).map { _ in FakeStream() }
        for s in streams { await s.push(.failure(APIError.transport("weg"))) }
        let call = PhoneCall(backend: FakeBackend(streams: streams), audio: FakeAudio(), retryDelay: .milliseconds(5))
        await call.start()
        await wait("aufgegeben") { call.state.phase == .ended }
        XCTAssertEqual(call.failure, .streamBlocked(code: nil))
    }

    func testServerThatCannotReachOpenAIEndsWithAReasonThePersonSees() async {
        let stream = FakeStream()
        let call = PhoneCall(backend: FakeBackend(streams: [stream]), audio: FakeAudio())
        await call.start()
        await stream.push(.success(.state("Z11")))
        await stream.push(.success(.ended("fehler")))
        await wait("Ende") { call.state.phase == .ended }
        await wait("Grund") { call.failure != nil }
        XCTAssertEqual(call.failure, .provider)
        XCTAssertTrue(call.failure?.preventsStart == true)
    }

    func testNormalEndsAndDropsAfterTheFirstEventKeepTheirOldMeaning() async {
        let stream = FakeStream()
        let call = PhoneCall(backend: FakeBackend(streams: [stream]), audio: FakeAudio())
        await call.start()
        await stream.push(.success(.state("Z8")))
        await stream.push(.success(.ended("person")))
        await wait("Ende") { call.state.phase == .ended }
        XCTAssertNil(call.failure)
    }
}

// MARK: Real WebSocket (APIClient transport against a local server on a real socket)

final class PhoneStreamSocketTests: XCTestCase {
    func testRoundTripOverRealWebSocket() async throws {
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolWebSocket.Options(), at: 0)
        let listener = try NWListener(using: parameters, on: .any)
        let ready = expectation(description: "bereit")
        listener.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receiveMessage { data, _, _, _ in
                // Answer with an event that echoes what the client sent.
                let echo = String(data: data ?? Data(), encoding: .utf8)?.contains("\"next\"") == true ? "Z5" : "Z0"
                let context = NWConnection.ContentContext(identifier: "t", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
                connection.send(content: Data(#"{"type":"state","state":"\#(echo)"}"#.utf8), contentContext: context,
                                isComplete: true, completion: .idempotent)
            }
        }
        listener.start(queue: .global())
        defer { listener.cancel() }
        await fulfillment(of: [ready], timeout: 5)

        let client = APIClient(baseURL: URL(string: "http://127.0.0.1:\(listener.port!.rawValue)")!,
                               tokenStore: InMemoryTokenStore(token: "t0k"))
        let request = try client.phoneStreamRequest("/v1/voice/conversations/x/stream")
        XCTAssertEqual(request.url?.scheme, "ws")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer t0k")
        let stream = try await client.openPhoneStream("/v1/voice/conversations/x/stream")
        try await stream.send(.control(.next))
        let received = try await stream.receive()
        XCTAssertEqual(received, .state("Z5"))
        await stream.close()
    }

    /// 0612 (AB95EE20): a proxy that answers the upgrade with 503 (live: Zoraxy) must surface as that status, not as a plain error.
    func testRefusedUpgradeSurfacesItsHTTPStatus() async throws {
        let listener = try NWListener(using: .tcp, on: .any)
        let ready = expectation(description: "bereit")
        listener.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { _, _, _, _ in
                let answer = "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .global())
        defer { listener.cancel() }
        await fulfillment(of: [ready], timeout: 5)
        let client = APIClient(baseURL: URL(string: "http://127.0.0.1:\(listener.port!.rawValue)")!,
                               tokenStore: InMemoryTokenStore(token: "t0k"))
        let stream = try await client.openPhoneStream("/v1/voice/conversations/x/stream")
        do {
            _ = try await stream.receive()
            XCTFail("an refused upgrade has no events")
        } catch {
            XCTAssertEqual(error as? PhoneStreamError, .handshake(status: 503))
        }
        await stream.close()
    }

    func testForeignStreamPathNeverGetsTheToken() {
        let client = APIClient(baseURL: URL(string: "https://todo.example")!, tokenStore: InMemoryTokenStore(token: "t0k"))
        XCTAssertThrowsError(try client.phoneStreamRequest("https://evil.example/stream"))
        XCTAssertThrowsError(try client.phoneStreamRequest("//evil.example/stream"))
        XCTAssertEqual(try client.phoneStreamRequest("/v1/x").url?.absoluteString, "wss://todo.example/v1/x")
    }
}

// MARK: Barge-in on the phone (card 484EFAA9)
//
// The server cancels its answer when OpenAI hears the person (`stop`). That needs a round trip; the phone stops the voice
// itself the moment the microphone carries speech and drops what is still on its way until the server's `stop`.

/// PCM16 24 kHz mono square wave: the RMS of the wave is `amplitude / 32768`.
private func tone(ms: Int, amplitude: Int16) -> Data {
    var data = Data()
    for i in 0..<(24 * ms) { data.append(contentsOf: withUnsafeBytes(of: (i % 2 == 0 ? amplitude : -amplitude).littleEndian) { Array($0) }) }
    return data
}
private let speech: Int16 = 8_000
private let hiss: Int16 = 300

final class PhoneBargeInDetectorTests: XCTestCase {
    func testSilenceAndRoomNoiseNeverTrigger() {
        var detector = PhoneBargeIn()
        XCTAssertFalse(detector.detect(tone(ms: 1_000, amplitude: 0)))
        XCTAssertFalse(detector.detect(tone(ms: 1_000, amplitude: hiss)))
    }

    func testAShortClickIsNoSpeech() {
        var detector = PhoneBargeIn()
        XCTAssertFalse(detector.detect(tone(ms: 40, amplitude: speech)))
        XCTAssertFalse(detector.detect(tone(ms: 200, amplitude: 0)))
        XCTAssertFalse(detector.detect(tone(ms: 40, amplitude: speech)), "two clicks with a pause between do not add up")
    }

    /// Concept 1.4 / A3: speech counts from about 0.3 s; a short „mhm“ does not stop the voice.
    func testSpeechOfAboutAThirdOfASecondTriggers() {
        var detector = PhoneBargeIn()
        XCTAssertTrue(detector.detect(tone(ms: 320, amplitude: speech)))
    }

    func testAShortMhmDoesNotTrigger() {
        var detector = PhoneBargeIn()
        XCTAssertFalse(detector.detect(tone(ms: 200, amplitude: speech)))
        XCTAssertFalse(detector.detect(tone(ms: 80, amplitude: speech)), "280 ms in a row are still a „mhm“")
    }

    func testSpeechSplitOverOddChunksTriggersOnTheChunkThatCompletesIt() {
        var detector = PhoneBargeIn()
        // Chunks of 23 ms do not align with the 20 ms windows: 13 of them are 299 ms, the 14th completes 300 ms.
        let chunk = tone(ms: 23, amplitude: speech)
        for _ in 0..<13 { XCTAssertFalse(detector.detect(chunk)) }
        XCTAssertTrue(detector.detect(chunk))
    }

    func testOneBurstTriggersOnce() {
        var detector = PhoneBargeIn()
        XCTAssertTrue(detector.detect(tone(ms: 320, amplitude: speech)))
        XCTAssertFalse(detector.detect(tone(ms: 400, amplitude: speech)), "the same burst goes on")
        XCTAssertFalse(detector.detect(tone(ms: 200, amplitude: 0)))
        XCTAssertTrue(detector.detect(tone(ms: 320, amplitude: speech)), "a new burst after a pause")
    }

    func testResetForgetsAHalfHeardBurst() {
        var detector = PhoneBargeIn()
        XCTAssertFalse(detector.detect(tone(ms: 200, amplitude: speech)))
        detector.reset()
        XCTAssertFalse(detector.detect(tone(ms: 200, amplitude: speech)))
    }

    func testBrokenChunksAreIgnored() {
        var detector = PhoneBargeIn()
        XCTAssertFalse(detector.detect(Data()))
        XCTAssertFalse(detector.detect(Data([1])))
    }
}

@MainActor final class PhoneBargeInCallTests: XCTestCase {
    private func wait(_ what: String, _ condition: () async -> Bool) async {
        for _ in 0..<400 { if await condition() { return }; try? await Task.sleep(for: .milliseconds(5)) }
        XCTFail("Zeit abgelaufen: \(what)")
    }

    private func speaking(guardTime: Duration = .milliseconds(1_500)) async -> (PhoneCall, FakeStream, FakeAudio) {
        let stream = FakeStream(), audio = FakeAudio()
        let call = PhoneCall(backend: FakeBackend(streams: [stream]), audio: audio, bargeGuard: guardTime)
        await call.start()
        await stream.push(.success(.state("Z3")))
        await wait("Brain spricht") { call.state.phase == .speaking }
        await stream.push(.success(.audio(Data([1]))))
        await wait("erster Ton") { audio.played == [Data([1])] }
        return (call, stream, audio)
    }

    func testSpeakingOverTheBrainStopsTheVoiceAtOnceWithoutWaitingForTheServer() async {
        let (call, stream, audio) = await speaking()
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("Stimme gestoppt") { audio.flushes == 1 }
        XCTAssertEqual(call.state.phase, .listening, "Z6: the screen says the brain listens")
        await wait("Ton ging trotzdem zum Server") { await stream.sent.contains(.audio(tone(ms: 400, amplitude: speech))) }
        await call.end()
    }

    func testNothingStopsWhileTheBrainIsSilent() async {
        let stream = FakeStream(), audio = FakeAudio()
        let call = PhoneCall(backend: FakeBackend(streams: [stream]), audio: audio)
        await call.start()
        await stream.push(.success(.state("Z2")))
        await wait("hört zu") { call.state.phase == .listening }
        audio.onChunk?(tone(ms: 300, amplitude: speech))
        await wait("Ton gesendet") { await stream.sent.contains(.audio(tone(ms: 300, amplitude: speech))) }
        XCTAssertEqual(audio.flushes, 0)
        await call.end()
    }

    func testRoomNoiseWhileTheBrainSpeaksDoesNotStopIt() async {
        let (call, _, audio) = await speaking()
        audio.onChunk?(tone(ms: 500, amplitude: hiss))
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(audio.flushes, 0)
        XCTAssertEqual(call.state.phase, .speaking)
        await call.end()
    }

    func testMutedMicrophoneNeverInterrupts() async {
        let (call, _, audio) = await speaking()
        await call.toggleMute()
        audio.onChunk?(tone(ms: 300, amplitude: speech))
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(audio.flushes, 0)
        await call.end()
    }

    func testOldVoiceStillOnItsWayIsDroppedUntilTheServerStop() async {
        let (call, stream, audio) = await speaking()
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("Stimme gestoppt") { audio.flushes == 1 }
        await stream.push(.success(.audio(Data([2]))))   // already on the wire when the person began to speak
        await stream.push(.success(.stop))
        await wait("Stopp des Servers") { audio.flushes == 2 }
        XCTAssertEqual(audio.played, [Data([1])], "the rest of the old sentence is not played")
        await stream.push(.success(.state("Z3")))
        await stream.push(.success(.audio(Data([3]))))   // the new answer
        await wait("neue Antwort") { audio.played == [Data([1]), Data([3])] }
        await call.end()
    }

    /// Abnahme f-d3f79340 B2: a false alarm must not leave the screen on „hört zu“ while the old answer plays on,
    /// and speaking over it again must stop it again.
    func testAfterAFalseAlarmTheVoiceGoesOnAndTheScreenSaysSoAndASecondInterruptionStopsAgain() async {
        let (call, stream, audio) = await speaking(guardTime: .milliseconds(60))
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("Stimme gestoppt") { audio.flushes == 1 }
        XCTAssertEqual(call.state.phase, .listening)
        try? await Task.sleep(for: .milliseconds(150))
        await stream.push(.success(.audio(Data([4]))))
        await wait("Ton wieder da") { audio.played == [Data([1]), Data([4])] }
        XCTAssertEqual(call.state.phase, .speaking, "the screen follows the sound")
        audio.onChunk?(tone(ms: 100, amplitude: 0))
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("zweites Dazwischenreden stoppt wieder") { audio.flushes == 2 }
        XCTAssertEqual(call.state.phase, .listening)
        await call.end()
    }

    /// Abnahme f-d3f79340 B1: the server reports Z2 as soon as the answer is generated, long before the phone has played it.
    func testSpeakingOverTheBufferedTailAfterTheAnswerIsDoneStillStopsTheVoice() async {
        let (call, stream, audio) = await speaking()
        await stream.push(.success(.audio(Data(count: 480_000))))   // 10 s of voice, queued on the phone
        await stream.push(.success(.state("Z2")))
        await wait("Antwort fertig") { call.state.phase == .listening }
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("Puffer gestoppt") { audio.flushes == 1 }
        await call.end()
    }

    func testTheNextAnswerAfterAnInterruptionOfTheBufferedTailIsNotDropped() async {
        let (call, stream, audio) = await speaking()
        await stream.push(.success(.audio(Data(count: 480_000))))
        await stream.push(.success(.state("Z2")))
        await wait("Antwort fertig") { call.state.phase == .listening }
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("Puffer gestoppt") { audio.flushes == 1 }
        await stream.push(.success(.audio(Data([6]))))   // the answer to what the person just said
        await wait("neue Antwort spielt") { audio.played.last == Data([6]) }
        await call.end()
    }

    func testOnceTheTailHasBeenPlayedNothingIsLeftToStop() async {
        let (call, stream, audio) = await speaking()
        await stream.push(.success(.state("Z2")))
        await wait("Antwort fertig") { call.state.phase == .listening }
        try? await Task.sleep(for: .milliseconds(60))   // the one byte played in `speaking()` is long over
        audio.onChunk?(tone(ms: 400, amplitude: speech))
        await wait("Ton gesendet") { await stream.sent.contains(.audio(tone(ms: 400, amplitude: speech))) }
        XCTAssertEqual(audio.flushes, 0)
        await call.end()
    }

    func testAMhmWhileTheBrainSpeaksDoesNotStopIt() async {
        let (call, _, audio) = await speaking()
        audio.onChunk?(tone(ms: 200, amplitude: speech))
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(audio.flushes, 0)
        XCTAssertEqual(call.state.phase, .speaking)
        await call.end()
    }
}

// MARK: Barge-in with recorded speech (card 484EFAA9, Abnahme 13.12.)
//
// Square waves have no gaps. Real speech does: plosives and word borders cut it into pieces, and a detector that needs
// 300 ms in a row never hears „Stopp, warte mal“ before one second has passed. The fixtures are German words spoken by
// three macOS voices (Anna, Eddy, Reed; `say`, converted to PCM16 24 kHz mono, speech level about -20 dBFS). They are
// synthetic voices, not people: whether people leave similar gaps is only proven on the device.

private func recorded(_ voice: String, _ word: String, level: Double = 1) throws -> Data {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "\(voice)-\(word)", withExtension: "pcm", subdirectory: "Fixtures/Sprache"))
    let raw = try Data(contentsOf: url)
    guard level != 1 else { return raw }
    var out = Data()
    raw.withUnsafeBytes { buffer in
        for i in 0..<(buffer.count / 2) {
            let sample = Int16(littleEndian: buffer.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))
            out.append(contentsOf: withUnsafeBytes(of: Int16(max(-32_768, min(32_767, Double(sample) * level))).littleEndian) { Array($0) })
        }
    }
    return out
}

/// Feeds the way the microphone does (20 ms chunks) and returns the millisecond at which the detector fired, `nil` if never.
private func firesAfter(_ pcm: Data, detector: PhoneBargeIn = PhoneBargeIn()) -> Int? {
    var detector = detector
    let chunk = 960
    var offset = 0
    while offset < pcm.count {
        if detector.detect(pcm.subdata(in: offset..<min(pcm.count, offset + chunk))) { return (offset + chunk) / 48 }
        offset += chunk
    }
    return nil
}

final class PhoneBargeInRecordedSpeechTests: XCTestCase {
    private let voices = ["anna", "eddy", "reed"]

    func testSpeechThatInterruptsStopsTheVoiceWithinAboutAHalfSecond() throws {
        // Time counts from the start of the file (100 ms of silence first). „Stopp, warte mal“ has the long comma pause of a
        // synthetic voice (300 ms, longer than the bridged gap), so its 300 ms of speech are complete only in „warte mal“.
        for voice in voices {
            for (word, limit) in [("nein", 800), ("moment", 800), ("abbrechen", 800), ("vergissdas", 800), ("stoppwartemal", 1_000)] {
                let pcm = try recorded(voice, word)
                let ms = try XCTUnwrap(firesAfter(pcm), "\(voice) „\(word)“ stops the voice")
                XCTAssertLessThanOrEqual(ms, limit, "\(voice) „\(word)“ after \(ms) ms")
            }
        }
    }

    func testTheSameSpeechAlsoStopsWhenSpokenQuieterOrLouder() throws {
        for level in [0.5, 1.8] {
            for voice in voices {
                for word in ["nein", "moment", "stoppwartemal"] {
                    XCTAssertNotNil(firesAfter(try recorded(voice, word, level: level)), "\(voice) „\(word)“ at \(level) times the level")
                }
            }
        }
    }

    func testAShortMhmDoesNotStopTheVoice() throws {
        XCTAssertNil(firesAfter(try recorded("anna", "mhm")))
        XCTAssertNil(firesAfter(try recorded("anna", "hm")))
        // The only voice that says „mhm“ short is Anna; the others hold it for 700 ms. A short „Ja“ (240 to 280 ms) is the same
        // kind of word (agreement, no interruption) and exists for all three voices.
        for voice in voices { XCTAssertNil(firesAfter(try recorded(voice, "ja")), "\(voice) „Ja“") }
    }

    func testWarteStopsOnlyWhenTheVoiceHoldsItLongEnough() throws {
        // „Warte“ carries 260 to 340 ms of speech, right on the border of 300 ms: Anna (340 ms) stops the voice, Eddy and Reed
        // (260 ms) do not. Whether people say it long enough is only known on the device (card 5666E51E).
        XCTAssertNotNil(firesAfter(try recorded("anna", "warte")))
        XCTAssertNil(firesAfter(try recorded("eddy", "warte")))
        XCTAssertNil(firesAfter(try recorded("reed", "warte")))
    }

    func testAShortStopWordUnderTheSpeechMinimumIsLeftToTheServer() throws {
        // „Stopp“ and „Halt“ carry 160 to 280 ms of speech: as short as a „mhm“, which must not stop. Telling them apart
        // takes a recognizer. Until then the server's `stop` (OpenAI hears speech) is their way, not the phone. See entscheidungen.md.
        for voice in voices {
            XCTAssertNil(firesAfter(try recorded(voice, "stopp")), "\(voice) „Stopp“")
            XCTAssertNil(firesAfter(try recorded(voice, "halt")), "\(voice) „Halt“")
        }
    }

    /// 5 s of deterministic white noise; uniform samples in ±`peak` have an RMS of `peak / 1.73 / 32768`: 1_400 is 0.025, just below the threshold of 0.03.
    private func noise(peak: Int32) -> Data {
        var seed: UInt32 = 12_345
        var data = Data()
        for _ in 0..<(24_000 * 5) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let sample = Int16(Int32(seed >> 16) % (2 * peak + 1) - peak)
            data.append(contentsOf: withUnsafeBytes(of: sample.littleEndian) { Array($0) })
        }
        return data
    }

    func testRoomNoiseNeverStopsTheVoice() {
        XCTAssertNil(firesAfter(noise(peak: 300)), "quiet room, about -40 dBFS")
        XCTAssertNil(firesAfter(noise(peak: 1_400)), "loud room just under the threshold, about -34 dBFS (RMS 0.025)")
    }

    func testNoiseOverTheThresholdCannotBeToldFromSpeech() {
        // Pinned, not wanted: the detector only listens for level. Noise above 0.03 (about -30 dBFS) counts as speech, and the
        // loudspeaker echo is no different (echo cancellation of the audio engine comes first; proven only on the device).
        XCTAssertNotNil(firesAfter(noise(peak: 3_000)))
    }

    func testTwoClicksFarApartDoNotAddUp() {
        var pcm = tone(ms: 60, amplitude: speech)
        pcm.append(tone(ms: 400, amplitude: 0))
        pcm.append(tone(ms: 60, amplitude: speech))
        pcm.append(tone(ms: 400, amplitude: 0))
        pcm.append(tone(ms: 60, amplitude: speech))
        XCTAssertNil(firesAfter(pcm))
    }
}

@MainActor final class PhoneBargeInRecordedCallTests: XCTestCase {
    func testASpokenSentenceStopsTheVoiceOnThePhone() async throws {
        let stream = FakeStream(), audio = FakeAudio()
        let call = PhoneCall(backend: FakeBackend(streams: [stream]), audio: audio)
        await call.start()
        await stream.push(.success(.state("Z5")))
        for _ in 0..<400 where call.state.phase != .speaking { try await Task.sleep(for: .milliseconds(5)) }
        let pcm = try recorded("anna", "stoppwartemal")
        for offset in stride(from: 0, to: pcm.count, by: 960) { audio.onChunk?(pcm.subdata(in: offset..<min(pcm.count, offset + 960))) }
        for _ in 0..<400 where audio.flushes == 0 { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(audio.flushes, 1, "recorded speech reaches the detector the way the microphone delivers it")
        await call.end()
    }
}

// MARK: Times per turn (concept T2 4.3, card 017E91CF)

/// 24 kHz PCM16: `loud` ms of speech followed by `quiet` ms of silence.
private func voice(loud: Int, quiet: Int = 0) -> Data {
    var samples = (0..<(loud * 24)).map { Int16($0 % 2 == 0 ? 8_000 : -8_000) }
    samples += [Int16](repeating: 0, count: quiet * 24)
    return samples.withUnsafeBufferPointer { Data(buffer: $0) }
}

final class PhoneTurnMeterTests: XCTestCase {
    private let t0 = ContinuousClock.now
    private func at(_ ms: Int) -> ContinuousClock.Instant { t0 + .milliseconds(ms) }

    func testFirstToneCountsFromTheEndOfSpeechNotFromTheEndOfTheChunk() {
        var meter = PhoneTurnMeter()
        meter.heard(voice(loud: 400, quiet: 600), end: at(1_000))   // speech ended at 400 ms
        meter.play(from: at(1_600), duration: .milliseconds(500))
        XCTAssertEqual(meter.finish(), PhoneTurnTiming(firstToneMs: 1_200, gaps: 0))
        XCTAssertNil(meter.finish(), "one turn is told once")
    }

    func testOnlyHolesOfMoreThan200MsAreGaps() {
        var meter = PhoneTurnMeter()
        meter.heard(voice(loud: 400), end: at(400))
        meter.play(from: at(1_000), duration: .milliseconds(500))   // until 1500
        meter.play(from: at(1_500), duration: .milliseconds(100))   // queued, until 1600
        meter.play(from: at(1_800), duration: .milliseconds(100))   // 200 ms: not yet, until 1900
        meter.play(from: at(2_101), duration: .milliseconds(100))   // 201 ms
        meter.play(from: at(3_000), duration: .milliseconds(100))
        XCTAssertEqual(meter.finish(), PhoneTurnTiming(firstToneMs: 600, gaps: 2))
    }

    func testVoiceWithoutSpeechBeforeItIsNoTurn() {
        var meter = PhoneTurnMeter()
        meter.heard(voice(loud: 40, quiet: 500), end: at(540))      // a click
        meter.play(from: at(1_000), duration: .milliseconds(100))
        XCTAssertNil(meter.finish())
    }

    func testSpeechIsForgottenAfterAButtonOrWhenItIsTooOld() {
        var meter = PhoneTurnMeter()
        meter.heard(voice(loud: 400), end: at(400))
        meter.forget()
        meter.play(from: at(1_000), duration: .milliseconds(100))
        XCTAssertNil(meter.finish())
        meter.heard(voice(loud: 400), end: at(2_000))
        meter.play(from: at(33_000), duration: .milliseconds(100))
        XCTAssertNil(meter.finish(), "31 s later this is not the answer")
    }

    func testAnAnswerNotYetPlayedIsKeptWhenTheServerFinishesWithoutVoice() {
        var meter = PhoneTurnMeter()
        meter.heard(voice(loud: 400), end: at(400))
        XCTAssertNil(meter.finish(), "the server looks something up first")
        meter.play(from: at(2_400), duration: .milliseconds(100))
        XCTAssertEqual(meter.finish()?.firstToneMs, 2_000)
    }
}

final class PhoneTurnNumberTests: XCTestCase {
    private let header = "gespraech_id,nr,weg,art,sprechdauer_ms,erster_ton_ms,aussetzer_anzahl"
    private let other = "33333333-3333-3333-3333-333333333333"

    private func open(_ rows: [String]) -> Int? {
        APIClient.openPhoneTurn(csv: ([header] + rows).joined(separator: "\n") + "\n", call: callID)
    }

    func testTheLastRowOfThisConversationIsTheCurrentTurn() {
        let id = callID.uuidString
        XCTAssertEqual(open(["\(id),1,openai,antwort,,900,0", "\(id),2,openai,antwort,,,0", "\(other),9,openai,antwort,,,0"]), 2)
        XCTAssertNil(open([]))
        XCTAssertNil(open(["\(id),1,openai,antwort,,900,0"]), "already told: never overwritten")
        XCTAssertNil(open(["\(id),1,openai,antwort,,,0", "\(id),1,openai,antwort,,,0"]),
                     "after a reconnect the server counts from 1 again and cannot tell the two apart")
    }
}

@MainActor final class PhoneTurnCallTests: XCTestCase {
    private func wait(_ what: String, _ condition: () async -> Bool) async {
        for _ in 0..<400 { if await condition() { return }; try? await Task.sleep(for: .milliseconds(5)) }
        XCTFail("Zeit abgelaufen: \(what)")
    }

    private func started() async -> (PhoneCall, FakeBackend, FakeStream, FakeAudio) {
        let stream = FakeStream(), audio = FakeAudio()
        let backend = FakeBackend(streams: [stream])
        let call = PhoneCall(backend: backend, audio: audio)
        await call.start()
        await stream.push(.success(.state("Z2")))
        await wait("hört zu") { call.state.phase == .listening }
        return (call, backend, stream, audio)
    }

    private func say(_ audio: FakeAudio, _ stream: FakeStream) async {
        let chunk = voice(loud: 400)
        audio.onChunk?(chunk)
        await wait("gesagt") { await stream.sent.contains(.audio(chunk)) }
    }

    /// 100 ms of voice.
    private let answer = Data(count: 4_800)

    func testAFinishedAnswerIsReportedWithFirstToneAndGaps() async {
        let (call, backend, stream, audio) = await started()
        await say(audio, stream)
        try? await Task.sleep(for: .milliseconds(150))
        await stream.push(.success(.state("Z3")))
        await stream.push(.success(.state("Z2")))        // looked something up, no voice yet
        await stream.push(.success(.state("Z5")))
        await stream.push(.success(.audio(answer)))
        await wait("erster Ton") { audio.played.count == 1 }
        try? await Task.sleep(for: .milliseconds(450))   // 100 ms of voice, then a hole of 350 ms
        await stream.push(.success(.audio(answer)))
        await stream.push(.success(.state("Z2")))
        await wait("gemeldet") { await backend.reports.count == 1 }
        let report = await backend.reports.first
        XCTAssertEqual(report?.gaps, 1)
        XCTAssertGreaterThanOrEqual(report?.firstToneMs ?? 0, 150)
        XCTAssertLessThan(report?.firstToneMs ?? .max, 2_000)
        await call.end()
        let after = await backend.reports.count
        XCTAssertEqual(after, 1, "hanging up tells nothing twice")
    }

    func testAnAnswerCutByHangingUpIsStillReported() async {
        let (call, backend, stream, audio) = await started()
        await say(audio, stream)
        await stream.push(.success(.state("Z3")))
        await stream.push(.success(.audio(answer)))
        await wait("erster Ton") { audio.played.count == 1 }
        await call.end()
        await wait("gemeldet") { await backend.reports.count == 1 }
    }

    func testVoiceAfterAButtonIsNoAnswer() async {
        let (call, backend, stream, audio) = await started()
        await say(audio, stream)
        await call.control(.next)
        await stream.push(.success(.audio(answer)))
        await wait("Ton") { audio.played.count == 1 }
        await call.end()
        try? await Task.sleep(for: .milliseconds(50))
        let reports = await backend.reports
        XCTAssertEqual(reports, [])
    }
}
