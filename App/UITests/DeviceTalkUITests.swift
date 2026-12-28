import XCTest

/// Card 622FE789, finding B2: the held talk key of the bar while it records, after sending, after discarding and when the
/// message does not get through. Real backend behind `scripts/selection-proxy.py`; `TODO_DEBUG_VOICE_FILE` stands in for
/// the microphone the simulator lacks.
final class DeviceTalkUITests: XCTestCase {
    private var app: XCUIApplication!
    private var proxy: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let text = env["TODO_UITEST_DELAY_PROXY"], let url = URL(string: text), let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_DELAY_PROXY / TODO_UITEST_TOKEN not set")
        }
        proxy = url
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = text
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "feed"
        app.launchEnvironment["TODO_DEBUG_PHONE_ACCOUNT"] = #"{"allowed":true,"routeConfigured":true,"brainReachable":true}"#
        app.launchEnvironment["TODO_DEBUG_VOICE_FILE"] = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "Fixtures/voice-sample.m4a").path
        app.launchEnvironment["TODO_DEBUG_VOICE_MUTE"] = "1"
        app.launchEnvironment["TODO_DEBUG_VOICE_CONSENT"] = "granted"
        app.launchEnvironment["TODO_DEBUG_TALK_RESET"] = "1"
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", "system"]
    }

    func testHeldKeyInLight() async throws { try await heldKey("light") }
    func testHeldKeyInDark() async throws { try await heldKey("dark") }

    private func heldKey(_ look: String) async throws {
        try await rules("{}")
        try await appearance(look)
        app.launch()
        let talk = app.buttons["phone.entry"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        let key = talk.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        // The consent of the debug account is stored once the first reload is through.
        XCTAssertTrue(app.descendants(matching: .any)["day.meter"].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        // Visited once before, so a screen kept alive from earlier would show up as well.
        openBrain()
        backToForYou()

        shot("talk-idle-\(look)")
        during(1.8, "talk-recording-\(look)")
        key.press(forDuration: 3)
        XCTAssertTrue(note("An das Brain gesendet").waitForExistence(timeout: 15), "sent")
        shot("talk-sent-\(look)")

        during(3.0, "talk-discard-armed-\(look)")
        key.press(forDuration: 1.5, thenDragTo: key.withOffset(CGVector(dx: -220, dy: 0)), withVelocity: .default,
                  thenHoldForDuration: 2.5)
        XCTAssertTrue(note("Aufnahme verworfen.").waitForExistence(timeout: 5), "discarded")
        shot("talk-discarded-\(look)")

        try await rules(#"{"brain-post": {"status": 500}}"#)
        key.press(forDuration: 2)
        XCTAssertTrue(note("Nicht gesendet. Die Aufnahme liegt im Brain.").waitForExistence(timeout: 15), "not sent")
        shot("talk-failed-\(look)")
        try await rules("{}")

        // "Die Aufnahme liegt im Brain": it is there, with its way out.
        openBrain()
        XCTAssertTrue(failedMessage.waitForExistence(timeout: 10), "the recording waits in the Brain")
        XCTAssertTrue(app.buttons["brain.retry"].firstMatch.isHittable, "it can be sent again")
        shot("brain-failed-\(look)")

        // That recording still waits in #brain; after a restart the next one goes through and must be called sent.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["day.meter"].firstMatch.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 3)
        key.press(forDuration: 2)
        XCTAssertTrue(note("An das Brain gesendet").waitForExistence(timeout: 15), "sent, although an older one waits")

        // After the restart it is still there, and "retry" delivers it.
        openBrain()
        XCTAssertTrue(failedMessage.waitForExistence(timeout: 10), "still in the Brain after a restart")
        app.buttons["brain.retry"].firstMatch.tap()
        XCTAssertTrue(failedMessage.waitForNonExistence(timeout: 20), "delivered on retry")
        shot("brain-delivered-\(look)")
        try await appearance("light")
    }

    private var failedMessage: XCUIElement { app.descendants(matching: .any)["brain.sendFailed"].firstMatch }

    /// The way a person takes on the iPhone: "Für dich", further down, "Brain".
    private func openBrain() {
        let row = app.buttons["moreViews.brain"]
        if !row.exists { backToForYou() }
        for _ in 0..<10 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.isHittable, "Brain row on For you")
        row.tap()
        XCTAssertTrue(app.textViews["brain.composer"].waitForExistence(timeout: 10)
            || app.textFields["brain.composer"].waitForExistence(timeout: 5), "Brain screen")
    }

    private func backToForYou() {
        app.tabBars.buttons.firstMatch.tap()
        let back = app.navigationBars.buttons["Für dich"].firstMatch
        if back.exists { back.tap() }
    }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"])
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: helper + "/appearance/" + look)))
    }

    private func note(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    /// A screenshot while the blocking press is still running.
    private func during(_ seconds: TimeInterval, _ name: String) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { self.shot(name) }
    }

    private func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["TODO_UITEST_SHOTS"] {
            try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
    }

    private func rules(_ body: String) async throws {
        var request = URLRequest(url: proxy.appending(path: "__control"))
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
    }
}
