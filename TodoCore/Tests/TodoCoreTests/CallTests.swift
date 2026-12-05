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

    func testAnswerReportsAnsweredAndStartsTheConversationWithTheCallID() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        XCTAssertEqual(ledger.answer(uuid), [.reportOutcome(callID: callID, .answered), .startConversation(call: uuid, callID: callID)])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .connecting)
        XCTAssertEqual(ledger.conversationStarted(uuid), [], "CallKit counts an incoming call as connected once answered")
        XCTAssertEqual(ledger.calls[uuid]?.phase, .active)
        XCTAssertEqual(ledger.ringTimedOut(uuid), [], "an answered call does not time out")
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

    func testHangingUpDuringTheConversationEndsIt() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: uuid)
        _ = ledger.answer(uuid); _ = ledger.conversationStarted(uuid)
        XCTAssertEqual(ledger.end(uuid), [.endConversation(call: uuid)], "no second outcome: answered stays answered")
        XCTAssertTrue(ledger.calls.isEmpty)
        XCTAssertEqual(ledger.conversationEnded(uuid, failed: false), [], "the conversation ending afterwards reports nothing")
    }

    func testConversationEndOrFailureEndsTheCall() {
        var ledger = CallKitLedger()
        let a = UUID(), b = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: a)
        _ = ledger.answer(a); _ = ledger.conversationStarted(a)
        XCTAssertEqual(ledger.conversationEnded(a, failed: false), [.reportEnded(call: a, reason: .remoteEnded)])
        _ = ledger.voipPush(VoIPCallPayload(callID: UUID(), callerName: "Brain"), call: b)
        _ = ledger.answer(b)
        XCTAssertEqual(ledger.conversationEnded(b, failed: true), [.reportEnded(call: b, reason: .failed)])
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testActionsForUnknownCallsFail() {
        var ledger = CallKitLedger()
        XCTAssertNil(ledger.answer(UUID()))
        XCTAssertNil(ledger.end(UUID()))
        XCTAssertNil(ledger.startOutgoing(UUID()))
    }

    func testProviderResetForgetsEveryCall() {
        var ledger = CallKitLedger()
        let ringing = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: callID, callerName: "Brain"), call: ringing)
        XCTAssertEqual(ledger.reset(), [])
        XCTAssertTrue(ledger.calls.isEmpty)
        let active = UUID()
        _ = ledger.voipPush(VoIPCallPayload(callID: UUID(), callerName: "Brain"), call: active)
        _ = ledger.answer(active)
        XCTAssertEqual(ledger.reset(), [.endConversation(call: active)])
    }

    // MARK: Callback from the Phone app's recents

    func testCallbackFromRecentsStartsAConversationWithoutCallID() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        XCTAssertEqual(ledger.callback(handle: "todolino", call: uuid), [.requestStart(call: uuid, handle: "todolino")])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .dialing)
        XCTAssertEqual(ledger.startOutgoing(uuid), [
            .reportOutgoing(call: uuid, callerName: "Todolino"),
            .startConversation(call: uuid, callID: nil),
        ])
        XCTAssertEqual(ledger.conversationStarted(uuid), [.reportConnected(call: uuid)])
        XCTAssertEqual(ledger.calls[uuid]?.phase, .active)
        XCTAssertEqual(ledger.end(uuid), [.endConversation(call: uuid)])
    }

    func testCallbackRequestThatIsRefusedForgetsTheCall() {
        var ledger = CallKitLedger()
        let uuid = UUID()
        _ = ledger.callback(handle: "todolino", call: uuid)
        XCTAssertEqual(ledger.end(uuid), [], "CallKit refused the start: nothing ran yet")
        XCTAssertTrue(ledger.calls.isEmpty)
    }

    func testCallbackWithAForeignHandleOrWhileBusyIsIgnored() {
        var ledger = CallKitLedger()
        XCTAssertNil(ledger.callback(handle: "+49301234567", call: UUID()))
        XCTAssertNil(ledger.callback(handle: nil, call: UUID()))
        XCTAssertEqual(ledger.callback(handle: "TODOLINO", call: UUID())?.count, 1, "handles compare case-insensitively")
        XCTAssertNil(ledger.callback(handle: "todolino", call: UUID()), "one call at a time")
    }
}
