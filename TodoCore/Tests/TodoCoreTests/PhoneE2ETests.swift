import XCTest
@testable import TodoCore

/// E2E smoke app ↔ server for T2-U „Fragen klären per Gespräch“ (card 1E1E5195), no mocks: the real `APIClient`,
/// `PhoneCall` and WebSocket against a locally started server (`scripts/smoke-telefon.sh`; OpenAI is a stand-in on loopback).
///
/// Only with `TODO_E2E_SERVER=http://127.0.0.1:<port>` (a FRESH database; the server needs `OPENAI_API_KEY` and
/// `TODO_OPENAI_BASE_URL` for the stand-in). `TODO_E2E_NOKEY_SERVER` is a second server WITHOUT key (case 409).
/// Optional: `TODO_E2E_RP_ORIGIN` (default `http://localhost:25173`), `TODO_E2E_BOOTSTRAP_TOKEN` (default `dev-bootstrap-only`).
@MainActor
final class PhoneE2ETests: XCTestCase {
    private final class Audio: PhoneAudio {
        var played: [Data] = []
        var stopped = false
        var speak: (@Sendable (Data) -> Void)?
        func start(onChunk: @escaping @Sendable (Data) -> Void) async throws { speak = onChunk }
        func play(_ pcm: Data) { played.append(pcm) }
        func flush() {}
        func stop() { stopped = true }
    }

    private struct Account {
        let admin: APIClient
        let bob: APIClient
    }

    private func register(_ name: String, at url: URL) async throws -> Account {
        let env = ProcessInfo.processInfo.environment
        let origin = env["TODO_E2E_RP_ORIGIN"] ?? "http://localhost:25173"
        let token = env["TODO_E2E_BOOTSTRAP_TOKEN"] ?? "dev-bootstrap-only"
        let admin = APIClient(baseURL: url)
        let caps = try await admin.capabilities()
        guard caps.bootstrapOpen else { throw XCTSkip("bootstrap already used; start a fresh database") }
        _ = try await admin.registerWithPasskey(token: token, displayName: "Alice \(name)", authenticator: VirtualPasskey(origin: origin))
        let invite = try await admin.createInvitation()
        let bob = APIClient(baseURL: url)
        _ = try await bob.registerWithPasskey(token: invite.token, displayName: "Bob \(name)", authenticator: VirtualPasskey(origin: origin))
        return Account(admin: admin, bob: bob)
    }

    private func server(_ name: String) throws -> URL {
        guard let raw = ProcessInfo.processInfo.environment[name], let url = URL(string: raw) else { throw XCTSkip("\(name) not set") }
        return url
    }

    private func wait(_ what: String, timeout: Double = 10, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(condition(), "timeout: \(what)")
    }

    func testCallFromStartToSummary() async throws {
        let url = try server("TODO_E2E_SERVER")
        let a = try await register("e2e", at: url)
        let admin = a.admin

        // Agenda: two questions (one blocking, one not).
        let project = try await admin.createProject(name: "Telefon E2E")
        let task = try await admin.createTask(projectID: project.id, title: "Frage klären")
        let q1 = try await admin.askQuestion(taskID: task.id, prompt: "Entschlacken oder so lassen?", options: ["Entschlacken", "So lassen"], blocking: true, agentName: "Claude")
        let q2 = try await admin.askQuestion(taskID: task.id, prompt: "Später klären?", options: ["Ja", "Nein"], blocking: false, agentName: "Claude")

        // 403 without the right „Sprache nutzen“ (Bob has no grant, is no administrator).
        do { _ = try await a.bob.startPhoneCall(); XCTFail("Bob has no grant") }
        catch { XCTAssertEqual((error as? APIError), .forbidden(reason: "voice_not_allowed"), "\(error)") }

        // Call with the real PhoneCall over the real WebSocket.
        let audio = Audio()
        let call = PhoneCall(backend: admin, audio: audio)
        await call.start()
        XCTAssertNil(call.failure, "\(String(describing: call.failure))")
        let info = try XCTUnwrap(call.info)
        XCTAssertTrue(info.streamPath.hasSuffix("/stream"))
        XCTAssertNotNil(info.usage)
        await wait("server state arrives") { call.state.phase != .connecting }

        // agenda (REST): blocking first.
        struct Agenda: Decodable { struct Entry: Decodable { let id: UUID; let kind: String; let status: String }; let items: [Entry] }
        let agenda: Agenda = try await admin.send("GET", "v1/voice/conversations/\(info.id.uuidString.lowercased())/agenda")
        XCTAssertEqual(agenda.items.map(\.id), [q1.id, q2.id])
        XCTAssertEqual(agenda.items.map(\.status), ["open", "open"])

        // Free question (card 691C652C): spoken → the server looks it up → answer on screen and in #brain.
        // 400 ms of speech (a square wave): its end is what the app measures from.
        let speech = (0..<9_600).map { Int16($0 % 2 == 0 ? 8_000 : -8_000) }
        audio.speak?(speech.withUnsafeBufferPointer { Data(buffer: $0) })
        await wait("free answer") { call.state.answer == "Eine Frage wartet auf dich." }
        try await timesOfTheTurn(admin, info.id)

        // Weiter → item card, then propose (option A) → sentence to repeat, nothing saved yet.
        await call.control(.next)
        await wait("item q1") { call.state.item?.id == q1.id }
        XCTAssertEqual(call.state.item?.options.map(\.letter), ["A", "B"])
        XCTAssertEqual(call.state.item?.blocking, true)
        await call.choose("A")
        XCTAssertNotNil(call.state.proposal, "\(String(describing: call.failure))")
        let before = try await admin.questions(state: .answered)
        XCTAssertFalse(before.contains { $0.id == q1.id }, "nothing is saved before the confirmation")

        // Confirm = consent → saved with „per Telefon“.
        await call.confirm()
        XCTAssertNil(call.failure, "\(String(describing: call.failure))")
        XCTAssertTrue(call.state.itemSaved)
        let saved = try await admin.questions(state: .answered).first { $0.id == q1.id }
        XCTAssertEqual(saved?.answer, "Entschlacken")
        XCTAssertEqual(saved?.answeredVia, "telefon")

        // Später on the second one: stays open.
        await call.control(.next)
        await wait("item q2") { call.state.item?.id == q2.id }
        await call.control(.later)
        await wait("later q2") { call.state.laterCount == 1 }
        let open = try await admin.questions(state: .open)
        XCTAssertTrue(open.contains { $0.id == q2.id })

        // End → summary in the call and in #brain.
        await call.end()
        XCTAssertEqual(call.state.phase, .ended)
        let brain = try await admin.brainMessages()
        let summary = brain.items.compactMap(\.text).first { $0.contains("Fragen per Telefon") }
        XCTAssertEqual(summary.map { $0.contains("1 beantwortet") && $0.contains("1 auf später") }, true, "\(brain.items.compactMap(\.text))")
        XCTAssertNotNil(call.state.summary)
        XCTAssertEqual(brain.items.compactMap(\.text).contains { $0.contains("Per Telefon gefragt: „Wie steht es?“") }, true,
                       "\(brain.items.compactMap(\.text))")
        XCTAssertTrue(audio.stopped)

        try await answeredCall(admin)
    }

