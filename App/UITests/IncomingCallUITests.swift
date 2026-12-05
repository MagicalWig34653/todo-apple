import XCTest

/// A brain call rings through CallKit (card 20B90D05). Simulators get no VoIP pushes: the debug build hands the server's
/// payload to the same entry the PushKit delegate uses (`TODO_DEBUG_VOIP_PUSH`). The ringing screen is the system's
/// (InCallService); answering runs the CallKit answer action. Until the T2-U conversation (48BD0E19) is on main the call
/// then ends and the brain thread opens (seam `CallConversationStarting`). Needs `TODO_UITEST_SERVER` and
/// `TODO_UITEST_TOKEN` (`scripts/ui-tests.sh`); optional `TODO_TOUR_OUT` for the screenshots.
final class IncomingCallUITests: XCTestCase {
    private var server = "", token = "", out: String?
    private let inCall = XCUIApplication(bundleIdentifier: "com.apple.InCallService")
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token; out = env["TODO_TOUR_OUT"]
    }

    func testBrainCallRingsAndAnsweringOpensTheBrainLight() throws { try ringAndAnswer(dark: false) }
    func testBrainCallRingsAndAnsweringOpensTheBrainDark() throws { try ringAndAnswer(dark: true) }

    func testDeclinedBrainCallLeavesTheAppWhereItWas() throws {
        let app = launch(dark: false)
        let decline = try ringingButton(["Ablehnen", "Decline"])
        decline.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertFalse(app.buttons["brain.mic"].waitForExistence(timeout: 3), "declining does not open the brain")
        app.terminate()
    }

    // MARK: Helpers

    private func ringAndAnswer(dark: Bool) throws {
        let app = launch(dark: dark)
        let accept = try ringingButton(["Annehmen", "Accept"])
        shot("anruf-klingelt-\(dark ? "dunkel" : "hell")")
        accept.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "the app comes back after the call")
        XCTAssertTrue(app.buttons["brain.mic"].waitForExistence(timeout: 20), "answering opens the brain thread")
        shot("anruf-angenommen-\(dark ? "dunkel" : "hell")")
        app.terminate()
    }

    private func launch(dark: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_VOIP_PUSH"] = #"{"callID":"\#(UUID().uuidString)","callerName":"Todolino"}"#
        app.launchEnvironment["TODO_DEBUG_VOIP_DELAY"] = "4"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        app.launch()
        return app
    }

    /// The accept/decline button of the ringing call, in the call banner or the full-screen call (either system process).
    private func ringingButton(_ labels: [String]) throws -> XCUIElement {
        let predicate = NSPredicate(format: "label IN %@", labels)
        let deadline = Date().addingTimeInterval(25)
        while Date() < deadline {
            for host in [inCall, springboard] {
                let button = host.buttons.matching(predicate).firstMatch
                if button.exists { return button }
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("CallKit showed no ringing call with \(labels)")
        throw XCTestError(.failureWhileWaiting)
    }

    private func shot(_ name: String) {
        guard let out else { return }
        Thread.sleep(forTimeInterval: 1.5)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/iphone-\(name).png"))
    }
}
