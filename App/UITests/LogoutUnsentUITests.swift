import XCTest

/// Card 0B4637C0: "Abmelden" asks first while changes are unsent. Real app, real local server; the loopback proxy of
/// `scripts/ui-tests.sh` fails the sync push, so the new task stays queued. Look through the helper's /appearance.
final class LogoutUnsentUITests: XCTestCase {
    private var app: XCUIApplication!
    private var proxy = "", helper = ""
    private var out: String?

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"], let helper = env["TODO_UITEST_HELPER"]
        else { throw XCTSkip("run through scripts/ui-tests.sh") }
        self.proxy = proxy; self.helper = helper; out = env["TODO_TOUR_OUT"]
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "today"
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "YES"]
    }

    override func tearDown() {
        if !proxy.isEmpty { try? call(proxy + "/__control", body: "{}"); try? call(helper + "/appearance/light") }
    }

    func testUnsentChangesAskFirstAndCancelKeepsThem() throws {
        try call(helper + "/appearance/light")
        try call(proxy + "/__control", body: #"{"mutations":{"status":503},"logout":{"status":500}}"#)
        app.launch()
        let title = "Blumen gießen"
        XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 60))
        app.buttons["quickAddButton"].tap()
        let field = app.textFields["quickAddTitle"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.typeText(title)
        app.buttons["quickAddSave"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 20))

        let question = app.alerts.matching(NSPredicate(format: "label CONTAINS %@", "noch nicht gesendet")).firstMatch
        tapSignOut(picture: "menue-hell")
        XCTAssertTrue(question.waitForExistence(timeout: 10), "signed out without asking")
        shot("frage-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("frage-dunkel")
        try call(helper + "/appearance/light")
        question.buttons["Abbrechen"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
        XCTAssertFalse(loginScreen.exists, "Abbrechen signed out")
        // The sync bar still counts the queued changes (quick add: the task and its date).
        let waiting = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "warten auf Übertragung")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 10), "the unsent changes are gone")
        shot("nach-abbrechen-hell")

        // The other way to sign out: the button at the end of the settings.
        app.buttons["accountMenu"].tap()
        app.buttons["Einstellungen"].tap()
        openSettingsPage(app, "account")
        let button = app.buttons["Abmelden"]
        for _ in 0..<12 where !(button.exists && button.isHittable && button.frame.maxY < app.frame.height * 0.88) { app.swipeUp() }
        button.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10), "settings: signed out without asking")
        question.buttons["Trotzdem abmelden"].tap()
        XCTAssertTrue(loginScreen.waitForExistence(timeout: 40), "signed out after confirming")
        shot("abgemeldet-hell")
    }

    func testNothingUnsentSignsOutAtOnce() throws {
        // The forced error keeps the server session, which both tests use.
        try call(proxy + "/__control", body: #"{"logout":{"status":500}}"#)
        app.launch()
        XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 60))
        tapSignOut()
        XCTAssertTrue(loginScreen.waitForExistence(timeout: 40), "signed out")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    private var loginScreen: XCUIElement { app.buttons["Mit Passkey anmelden"] }

    private func tapSignOut(picture: String? = nil) {
        let avatar = app.buttons["accountMenu"], entry = app.buttons["Abmelden"]
        XCTAssertTrue(avatar.waitForExistence(timeout: 30))
        for _ in 0..<3 where !entry.exists {
            avatar.tap()
            _ = entry.waitForExistence(timeout: 10)
        }
        if let picture { Thread.sleep(forTimeInterval: 1); shot(picture) }
        entry.tap()
    }

    private func call(_ url: String, body: String? = nil) throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: url)))
        if let body { request.httpMethod = "POST"; request.httpBody = Data(body.utf8) }
        let done = expectation(description: url)
        URLSession.shared.dataTask(with: request) { _, _, _ in done.fulfill() }.resume()
        wait(for: [done], timeout: 30)
    }

    private func shot(_ name: String) {
        let image = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out { try? image.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png")) }
    }
}