    /// Card 017E91CF: the app reports first heard tone and dropouts; the server's `turns.csv` has both in the row of the turn.
    private func timesOfTheTurn(_ admin: APIClient, _ call: UUID) async throws {
        var row: [String: String] = [:]
        for _ in 0..<100 {
            let data = try await admin.performWithStatus(
                admin.makeRequest("GET", "v1/voice/metrics/turns.csv", query: [], body: nil, auth: true)).0
            let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
                .map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
            if let last = lines.dropFirst().last(where: { $0.first?.lowercased() == call.uuidString.lowercased() }) {
                row = Dictionary(uniqueKeysWithValues: zip(lines[0], last))
                if row["erster_ton_ms"]?.isEmpty == false {
                    print("turns.csv\n" + String(decoding: data, as: UTF8.self))
                    break
                }
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        let firstTone = try XCTUnwrap(row["erster_ton_ms"].flatMap(Int.init), "no time in turns.csv: \(row)")
        XCTAssertGreaterThanOrEqual(firstTone, 400, "the stand-in thinks for 0.4 s")
        XCTAssertLessThan(firstTone, 3_000)
        XCTAssertEqual(row["antwort_ton_ms"], row["erster_ton_ms"])
        XCTAssertEqual(row["aussetzer_anzahl"], "1", "the stand-in leaves one hole of 0.6 s")
        XCTAssertEqual(row["nr"], "1", "the server's own row, not a second one")
        XCTAssertNotEqual(row["server_erster_ton_ms"], "", "the server's own value stays")
    }

    /// Card 6B48648C: the brain rings, the answered call starts the conversation with its `callID`, and the server tells
    /// the voice why it called (the stand-in only logs whether the reason's marker is in the instructions).
    /// `TODO_E2E_SERVER_WITHOUT_CALL_ID=1`: a server from before the field; the conversation then runs as before.
    private func answeredCall(_ admin: APIClient) async throws {
        let env = ProcessInfo.processInfo.environment
        let old = env["TODO_E2E_SERVER_WITHOUT_CALL_ID"] == "1"
        let log = try XCTUnwrap(env["TODO_E2E_STANDIN_LOG"], "scripts/smoke-telefon.sh sets it")
        func flags() -> [String] {
            ((try? String(contentsOfFile: log, encoding: .utf8)) ?? "").split(separator: "\n")
                .filter { $0.hasPrefix("instructions ") }.map(String.init)
        }
        XCTAssertEqual(flags(), ["instructions call-reason=no"], "the conversation from the button knows no call")

        struct Ring: Decodable { let id: UUID }
        let ring: Ring
        do { ring = try await admin.send("POST", "v1/calls", body: ["reason": "E2E-Anrufgrund: Deploy freigeben"]) }
        catch APIError.conflict(reason: "quiet_hours") { throw XCTSkip("server quiet hours: no call can be started now") }

        let audio = Audio()
        let call = PhoneCall(backend: admin, audio: audio, callID: ring.id)
        await call.start()
        XCTAssertNil(call.failure, "\(String(describing: call.failure))")
        await wait("server state arrives") { call.state.phase != .connecting }
        await wait("instructions of the answered call") { flags().count == 2 }
        XCTAssertEqual(flags().last, "instructions call-reason=\(old ? "no" : "yes")")
        await call.end()

        // The server really reads it: a call that is not yours starts nothing. An older server ignores the field.
        do {
            let info = try await admin.startPhoneCall(callID: UUID())
            XCTAssertTrue(old, "an unknown call must not start a conversation")
            try await admin.endPhoneCall(info.id)
        } catch { XCTAssertEqual(error as? APIError, .notFound, "\(error)"); XCTAssertFalse(old) }
    }

    func testWithoutKeyTheServerAnswers409() async throws {
        let url = try server("TODO_E2E_NOKEY_SERVER")
        let a = try await register("nokey", at: url)
        do { _ = try await a.admin.startPhoneCall(); XCTFail("no key, no call") }
        catch { XCTAssertEqual(error as? APIError, .conflict(reason: "no_route"), "\(error)") }
        // The app maps it to the „no route“ screen.
        let call = PhoneCall(backend: a.admin, audio: Audio())
        await call.start()
        XCTAssertEqual(call.failure, .noRoute)
    }
}
