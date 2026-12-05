import XCTest

/// A brain call through PushKit and CallKit (card 20B90D05). Simulators get no VoIP pushes, so the debug build hands the
/// server's payload to the PushKit entry (`TODO_DEBUG_VOIP_PUSH`). The simulator's CallKit shows no incoming call and ends
/// it at once; `TODO_DEBUG_VOIP_ACTION` therefore answers or declines through the same ledger transitions as the system's
/// buttons. The system's ringing screen itself needs a device (docs/STATUS.md). Until the T2-U conversation (48BD0E19)
/// is on main, answering ends the call and opens the brain thread (seam `CallConversationStarting`). Needs
/// `TODO_UITEST_SERVER` and `TODO_UITEST_TOKEN` (`scripts/ui-tests.sh`); optional `TODO_TOUR_OUT` for the screenshots.
final class IncomingCallUITests: XCTestCase {
    private var server = "", token = "", out: String?
    private let delay = 2.0

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token; out = env["TODO_TOUR_OUT"]
    }

    func testAnsweredBrainCallOpensTheBrainLight() throws { try answer(dark: false) }
    func testAnsweredBrainCallOpensTheBrainDark() throws { try answer(dark: true) }

    func testDeclinedBrainCallLeavesTheAppWhereItWas() throws {
        let app = launch(dark: false, action: "decline")
        XCTAssertFalse(composer(app).waitForExistence(timeout: delay + 4), "declining does not open the brain")
        XCTAssertEqual(app.state, .runningForeground)
        app.terminate()
    }

    /// The real PushKit path: the push is reported to CallKit (which the simulator ends at once); the app keeps running.
    func testVoIPPushThroughCallKitKeepsTheAppRunning() throws {
        let app = launch(dark: false, action: nil)
        Thread.sleep(forTimeInterval: delay + 4)
        XCTAssertEqual(app.state, .runningForeground, "every VoIP push is reported, so iOS does not end the app")
        XCTAssertFalse(composer(app).exists, "a call nobody answered does not open the brain")
        app.terminate()
    }

    // MARK: Helpers

    private func answer(dark: Bool) throws {
        let app = launch(dark: dark, action: "answer")
        XCTAssertTrue(composer(app).waitForExistence(timeout: delay + 20), "answering opens the brain thread")
        shot("anruf-angenommen-\(dark ? "dunkel" : "hell")")
        app.terminate()
    }

    private func composer(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["brain.composer"] }

    private func launch(dark: Bool, action: String?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_VOIP_PUSH"] = #"{"callID":"\#(UUID().uuidString)","callerName":"Todolino"}"#
        app.launchEnvironment["TODO_DEBUG_VOIP_DELAY"] = "\(delay)"
        if let action { app.launchEnvironment["TODO_DEBUG_VOIP_ACTION"] = action }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        app.launch()
        return app
    }

    private func shot(_ name: String) {
        guard let out else { return }
        Thread.sleep(forTimeInterval: 1.5)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/iphone-\(name).png"))
    }
}
