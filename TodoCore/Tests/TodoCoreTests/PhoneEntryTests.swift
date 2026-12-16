import XCTest
@testable import TodoCore

/// Card 18ADA170: the entry "Mit dem Brain sprechen" is always visible; its state comes from `GET /v1/me/voice-conversation`
/// and a card can start a conversation about exactly one question.
final class PhoneEntryTests: XCTestCase {
    private func account(_ json: String) throws -> PhoneAccount { try JSONDecoder().decode(PhoneAccount.self, from: Data(json.utf8)) }
    private let usage = #""usage":{"usedCents":120,"limitCents":500,"warning":false,"reached":false,"label":"1,20 € von 5 €"}"#

    func testEntryStateFollowsTheServersOrder() throws {
        XCTAssertEqual(try account(#"{"allowed":true,"routeConfigured":true,"brainReachable":true,\#(usage)}"#).entryState, .ready)
        XCTAssertEqual(try account(#"{"allowed":false,"routeConfigured":false,"brainReachable":false,"limitManagedBy":"Lino"}"#).entryState, .notAllowed)
        XCTAssertEqual(try account(#"{"allowed":true,"routeConfigured":false,"brainReachable":true,\#(usage)}"#).entryState, .noRoute)
        let reached = #""usage":{"usedCents":500,"limitCents":500,"warning":true,"reached":true,"label":"5 € von 5 €"}"#
        XCTAssertEqual(try account(#"{"allowed":true,"routeConfigured":true,"brainReachable":true,\#(reached)}"#).entryState, .limitReached)
    }

    func testOlderServerWithoutTheNewFieldsIsReadyAndNeverClaimsTheMacIsOffline() throws {
        let old = try account(#"{"allowed":true,\#(usage)}"#)
        XCTAssertEqual(old.entryState, .ready)
        XCTAssertFalse(old.macOffline, "unknown is not offline")
    }

    func testMacOfflineOnlyWhenTheServerSaysSo() throws {
        XCTAssertTrue(try account(#"{"allowed":true,"routeConfigured":true,"brainReachable":false,\#(usage)}"#).macOffline)
        XCTAssertFalse(try account(#"{"allowed":true,"routeConfigured":true,"brainReachable":true,\#(usage)}"#).macOffline)
    }

    func testFocusIsSentAsKindAndLowercaseID() throws {
        let id = UUID()
        let data = try JSONEncoder().encode(PhoneFocus(kind: "question", id: id))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        XCTAssertEqual(json["kind"], "question")
        XCTAssertEqual(json["id"], id.uuidString.lowercased())
    }

    @MainActor func testTheCallHandsItsFocusToTheBackend() async {
        let backend = RecordingBackend()
        let id = UUID()
        let call = PhoneCall(backend: backend, audio: QuietAudio(), focus: PhoneFocus(kind: "question", id: id))
        await call.start()
        let seen = await backend.focus
        XCTAssertEqual(seen, PhoneFocus(kind: "question", id: id))
        let plain = RecordingBackend()
        await PhoneCall(backend: plain, audio: QuietAudio()).start()
        let none = await plain.focus
        XCTAssertNil(none)
    }

    /// Card 6B48648C: an answered call hands the server call to the conversation; button and callback have none.
    @MainActor func testTheAnsweredCallHandsItsCallIDToTheBackend() async {
        let backend = RecordingBackend()
        let id = UUID()
        await PhoneCall(backend: backend, audio: QuietAudio(), callID: id).start()
        let seen = await backend.callID
        XCTAssertEqual(seen, id)
        let plain = RecordingBackend()
        await PhoneCall(backend: plain, audio: QuietAudio()).start()
        let none = await plain.callID
        XCTAssertNil(none)
    }
}

private actor RecordingBackend: PhoneBackend {
    var focus: PhoneFocus?
    var callID: UUID?
    func startPhoneCall(focus: PhoneFocus?, callID: UUID?) async throws -> PhoneStart {
        self.focus = focus
        self.callID = callID
        throw APIError.invalidResponse
    }
    func openPhoneStream(_ path: String) async throws -> any PhoneStream { throw APIError.invalidResponse }
    func proposePhoneAnswer(call: UUID, kind: String, item: UUID, option: String?, text: String?) async throws -> String { "" }
    func confirmPhoneAnswer(call: UUID, kind: String, item: UUID) async throws {}
    func endPhoneCall(_ id: UUID) async throws {}
    func reportPhoneTurn(call: UUID, timing: PhoneTurnTiming) async throws {}
}

@MainActor private final class QuietAudio: PhoneAudio {
    func start(onChunk: @escaping @Sendable (Data) -> Void) async throws {}
    func play(_ pcm: Data) {}
    func flush() {}
    func stop() {}
}
