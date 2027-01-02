import XCTest

/// A brain call through PushKit and CallKit (card 20B90D05). Simulators get no VoIP pushes, so the debug build hands the
/// server's payload to the PushKit entry (`TODO_DEBUG_VOIP_PUSH`). The simulator's CallKit shows no incoming call and ends
/// it at once; `TODO_DEBUG_VOIP_ACTION` therefore answers or declines through the same ledger transitions as the system's
/// buttons, and `siri` runs Siri's "Brain mit Todolino anrufen" through the in-app intent handler. The system's ringing
/// screen, the Phone app's recents and Siri's voice need a device (docs/STATUS.md).
///
/// Answering opens the conversation (card 6135A4BD, `TODO_UITEST_PHONE=1`: real server, OpenAI stand-in, silent audio).
/// Without OpenAI on the server no conversation can start: the call is reported as missed and shown with its reason on top
/// of the brain thread (the other tests). The scripted calls come from `scripts/selection-proxy.py` (`calls-list`,
/// `calls-get`), which also logs the outcome the app reports (`calls-outcome`); one test uses a real call of the backend.
/// Needs `TODO_UITEST_SERVER`, `TODO_UITEST_TOKEN` and `TODO_UITEST_DELAY_PROXY` (`scripts/ui-tests.sh`); optional
/// `TODO_TOUR_OUT` for the screenshots.
@MainActor
final class IncomingCallUITests: XCTestCase {
    private var server = "", token = "", proxy = "", out: String?
    private var app: XCUIApplication!
    private let delay = 2.0

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        guard let proxy = env["TODO_UITEST_DELAY_PROXY"] else { throw XCTSkip("TODO_UITEST_DELAY_PROXY not set (run through scripts/ui-tests.sh)") }
        self.server = server; self.token = token; self.proxy = proxy; out = env["TODO_TOUR_OUT"]
    }

    override func tearDownWithError() throws { app?.terminate() }

    // MARK: Answering opens the conversation (card 6135A4BD)

    func testAnsweredCallOpensTheConversationAndHangingUpEndsItLight() async throws { try await converses(dark: false) }
    func testAnsweredCallOpensTheConversationAndHangingUpEndsItDark() async throws { try await converses(dark: true) }

    /// The real `PhoneCall` against the test backend; only OpenAI is the stand-in (`TODO_UITEST_PHONE=1`).
    private func converses(dark: Bool) async throws {
        guard ProcessInfo.processInfo.environment["TODO_UITEST_PHONE"] == "1" else { throw XCTSkip("run scripts/ui-tests.sh with TODO_UITEST_PHONE=1") }
        let look = dark ? "dunkel" : "hell"
        // A call of this account: the server answers 404 to a conversation for any other one (card 6B48648C).
        let call = try await startRealCall(reason: "Freigabe für den Deploy nötig")
        let scripted: [String: Any] = ["calls-list": ["body": ["items": Self.sampleCalls(ringing: call)]], "calls-outcome": ["body": [:]]]
        try await control(scripted)
        // The first time on this server nothing goes to OpenAI without the consent: the sheet of the existing entry asks.
        launch(dark: dark, push: call, action: "answer", askConsent: true)
        let consent = element("phone.consent.accept")
        let hangup = app.buttons["Gespräch beenden"].firstMatch
        XCTAssertTrue(consent.waitForExistence(timeout: delay + 20), "answering asks for the consent")
        consent.tap()
        if !hangup.waitForExistence(timeout: 20) { shot("debug-nach-zustimmung-\(look)") }
        XCTAssertTrue(hangup.exists, "after the consent the conversation runs")
        // After the consent it starts like at the button (card EE26B1A2): the call already ended as missed.
        try await expectConversationCalls([nil], "no call id after the consent")
        hangup.tap()
        XCTAssertTrue(element("phone.done").waitForExistence(timeout: 15))
        element("phone.done").tap()
        XCTAssertTrue(waitGone(element("phone.done")))
        XCTAssertFalse(element("call.notice").exists, "the conversation took place: no card says it did not")
        app.terminate()
        try await control(scripted)
        launch(dark: dark, push: call, action: "answer")
        XCTAssertTrue(hangup.waitForExistence(timeout: delay + 20), "answering starts the conversation")
        try await expectOutcomes(["answered"], "answered once the conversation runs")
        try await expectConversationCalls([call.uuidString.lowercased()], "the answered call is handed to the server")
        XCTAssertFalse(element("call.notice").exists, "no card about a call that did not happen")
        shot("anruf-gespraech-\(look)")
        hangup.tap()
        let done = element("phone.done")
        XCTAssertTrue(done.waitForExistence(timeout: 15), "hanging up ends the conversation")
        XCTAssertFalse(hangup.exists)
        shot("anruf-beendet-\(look)")
        done.tap()
        XCTAssertTrue(waitGone(done), "and closes it")
        try await expectOutcomes(["answered"], "hanging up reports nothing else")
    }

    // MARK: While the consent is asked nothing has failed yet (card EE26B1A2)

    private static let failed = "kam nicht zustande"

    func testConsentQuestionShowsNoFailureAndDecliningShowsItLight() async throws { try await declines(dark: false, siri: false) }
    func testConsentQuestionShowsNoFailureAndDecliningShowsItDark() async throws { try await declines(dark: true, siri: false) }
    func testConsentQuestionOfACallbackShowsNoFailureAndDecliningShowsIt() async throws { try await declines(dark: false, siri: true) }

    private func declines(dark: Bool, siri: Bool) async throws {
        guard ProcessInfo.processInfo.environment["TODO_UITEST_PHONE"] == "1" else { throw XCTSkip("run scripts/ui-tests.sh with TODO_UITEST_PHONE=1") }
        let look = dark ? "dunkel" : "hell", call = UUID()
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: siri ? nil : call)]], "calls-outcome": ["body": [:]]])
        launch(dark: dark, push: siri ? nil : call, action: siri ? "siri" : "answer", askConsent: true)
        let decline = element("phone.consent.decline")
        XCTAssertTrue(element("phone.consent.accept").waitForExistence(timeout: delay + 20), "answering asks for the consent")
        try await Task.sleep(for: .seconds(2))  // the outcome is reported and the card would be there by now
        expectNoFailure("while the consent is asked")
        if !siri { frames("anruf-zustimmung-\(look)", ["phone.consent.accept", "phone.consent.decline"]) }
        decline.tap()
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: 10), "declined: the card shows")
        expectLabel("call.notice", contains: Self.failed)
        if !siri { frames("anruf-abgelehnte-zustimmung-\(look)", ["call.notice.all"]) }
    }

    func testConversationThatFailsAfterTheConsentShowsTheFailureLight() async throws { try await failsAfterConsent(dark: false) }
    func testConversationThatFailsAfterTheConsentShowsTheFailureDark() async throws { try await failsAfterConsent(dark: true) }

    private func failsAfterConsent(dark: Bool) async throws {
        guard ProcessInfo.processInfo.environment["TODO_UITEST_PHONE"] == "1" else { throw XCTSkip("run scripts/ui-tests.sh with TODO_UITEST_PHONE=1") }
        let look = dark ? "dunkel" : "hell", call = UUID()
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: call)]], "calls-outcome": ["body": [:]],
                           "phone-start": ["status": 500]])
        launch(dark: dark, push: call, action: "answer", askConsent: true)
        let accept = element("phone.consent.accept")
        XCTAssertTrue(accept.waitForExistence(timeout: delay + 20), "answering asks for the consent")
        try await Task.sleep(for: .seconds(2))
        expectNoFailure("while the consent is asked")
        accept.tap()
        let write = element("phone.write")
        XCTAssertTrue(write.waitForExistence(timeout: 20), "the conversation does not start")
        try await Task.sleep(for: .seconds(1)) // the sheet is still sliding in
        shot("anruf-fehlerblatt-nach-zustimmung-\(look)")
        write.tap()
        XCTAssertTrue(waitGone(write), "the failure sheet stays")
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: 10), "failed: the card shows")
        expectLabel("call.notice", contains: Self.failed)
        frames("anruf-fehlschlag-nach-zustimmung-\(look)", ["call.notice.all"])
    }

    private func expectNoFailure(_ when: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", Self.failed)).firstMatch.exists,
                       "no „\(Self.failed)“ \(when)", file: file, line: line)
        XCTAssertFalse(element("call.notice").exists, "no card \(when)", file: file, line: line)
    }

    // MARK: Answering without a conversation (B1, B3)

    /// Without OpenAI on the server no conversation can start: the entry's explanation lies over the card and is closed.
    private func explained() throws {
        guard ProcessInfo.processInfo.environment["TODO_UITEST_PHONE"] != "1" else { throw XCTSkip("run without TODO_UITEST_PHONE") }
        let close = element("phone.entry.close")
        XCTAssertTrue(close.waitForExistence(timeout: delay + 20), "the explanation why no conversation starts")
        close.tap()
        XCTAssertTrue(waitGone(close))
    }

    func testAnsweredCallShowsItsReasonAndReportsMissedLight() async throws { try await answered(dark: false) }
    func testAnsweredCallShowsItsReasonAndReportsMissedDark() async throws { try await answered(dark: true) }

    private func answered(dark: Bool) async throws {
        let call = UUID()
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: call)]], "calls-outcome": ["body": [:]]])
        launch(dark: dark, push: call, action: "answer")
        try explained()
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: delay + 20), "answering shows the call on top of the brain thread")
        expectLabel("call.notice.reason", contains: Self.reason)
        expectLabel("call.notice", contains: "Anruf vom Brain")
        // Calling does not work yet, a voice message does: the card says which is which and promises no answer.
        expectLabel("call.notice", contains: "Das Gespräch kam nicht zustande")
        expectLabel("call.notice", contains: "halte das Mikrofon gedrückt für eine Sprachnachricht")
        XCTAssertFalse(element("call.notice").label.contains("schreibt dir das Brain"), "no promise the app cannot keep")
        XCTAssertTrue(app.navigationBars.staticTexts["Brain"].firstMatch.isHittable, "the title Brain stays above the card")
        XCTAssertTrue(element("brain.composer").exists, "the brain thread is open below the card")
        // Since 48BD0E19 the empty thread on iOS names the conversation (`brain.emptyHintCall`).
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "sprich mit dem Brain")).firstMatch.exists,
                      "the empty thread below is the one of the phone")
        try await expectOutcomes(["missed"], "no conversation: reported as missed, never answered")
        frames("anruf-angenommen-grund-\(dark ? "dunkel" : "hell")", ["call.notice.all"])

        element("call.notice.all").tap()
        // The server says missed, but she answered: the list says what both cases share, no conversation.
        XCTAssertTrue(row("Kein Gespräch").waitForExistence(timeout: 10))
        XCTAssertTrue(row("Nicht angenommen oder ohne Gespräch beendet.").exists)
        XCTAssertFalse(row("Verpasst").exists, "an answered call is never called missed")
        XCTAssertTrue(row(Self.reason).exists, "the list shows the reason")
        for state in ["Abgelehnt", "Nicht erreicht", "Angenommen"] {
            XCTAssertTrue(row(state).exists, "\(state) in the call list")
        }
        XCTAssertTrue(row("Kein iPhone hat geklingelt.").exists)
        XCTAssertTrue(row("Das Brain hat keinen Grund genannt.").exists)
        XCTAssertTrue(app.staticTexts["Sag zu Siri: „Brain mit Todolino anrufen“."].exists)
        frames("anrufe-liste-\(dark ? "dunkel" : "hell")", ["calls.siri.allow"])
        element("calls.siri.allow").tap()
        XCTAssertTrue(app.staticTexts["Siri ist für Todolino eingeschaltet."].waitForExistence(timeout: 5), "allowing Siri shows it is on")
        closeSheet()
        element("call.notice.close").tap()
        XCTAssertTrue(waitGone(element("call.notice")), "the card closes")
    }

    /// Largest text size: the card stays short (title, the start of the reason, one button) so the thread stays usable;
    /// "Ganzen Grund lesen" opens the list, where the whole reason and the hint scroll like any list.
    func testCardAtLargestTextLight() async throws { try await largest(dark: false) }
    func testCardAtLargestTextDark() async throws { try await largest(dark: true) }

    private func largest(dark: Bool) async throws {
        let call = UUID()
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: call)]], "calls-outcome": ["body": [:]]])
        launch(dark: dark, push: call, action: "answer", largeText: true)
        try explained()
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: delay + 20))
        XCTAssertTrue(element("call.notice.more").waitForExistence(timeout: 5), "a button says that there is more")
        frames("anruf-angenommen-grosse-schrift-\(dark ? "dunkel" : "hell")", ["call.notice.more"])
        expectLabel("call.notice.reason", contains: Self.reason)
        // Why the call ended and how to answer stays on the short card, not only behind the button.
        XCTAssertTrue(element("call.notice.shortHint").isHittable, "the short hint is on the screen")
        expectLabel("call.notice.shortHint", contains: "Kein Gespräch zustande gekommen, darum ist der Anruf beendet")
        expectLabel("call.notice.shortHint", contains: "Nachricht oder Sprachnachricht")
        XCTAssertTrue(element("call.notice.close").isHittable, "close is reachable")
        XCTAssertTrue(element("call.notice.more").isHittable, "and is on the screen without scrolling inside the card")
        XCTAssertTrue(element("brain.composer").isHittable, "the thread's input stays usable below the card")
        XCTAssertFalse(app.staticTexts["Noch keine Nachrichten"].exists,
                       "no empty-thread text cut off between card and input; the card says what to do")
        element("call.notice.more").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Das Gespräch kam nicht zustande")).firstMatch
            .waitForExistence(timeout: 10), "the hint is in the list")
        // The hint and Siri come first; at this size the calls start further down.
        for _ in 0..<6 where !row(Self.reason).exists { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(row(Self.reason).waitForExistence(timeout: 10), "the whole reason is in the list")
        XCTAssertTrue(row("Kein Gespräch").exists)
        shot("anrufe-liste-grosse-schrift-\(dark ? "dunkel" : "hell")")
    }

    func testDeclinedCallReportsDeclinedAndLeavesTheAppWhereItWas() async throws {
        let call = UUID()
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: call)]], "calls-outcome": ["body": [:]]])
        launch(dark: false, push: call, action: "decline")
        XCTAssertFalse(element("brain.composer").waitForExistence(timeout: delay + 4), "declining does not open the brain")
        XCTAssertFalse(element("call.notice").exists)
        XCTAssertEqual(app.state, .runningForeground)
        try await expectOutcomes(["declined"], "declining reports declined")
    }

    /// The real PushKit path: the push is reported to CallKit (which the simulator ends at once); the app keeps running.
    func testVoIPPushThroughCallKitKeepsTheAppRunning() async throws {
        try await control([:])
        launch(dark: false, push: UUID(), action: nil)
        try await Task.sleep(for: .seconds(delay + 4))
        XCTAssertEqual(app.state, .runningForeground, "every VoIP push is reported, so iOS does not end the app")
        XCTAssertFalse(element("call.notice").exists, "a call nobody answered shows no card")
    }

    /// A real call of the backend (no APNs key: it reaches no device): after the consent is declined the card shows the
    /// reason the server stored, read through GET /v1/calls/{id}, and the list has the call. Since server 1.96.0 no call
    /// rings without voice on the server, so this needs `TODO_UITEST_PHONE=1`.
    func testRealCallShowsTheServersReason() async throws {
        guard ProcessInfo.processInfo.environment["TODO_UITEST_PHONE"] == "1" else { throw XCTSkip("run scripts/ui-tests.sh with TODO_UITEST_PHONE=1") }
        let reason = "Echter Anruf \(UUID().uuidString.prefix(8))"
        let call = try await startRealCall(reason: reason)
        try await control([:])
        launch(dark: false, push: call, action: "answer", askConsent: true)
        let decline = element("phone.consent.decline")
        XCTAssertTrue(element("phone.consent.accept").waitForExistence(timeout: delay + 20), "answering asks for the consent")
        try await Task.sleep(for: .seconds(2)) // the sheet is still sliding in
        decline.tap()
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: 10), "declined: the card shows")
        expectLabel("call.notice.reason", contains: reason)
        element("call.notice.all").tap()
        XCTAssertTrue(row(reason).waitForExistence(timeout: 10), "the call is in the list")
        shot("anruf-echter-server-liste")
    }

    // MARK: Callback (B1, B2)

    func testSiriCallBackShowsTheLatestCallLight() async throws { try await siri(dark: false) }
    func testSiriCallBackShowsTheLatestCallDark() async throws { try await siri(dark: true) }

    private func siri(dark: Bool) async throws {
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: nil)]], "calls-outcome": ["body": [:]]])
        launch(dark: dark, push: nil, action: "siri")
        try explained()
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: delay + 20), "Siri's callback shows the latest call")
        expectLabel("call.notice", contains: "Rückruf ans Brain")
        expectLabel("call.notice.reason", contains: Self.reason)
        expectLabel("call.notice", contains: "Das Gespräch kam nicht zustande")
        expectLabel("call.notice", contains: "halte das Mikrofon gedrückt für eine Sprachnachricht")
        XCTAssertTrue(app.navigationBars.staticTexts["Brain"].firstMatch.isHittable, "the title Brain stays above the card")
        try await expectOutcomes([], "a callback reports nothing")
        frames("rueckruf-siri-\(dark ? "dunkel" : "hell")", ["call.notice.all"])
    }

    func testCallbackCardAtLargestTextLight() async throws { try await callbackLargest(dark: false) }
    func testCallbackCardAtLargestTextDark() async throws { try await callbackLargest(dark: true) }

    private func callbackLargest(dark: Bool) async throws {
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: nil)]], "calls-outcome": ["body": [:]]])
        launch(dark: dark, push: nil, action: "siri", largeText: true)
        try explained()
        XCTAssertTrue(element("call.notice").waitForExistence(timeout: delay + 20))
        expectLabel("call.notice", contains: "Rückruf ans Brain")
        XCTAssertTrue(element("call.notice.more").waitForExistence(timeout: 5))
        XCTAssertTrue(element("call.notice.shortHint").isHittable, "the short hint is on the screen")
        expectLabel("call.notice.shortHint", contains: "Kein Gespräch zustande gekommen")
        expectLabel("call.notice.shortHint", contains: "Nachricht oder Sprachnachricht")
        XCTAssertTrue(element("call.notice.more").isHittable)
        XCTAssertTrue(element("brain.composer").isHittable)
        frames("rueckruf-grosse-schrift-\(dark ? "dunkel" : "hell")", ["call.notice.more"])
    }

    /// "Siri erlauben" is shown above (not decided yet); here Siri was switched off, and on.
    func testSiriSwitchedOffAndOnLight() async throws { try await siriStates(dark: false) }
    func testSiriSwitchedOffAndOnDark() async throws { try await siriStates(dark: true) }

    private func siriStates(dark: Bool) async throws {
        let look = dark ? "dunkel" : "hell"
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: nil)]]])
        launch(dark: dark, push: nil, action: nil, select: "brain", siriStatus: "denied")
        XCTAssertTrue(element("calls.open").waitForExistence(timeout: 30))
        element("calls.open").tap()
        XCTAssertTrue(app.staticTexts["Siri ist für Todolino ausgeschaltet."].waitForExistence(timeout: 10))
        XCTAssertTrue(element("calls.siri.settings").isHittable, "a way to switch it on")
        frames("anrufe-siri-aus-\(look)", ["calls.siri.settings"])
        app.terminate()

        launch(dark: dark, push: nil, action: nil, select: "brain", siriStatus: "authorized")
        XCTAssertTrue(element("calls.open").waitForExistence(timeout: 30))
        element("calls.open").tap()
        XCTAssertTrue(app.staticTexts["Siri ist für Todolino eingeschaltet."].waitForExistence(timeout: 10))
        XCTAssertFalse(element("calls.siri.allow").exists, "nothing left to allow")
        shot("anrufe-siri-an-\(look)")
    }

    func testSiriIgnoresSomebodyElse() async throws {
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: nil)]]])
        launch(dark: false, push: nil, action: "siri", siriName: "Mama")
        XCTAssertFalse(element("call.notice").waitForExistence(timeout: delay + 6), "only the brain is ours")
    }

    // MARK: List states (B3)

    func testCallListEmptyFailedAndUnavailableLight() async throws { try await listStates(dark: false) }
    func testCallListEmptyFailedAndUnavailableDark() async throws { try await listStates(dark: true) }

    private func listStates(dark: Bool) async throws {
        let look = dark ? "dunkel" : "hell"
        // The first load from a slow server shows placeholders (later opens keep the calls already loaded), then empty.
        try await control(["calls-list": ["delay": 15, "body": ["items": [Any]()]]])
        launch(dark: dark, push: nil, action: nil, select: "brain")
        XCTAssertTrue(element("calls.open").waitForExistence(timeout: 30))
        element("calls.open").tap()
        XCTAssertTrue(element("calls.loading").waitForExistence(timeout: 3), "loading shows placeholders")
        shot("anrufe-laden-\(look)")
        XCTAssertTrue(app.staticTexts["Noch keine Anrufe"].waitForExistence(timeout: 30))
        shot("anrufe-leer-\(look)")

        try await control(["calls-list": ["status": 500]])
        closeSheet()
        element("calls.open").tap()
        XCTAssertTrue(app.staticTexts["Anrufe nicht geladen"].waitForExistence(timeout: 10))
        frames("anrufe-fehler-\(look)", ["calls.retry"])

        // A call rings for at most 45 s: the ringing row is a few seconds old.
        try await control(["calls-list": ["body": ["items": Self.sampleCalls(ringing: nil, ringingNow: true)]]])
        element("calls.retry").tap()
        XCTAssertTrue(row("Abgelehnt").waitForExistence(timeout: 10), "retry loads the calls")
        XCTAssertTrue(row("Klingelt").exists, "a call that rings right now")

        try await control(["calls-list": ["status": 404]])
        closeSheet()
        element("calls.open").tap()
        XCTAssertTrue(app.staticTexts["Anrufe gibt es hier noch nicht"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Dein Server kennt noch keine Anrufe vom Brain."].exists)
        shot("anrufe-nicht-verfuegbar-\(look)")
    }

    // MARK: Helpers

    static let reason = "Die Abnahme für „Telefon T3“ wartet auf deine Entscheidung."

    /// One call per settled state, newest first; `ringing` is the call that just rang (missed once the app reported it),
    /// `ringingNow` adds a call that rings at this moment.
    private static func sampleCalls(ringing: UUID?, ringingNow: Bool = false) -> [[String: Any]] {
        let now = Date()
        func call(_ id: UUID, _ status: String, _ reason: Any, minutesAgo: Double, devices: Int = 1) -> [String: Any] {
            let started = ISO8601DateFormatter().string(from: now.addingTimeInterval(-minutesAgo * 60))
            return ["id": id.uuidString.lowercased(), "status": status, "callerName": "Todolino", "reason": reason,
                    "startedAt": started, "outcomeAt": status == "ringing" ? NSNull() : started as Any, "deliveredDevices": devices]
        }
        return (ringingNow ? [call(UUID(), "ringing", "Der Build 37 ist hochgeladen.", minutesAgo: 0.1)] : []) + [
            call(ringing ?? UUID(), "missed", reason, minutesAgo: 1),
            call(UUID(), "declined", "Der Server antwortet seit zehn Minuten nicht.", minutesAgo: 60 * 20),
            call(UUID(), "missed", "Deine Wochenplanung ist fertig.", minutesAgo: 60 * 30, devices: 0),
            call(UUID(), "answered", NSNull(), minutesAgo: 60 * 50),
        ]
    }

    private func launch(dark: Bool, push call: UUID?, action: String?, siriName: String? = nil, select: String? = nil, largeText: Bool = false,
                        siriStatus: String = "notDetermined", askConsent: Bool = false) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        if let call { app.launchEnvironment["TODO_DEBUG_VOIP_PUSH"] = #"{"callID":"\#(call.uuidString)","callerName":"Todolino"}"# }
        app.launchEnvironment["TODO_DEBUG_VOIP_DELAY"] = "\(delay)"
        if let action { app.launchEnvironment["TODO_DEBUG_VOIP_ACTION"] = action }
        if let siriName { app.launchEnvironment["TODO_DEBUG_SIRI_NAME"] = siriName }
        if let select { app.launchEnvironment["TODO_DEBUG_SELECT"] = select }
        app.launchEnvironment["TODO_DEBUG_PHONE_SILENT"] = "1"
        if askConsent { app.launchEnvironment["TODO_DEBUG_PHONE_CONSENT"] = "ask" }
        app.launchEnvironment["TODO_DEBUG_SIRI_STATUS"] = siriStatus
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// A row of the call list whose (combined) label contains `text`.
    private func row(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "calls.row").matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func expectLabel(_ id: String, contains text: String, file: StaticString = #filePath, line: UInt = #line) {
        let el = element(id)
        let found = el.label.contains(text) || el.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS %@", text)).count > 0
            || el.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).count > 0
        XCTAssertTrue(found, "\(id) shows „\(text)“ (label: \(el.label))", file: file, line: line)
    }

    private func closeSheet() {
        app.buttons["Fertig"].tap()
        XCTAssertTrue(waitGone(app.navigationBars["Anrufe vom Brain"]), "the call list closes")
    }

    private func waitGone(_ el: XCUIElement) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: el)
        return XCTWaiter().wait(for: [gone], timeout: 30) == .completed
    }

    private func control(_ rules: [String: Any]) async throws {
        var r = URLRequest(url: URL(string: proxy + "/__control")!)
        r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: rules)
        _ = try await URLSession.shared.data(for: r)
    }

    /// The outcomes the app sent (`calls-outcome` in the proxy log), oldest first, after the call settled.
    private func expectOutcomes(_ expected: [String], _ message: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        try await Task.sleep(for: .seconds(1.5))
        let (data, _) = try await URLSession.shared.data(from: URL(string: proxy + "/__log")!)
        let log = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        let sent = log.filter { $0["rule"] as? String == "calls-outcome" }.compactMap { ($0["request"] as? [String: Any])?["status"] as? String }
        XCTAssertEqual(sent, expected, message, file: file, line: line)
    }

    /// The `callID` of each conversation the app started (`phone-start` in the proxy log; nil: none sent).
    private func expectConversationCalls(_ expected: [String?], _ message: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        try await Task.sleep(for: .seconds(1.5))  // the proxy logs a request once it is answered
        let (data, _) = try await URLSession.shared.data(from: URL(string: proxy + "/__log")!)
        let log = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        let sent = log.filter { $0["rule"] as? String == "phone-start" }.map { ($0["request"] as? [String: Any])?["callID"] as? String }
        XCTAssertEqual(sent, expected, message, file: file, line: line)
    }

    /// `POST /v1/calls` on the backend as the brain does it. In the server's quiet hours (22:00 to 07:00 Berlin) the account's
    /// own quiet window is moved to a minute three hours away (`PUT /v1/me/call-settings`, scratch backend), so the test does
    /// not depend on the time of day.
    private func startRealCall(reason: String) async throws -> UUID {
        func send(_ method: String, _ path: String, _ body: [String: Any]) async throws -> (Data, Int?) {
            var r = URLRequest(url: URL(string: server + path)!)
            r.httpMethod = method
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await URLSession.shared.data(for: r)
            return (data, (response as? HTTPURLResponse)?.statusCode)
        }
        var (data, status) = try await send("POST", "/v1/calls", ["reason": reason])
        if status == 409, String(decoding: data, as: UTF8.self).contains("quiet_hours") {
            var berlin = Calendar(identifier: .gregorian)
            berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
            let now = berlin.component(.hour, from: Date()) * 60 + berlin.component(.minute, from: Date())
            func text(_ minute: Int) -> String { String(format: "%02d:%02d", (minute % 1440) / 60, minute % 60) }
            let (_, put) = try await send("PUT", "/v1/me/call-settings", ["quietStart": text(now + 180), "quietEnd": text(now + 181)])
            guard put == 200 else { throw XCTSkip("server quiet hours and the window could not be moved (\(put ?? 0))") }
            (data, status) = try await send("POST", "/v1/calls", ["reason": reason])
        }
        // Since server 1.96.0 no call rings without voice on the server.
        if status == 409, String(decoding: data, as: UTF8.self).contains("voice_unavailable") {
            throw XCTSkip("server has no voice: no real call can be started")
        }
        XCTAssertEqual(status, 201, String(decoding: data, as: UTF8.self))
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return try XCTUnwrap((json?["id"] as? String).flatMap(UUID.init(uuidString:)))
    }

    /// The screenshot plus the frames (points) of the given buttons, for measuring their text contrast
    /// (`frames.json` next to the pictures: {"<picture>": {"<id>": [x, y, w, h]}}).
    private func frames(_ name: String, _ ids: [String]) {
        shot(name)
        guard let out else { return }
        let url = URL(fileURLWithPath: "\(out)/frames.json")
        var all = (try? JSONSerialization.jsonObject(with: Data(contentsOf: url))) as? [String: Any] ?? [:]
        var mine: [String: [Double]] = [:]
        for id in ids where element(id).exists {
            let f = element(id).frame
            mine[id] = [f.minX, f.minY, f.width, f.height].map(Double.init)
        }
        all["iphone-\(name).png"] = mine
        try? JSONSerialization.data(withJSONObject: all, options: [.sortedKeys]).write(to: url)
    }

    private func shot(_ name: String) {
        guard let out else { return }
        Thread.sleep(forTimeInterval: 1.5)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/iphone-\(name).png"))
    }
}
