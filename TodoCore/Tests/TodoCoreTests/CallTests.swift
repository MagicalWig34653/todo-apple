import XCTest
@testable import TodoCore

/// Telefon T3, app part (card 20B90D05): VoIP token registration, the CallKit call states and the call list / callback
/// (contracts/calls.yaml in the main repository).
final class CallTests: XCTestCase {
    let store = InMemoryTokenStore()
    var client: APIClient!
    let did = UUID(), callID = UUID()

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func reply(_ status: Int, _ s: String) { MockURLProtocol.handler = { _ in (status, Data(s.utf8)) } }
    private var last: URLRequest { MockURLProtocol.seen.last! }
    private func body(_ r: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: r.httpBody ?? Data())) as? [String: Any] ?? [:]
    }

    // MARK: PushKit token registration

    func testVoIPRegistrationRequestAndDecoding() async throws {
        reply(201, #"{"id":"\#(did)","environment":"sandbox","bundleId":"de.linolaske.todo","appVersion":"0.1.1","createdAt":"2026-12-04T20:00:00Z","lastSeenAt":"2026-12-04T20:00:00.250Z"}"#)
        let token = String(repeating: "c0", count: 32)
        let device = try await client.registerVoIPDevice(
            VoIPRegistration(token: token, bundleId: "de.linolaske.todo", environment: .sandbox, appVersion: "0.1.1"))
        XCTAssertEqual(last.httpMethod, "POST"); XCTAssertEqual(last.url?.path, "/v1/push/voip-devices")
        XCTAssertEqual(last.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        let b = body(last)
        XCTAssertEqual(b["token"] as? String, token); XCTAssertEqual(b["bundleId"] as? String, "de.linolaske.todo")
        XCTAssertEqual(b["environment"] as? String, "sandbox"); XCTAssertEqual(b["appVersion"] as? String, "0.1.1")
        XCTAssertNil(b["platform"], "the VoIP contract has no platform"); XCTAssertNil(b["locale"])
        XCTAssertEqual(device.id, did); XCTAssertEqual(device.environment, .sandbox); XCTAssertEqual(device.appVersion, "0.1.1")
    }

    func testRevokeVoIPDevice() async throws {
        reply(204, "")
        try await client.revokeVoIPDevice(did)
        XCTAssertEqual(last.httpMethod, "DELETE"); XCTAssertEqual(last.url?.path, "/v1/push/voip-devices/\(did.uuidString.lowercased())")
    }

    /// The VoIP token goes through the same client state as the alert token (no second registration logic): a new token
    /// is pending once per account, a repeated callback sends nothing, a new token of the installation replaces the old device.
    func testVoIPTokenRegistrationState() {
        var state = PushRegistrationState()
        let user = UUID(), first = UUID(), second = UUID()
        XCTAssertTrue(state.received(token: Data(repeating: 0xab, count: 32)))
        let key = try! XCTUnwrap(state.pending(userID: user))
        XCTAssertNil(state.registered(key: key, device: first, previous: nil))
        XCTAssertNil(state.pending(userID: user))
        XCTAssertFalse(state.received(token: Data(repeating: 0xab, count: 32)), "same token: nothing to send")
        XCTAssertTrue(state.received(token: Data(repeating: 0xcd, count: 32)))
        let next = try! XCTUnwrap(state.pending(userID: user))
        XCTAssertEqual(state.registered(key: next, device: second, previous: first), first, "the old VoIP device is revoked")
    }

    func testServerWithoutVoIPEndpointsIsUnavailable() async {
        reply(404, #"{"error":true,"reason":"Not Found"}"#)
        var state = PushRegistrationState()
        do {
            _ = try await client.registerVoIPDevice(VoIPRegistration(token: String(repeating: "a1", count: 32), bundleId: "x", environment: .production))
            XCTFail("404 expected")
        } catch {
            XCTAssertEqual(state.failed(error), .unavailable)
        }
    }

    func testVoIPDeviceIDsAreStoredApartFromAlertDevices() {
        let user = UUID()
        XCTAssertEqual(VoIPRegistration.deviceIDKey(for: user), "voip.deviceID.\(user.uuidString)")
    }

    // MARK: VoIP push payload

    func testVoIPPayloadParsing() {
        let ok = VoIPCallPayload(dictionary: ["callID": callID.uuidString, "callerName": "Brain", "extra": 1])
        XCTAssertEqual(ok, VoIPCallPayload(callID: callID, callerName: "Brain"))
        XCTAssertEqual(VoIPCallPayload(dictionary: ["callID": callID.uuidString.lowercased()])?.callerName, "Todolino",
                       "missing name: the server default")
        XCTAssertEqual(VoIPCallPayload(dictionary: ["callID": callID.uuidString, "callerName": "  "])?.callerName, "Todolino")
        XCTAssertNil(VoIPCallPayload(dictionary: ["callerName": "Brain"]))
        XCTAssertNil(VoIPCallPayload(dictionary: ["callID": "nope"]))
    }

    // MARK: Outcome and call list

    func testReportOutcomeRequestAndDecoding() async throws {
        reply(200, #"{"id":"\#(callID)","status":"answered","callerName":"Todolino","reason":null,"startedAt":"2026-12-04T21:00:00Z","outcomeAt":"2026-12-04T21:00:07.5Z","deliveredDevices":1}"#)
        let call = try await client.reportCallOutcome(callID, .answered)
        XCTAssertEqual(last.httpMethod, "POST"); XCTAssertEqual(last.url?.path, "/v1/calls/\(callID.uuidString.lowercased())/outcome")
        XCTAssertEqual(body(last) as? [String: String], ["status": "answered"])
        XCTAssertEqual(call.id, callID); XCTAssertEqual(call.status, .answered); XCTAssertEqual(call.deliveredDevices, 1)
        XCTAssertNil(call.reason); XCTAssertNotNil(call.outcomeAt)
    }

    func testOutcomeAfterTheCallEndedIsAConflict() async {
        reply(409, #"{"error":true,"reason":"call_not_ringing"}"#)
        do { _ = try await client.reportCallOutcome(callID, .declined); XCTFail("409 expected") }
        catch { XCTAssertEqual(error as? APIError, .conflict(reason: "call_not_ringing")) }
    }

    /// Calls show in the Phone app's recents (Lino 3.12.); a recents entry calls back through the brain handle.
    func testProviderSettingsShowCallsInRecents() {
        let s = CallProviderSettings.standard
        XCTAssertTrue(s.includesCallsInRecents)
        XCTAssertFalse(s.supportsVideo)
        XCTAssertEqual(s.maximumCallGroups, 1); XCTAssertEqual(s.maximumCallsPerCallGroup, 1)
        XCTAssertEqual(s.handle, "todolino")
    }

    // MARK: CallKit provider states

    func testIncomingPushRingsAndSchedulesTheTimeout() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        XCTAssertEqual(ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid), [
            .reportIncoming(call: uuid, callerName: "Brain"),
            .scheduleRingTimeout(call: uuid, seconds: 45),
        ])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .ringing)
        XCTAssertEqual(ledger.calls[uuid]?.callID, callID)
        XCTAssertTrue(ledger.isBusy)
    }

    /// PushKit requires a reported call for every VoIP push, even an unusable one; it ends at once.
    func testUnusablePushIsReportedAndEndedAtOnce() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        XCTAssertEqual(ledger.voipPush(nil, call: uuid), [
            .reportIncoming(call: uuid, callerName: "Todolino"),
            .reportEnded(call: uuid, reason: .failed),
        ])
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testSecondPushWhileACallRunsIsReportedAndEnded() {
        var ledger = CallKitLedger()
        let first = UUID(), second = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: first)
        XCTAssertEqual(ledger.voipPush(VoIPCallPayload(callID: UUID(), callerName: "Brain"), call: second), [
            .reportIncoming(call: second, callerName: "Brain"),
            .reportEnded(call: second, reason: .failed),
        ])
        XCTAssertEqual(Array(ledger.calls.keys), [first])
    }

    /// "answered" goes to the server only once the conversation runs (Abnahme f-e98633bf B1): the brain counts on it.
    func testAnswerStartsTheConversationAndReportsAnsweredOnlyOnceItRuns() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        XCTAssertEqual(ledger.answer(uuid, canConverse: true), [.startConversation(call: uuid, callID: callID)])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .connecting)
        XCTAssertEqual(ledger.conversationStarted(uuid), [.reportOutcome(callID: callID, .answered)])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .active)
        XCTAssertEqual(ledger.ringTimedOut(uuid), [], "an answered call does not time out")
    }

    /// Without a conversation (T2-U not connected) answering must not lose the brain's matter: the server hears "missed",
    /// so the brain writes it as text, the call ends normally and the app shows the call with its reason.
    func testAnswerWithoutConversationReportsMissedAndShowsTheCall() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        XCTAssertEqual(ledger.answer(uuid, canConverse: false), [
            .reportOutcome(callID: callID, .missed),
            .reportEnded(call: uuid, reason: .remoteEnded),
            .showCall(callID: callID),
        ])
        XCTAssertTrue(ledger.calls.isEmpty)
        XCTAssertFalse(ledger.isBusy)
    }

    func testConversationThatFailsToStartReportsMissedAndShowsTheCall() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        _ = ledger.answer(uuid, canConverse: true)
        XCTAssertEqual(ledger.conversationEnded(uuid, failed: true), [
            .reportEnded(call: uuid, reason: .failed),
            .reportOutcome(callID: callID, .missed),
            .showCall(callID: callID),
        ])
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testDeclineReportsDeclined() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        XCTAssertEqual(ledger.end(uuid), [.reportOutcome(callID: callID, .declined)])
        XCTAssertTrue(ledger.calls.isEmpty)
        XCTAssertFalse(ledger.isBusy)
    }

    func testUnansweredCallEndsAfterTheRingTimeoutAsMissed() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        XCTAssertEqual(ledger.ringTimedOut(uuid), [.reportEnded(call: uuid, reason: .unanswered), .reportOutcome(callID: callID, .missed)])
        XCTAssertTrue(ledger.calls.isEmpty)
        XCTAssertEqual(ledger.ringTimedOut(uuid), [], "a second timer does nothing")
    }

    /// Hanging up before the conversation ran: nobody talked, so the brain writes (missed).
    func testHangingUpBeforeTheConversationRunsReportsMissed() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        _ = ledger.answer(uuid, canConverse: true)
        XCTAssertEqual(ledger.end(uuid), [.endConversation(call: uuid), .reportOutcome(callID: callID, .missed)])
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testHangingUpDuringTheConversationEndsIt() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        _ = ledger.answer(uuid, canConverse: true); _ = ledger.conversationStarted(uuid)
        XCTAssertEqual(ledger.end(uuid), [.endConversation(call: uuid)], "no second outcome: answered stays answered")
        XCTAssertTrue(ledger.calls.isEmpty)
        XCTAssertEqual(ledger.conversationEnded(uuid, failed: false), [], "the conversation ending afterwards reports nothing")
    }

    func testConversationEndOrFailureEndsTheCall() {
        var ledger = CallKitLedger()
        let a = UUID(), b = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: a)
        _ = ledger.answer(a, canConverse: true); _ = ledger.conversationStarted(a)
        XCTAssertEqual(ledger.conversationEnded(a, failed: false), [.reportEnded(call: a, reason: .remoteEnded)])
        _ = ledger.voipPush(VoIPCallPayload(callID: UUID(), callerName: "Brain"), call: b)
        _ = ledger.answer(b, canConverse: true); _ = ledger.conversationStarted(b)
        XCTAssertEqual(ledger.conversationEnded(b, failed: true), [.reportEnded(call: b, reason: .failed)], "talked: answered stays")
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testActionsForUnknownCallsFail() {
        var ledger = CallKitLedger()
        XCTAssertNil(ledger.answer(UUID(), canConverse: true))
        XCTAssertNil(ledger.end(UUID()))
        XCTAssertNil(ledger.startOutgoing(UUID()))
    }

    /// CallKit dropped every call: running conversations end, and every call nobody talked in counts as missed.
    func testProviderResetForgetsEveryCall() {
        var ledger = CallKitLedger()
        let ringing = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: ringing)
        XCTAssertEqual(ledger.reset(), [.reportOutcome(callID: callID, .missed)])
        XCTAssertTrue(ledger.calls.isEmpty)
        let connecting = UUID(), other = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: other, callerName: "Brain"), call: connecting)
        _ = ledger.answer(connecting, canConverse: true)
        XCTAssertEqual(ledger.reset(), [.endConversation(call: connecting), .reportOutcome(callID: other, .missed)])
        let active = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: UUID(), callerName: "Brain"), call: active)
        _ = ledger.answer(active, canConverse: true); _ = ledger.conversationStarted(active)
        XCTAssertEqual(ledger.reset(), [.endConversation(call: active)])
    }

    // MARK: Callback from the Phone app's recents

    func testCallbackFromRecentsStartsAConversationWithoutCallID() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        XCTAssertEqual(ledger.callback(handle: "todolino", call: uuid, canConverse: true), [.requestStart(call: uuid, handle: "todolino")])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .dialing)
        XCTAssertEqual(ledger.startOutgoing(uuid), [
            .reportOutgoing(call: uuid, callerName: "Todolino"),
            .startConversation(call: uuid, callID: nil),
        ])
        XCTAssertEqual(ledger.conversationStarted(uuid), [.reportConnected(call: uuid)])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .active)
        XCTAssertEqual(ledger.end(uuid), [.endConversation(call: uuid)])
    }

    /// Without a conversation a callback starts no CallKit call that would fail at once: the app opens the brain thread
    /// with the latest call and its reason instead (Abnahme f-e98633bf B1).
    func testCallbackWithoutConversationShowsTheLatestCall() {
        var ledger = CallKitLedger()
        XCTAssertEqual(ledger.callback(handle: "todolino", call: UUID(), canConverse: false), [.showCall(callID: nil)])
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testCallbackWhoseConversationFailsShowsTheLatestCall() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.callback(handle: "todolino", call: uuid, canConverse: true)
        _ = ledger.startOutgoing(uuid)
        XCTAssertEqual(ledger.conversationEnded(uuid, failed: true), [.reportEnded(call: uuid, reason: .failed), .showCall(callID: nil)])
    }

    func testCallbackRequestThatIsRefusedForgetsTheCall() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.callback(handle: "todolino", call: uuid, canConverse: true)
        XCTAssertEqual(ledger.end(uuid), [], "CallKit refused the start: nothing ran yet")
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testCallbackWithAForeignHandleOrWhileBusyIsIgnored() {
        var ledger = CallKitLedger()
        XCTAssertNil(ledger.callback(handle: "+49301234567", call: UUID(), canConverse: true))
        XCTAssertNil(ledger.callback(handle: nil, call: UUID(), canConverse: true))
        XCTAssertEqual(ledger.callback(handle: "TODOLINO", call: UUID(), canConverse: true)?.count, 1, "handles compare case-insensitively")
        XCTAssertNil(ledger.callback(handle: "todolino", call: UUID(), canConverse: true), "one call at a time")
    }

    // MARK: Siri ("Brain mit Todolino anrufen", Lino 3.12.)

    /// Whom Siri may call through Todolino: only the brain. No name (just "mit Todolino anrufen") means the brain too.
    func testSiriResolvesTheBrainAndNobodyElse() {
        for names in [["Brain"], ["brain"], ["das Brain"], ["Todolino"], ["  Brain "], ["dem Brain"], []] {
            XCTAssertTrue(BrainCallContact.matches(names), "\(names)")
        }
        for names in [["Mama"], ["Brainstorm"], ["Brain", "Mama"]] {
            XCTAssertFalse(BrainCallContact.matches(names), "\(names)")
        }
        XCTAssertEqual(BrainCallContact.handle, CallProviderSettings.standard.handle)
        XCTAssertEqual(BrainCallContact.displayName, "Brain")
    }

    // MARK: Call list and reason (Abnahme f-e98633bf B3)

    func testListCallsRequestAndDecoding() async throws {
        reply(200, #"{"items":[{"id":"\#(callID)","status":"missed","callerName":"Todolino","reason":"PR #22 mergen?","startedAt":"2026-12-05T07:10:00Z","outcomeAt":"2026-12-05T07:10:45Z","deliveredDevices":1}]}"#)
        let calls = try await client.listCalls(limit: 30)
        XCTAssertEqual(last.httpMethod, "GET"); XCTAssertEqual(last.url?.path, "/v1/calls")
        XCTAssertEqual(last.url?.query, "limit=30")
        XCTAssertEqual(calls.map(\.id), [callID]); XCTAssertEqual(calls.first?.reason, "PR #22 mergen?")
    }

    func testGetCallReadsTheReason() async throws {
        reply(200, #"{"id":"\#(callID)","status":"ringing","callerName":"Todolino","reason":"Deploy freigeben?","startedAt":"2026-12-05T07:10:00Z","outcomeAt":null,"deliveredDevices":1}"#)
        let call = try await client.call(callID)
        XCTAssertEqual(last.httpMethod, "GET"); XCTAssertEqual(last.url?.path, "/v1/calls/\(callID.uuidString.lowercased())")
        XCTAssertEqual(call.reason, "Deploy freigeben?"); XCTAssertEqual(call.status, .ringing)
    }

    /// What the call list shows per call; "missed" without any reached device means the phone never rang.
    func testCallLogStates() {
        func record(_ status: CallStatus, devices: Int = 1) -> CallRecord {
            CallRecord(id: UUID(), status: status, callerName: "Todolino", reason: nil, startedAt: Date(), outcomeAt: nil, deliveredDevices: devices)
        }
        XCTAssertEqual(record(.ringing).logState, .ringing)
        XCTAssertEqual(record(.answered).logState, .talked)
        XCTAssertEqual(record(.declined).logState, .declined)
        XCTAssertEqual(record(.missed).logState, .missed)
        XCTAssertEqual(record(.missed, devices: 0).logState, .notReached)
    }

    /// Which call the brain view shows after a callback without conversation: the latest one.
    func testFocusedCallIsTheRequestedOrTheLatest() {
        let old = CallRecord(id: UUID(), status: .missed, callerName: "Todolino", reason: "alt", startedAt: Date(timeIntervalSince1970: 100), outcomeAt: nil, deliveredDevices: 1)
        let new = CallRecord(id: UUID(), status: .declined, callerName: "Todolino", reason: "neu", startedAt: Date(timeIntervalSince1970: 200), outcomeAt: nil, deliveredDevices: 1)
        XCTAssertEqual(CallRecord.focused([old, new], id: nil)?.id, new.id)
        XCTAssertEqual(CallRecord.focused([old, new], id: old.id)?.id, old.id)
        XCTAssertNil(CallRecord.focused([old], id: UUID()))
        XCTAssertNil(CallRecord.focused([], id: nil))
    }
}
