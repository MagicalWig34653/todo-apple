import XCTest

/// Card 5EFACBBD end to end: an administrator manages who may use the assistant in the real app against a real
/// server. Seed and proxy come from scripts/ui-tests-assignments.sh (`TODO_ASSIGN_ONLY=AssistantAccountsUITests`):
/// Anna is the administrator, Bert is not. Pictures land in `TODO_TOUR_OUT`.
final class AssistantAccountsUITests: XCTestCase {
    private struct Account: Decodable { let userID: UUID; let token: String }
    private struct Seed: Decodable { let anna, bert: Account }
    private var seed: Seed!
    private var proxy = "", backend = "", look = "hell"
    private var out: String?

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let json = env["TODO_ASSIGN_JSON"], let proxy = env["TODO_ASSIGN_PROXY"], let backend = env["TODO_ASSIGN_BACKEND"] else {
            throw XCTSkip("TODO_ASSIGN_* not set (run through scripts/ui-tests-assignments.sh)")
        }
        seed = try JSONDecoder().decode(Seed.self, from: Data(json.utf8))
        self.proxy = proxy; self.backend = backend
        out = env["TODO_TOUR_OUT"]; look = env["TODO_PROOF_LOOK"] ?? "hell"
        continueAfterFailure = false
        try setRules([:])
        for account in [seed.anna, seed.bert] { _ = try send("DELETE", path(account), token: seed.anna.token) }
    }

    override func tearDownWithError() throws { if seed != nil { try setRules([:]) } }

    func testAdministratorAddsAndRemovesAccounts() throws {
        var app = openSettings(seed.anna)
        let add = app.buttons["settings.assistant.add"]
        scroll(app, to: add)
        XCTAssertTrue(app.staticTexts["Noch keine Konten eingetragen."].exists, "empty list")
        try shot(app, "1-leer")

        add.tap()
        XCTAssertTrue(app.buttons["Bert"].waitForExistence(timeout: 10), "Bert can be added")
        try shot(app, "2-auswahl")
        app.buttons["Bert"].tap()
        XCTAssertTrue(app.buttons["settings.assistant.remove.Bert"].waitForExistence(timeout: 20), "Bert is listed")
        XCTAssertTrue(app.staticTexts["Bert hat jetzt Zugang zum Assistenten."].waitForExistence(timeout: 5))
        XCTAssertEqual(try accountNames(), ["Bert"])
        try shot(app, "3-eingetragen")

        scroll(app, to: add)
        add.tap()
        XCTAssertFalse(app.buttons["Bert"].exists, "an account on the list is not offered again")
        app.buttons["Anna"].tap()
        XCTAssertTrue(app.buttons["settings.assistant.remove.Anna"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Alle Konten haben schon Zugang."].waitForExistence(timeout: 5))
        XCTAssertEqual(try accountNames(), ["Anna", "Bert"])
        try shot(app, "4-alle")

        // The list is lazy: after scrolling to the add button, Bert's row may be gone above the screen.
        let removeBert = app.buttons["settings.assistant.remove.Bert"]
        for _ in 0..<8 where !(removeBert.exists && removeBert.isHittable) { app.swipeDown(velocity: .slow) }
        removeBert.tap()
        XCTAssertTrue(app.buttons["settings.assistant.remove.Bert"].waitForNonExistence(timeout: 20), "Bert is gone")
        XCTAssertTrue(app.staticTexts["Bert hat keinen Zugang mehr."].waitForExistence(timeout: 5))
        XCTAssertEqual(try accountNames(), ["Anna"])
        try shot(app, "5-entfernt")

        // The server keeps it: a fresh start shows the same list.
        app.terminate()
        app = openSettings(seed.anna)
        scroll(app, to: app.buttons["settings.assistant.add"])
        XCTAssertTrue(app.buttons["settings.assistant.remove.Anna"].exists)
        XCTAssertFalse(app.buttons["settings.assistant.remove.Bert"].exists)
    }

    func testAFailedReadIsShownAndCanBeRepeated() throws {
        try setRules(["assistant-access": ["status": 500]])
        let app = openSettings(seed.anna)
        let reload = app.buttons["settings.assistant.reload"]
        scroll(app, to: reload)
        XCTAssertTrue(app.staticTexts["Die Konten konnten nicht geladen werden."].exists)
        XCTAssertFalse(app.staticTexts["Noch keine Konten eingetragen."].exists, "a failed read is not an empty list")
        try shot(app, "6-fehler")
        try setRules([:])
        reload.tap()
        XCTAssertTrue(app.buttons["settings.assistant.add"].waitForExistence(timeout: 20))
    }

    func testLoadingShowsPlaceholderRowsUntilTheAccountsArrive() throws {
        // Held until the test releases it: on a slow Mac reaching the section can take longer than any fixed delay.
        try setRules(["assistant-access": ["hold": true, "keepalive": true]])
        let app = openSettings(seed.anna)
        let loading = app.descendants(matching: .any)["settings.assistant.loading"].firstMatch
        // Stop as soon as it is on screen: every further swipe waits for the placeholder's animation to end.
        // By frame, not `isHittable`: the hit test of the placeholder retries for tens of seconds on a slow Mac.
        let window = app.windows.firstMatch.frame
        for _ in 0..<20 where !(loading.exists && loading.frame.midY < window.height * 0.85) { app.swipeUp() }
        XCTAssertTrue(loading.exists, "the placeholder is shown while loading")
        XCTAssertTrue(app.staticTexts["Assistent"].exists, "the heading is there while loading")
        XCTAssertFalse(app.staticTexts["Noch keine Konten eingetragen."].exists, "not loaded is not empty")
        try shot(app, "7-laden")
        try setRules([:])
        XCTAssertTrue(app.buttons["settings.assistant.add"].waitForExistence(timeout: 60), "the list replaces the placeholder")
        XCTAssertFalse(loading.exists)
    }

    /// "Erneut laden" shows that something is happening.
    func testReloadingShowsPlaceholderRows() throws {
        try setRules(["assistant-access": ["status": 500]])
        let app = openSettings(seed.anna)
        let reload = app.buttons["settings.assistant.reload"]
        scroll(app, to: reload)
        try setRules(["assistant-access": ["delay": 15]])
        reload.tap()
        XCTAssertTrue(app.descendants(matching: .any)["settings.assistant.loading"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["settings.assistant.add"].waitForExistence(timeout: 30))
    }

    func testSomebodyWhoIsNoAdministratorSeesNoList() throws {
        let app = openSettings(seed.bert)
        XCTAssertTrue(app.buttons["settings.runner.pair"].waitForExistence(timeout: 20), "page of the agent access")
        XCTAssertFalse(app.buttons["settings.assistant.add"].exists)
        XCTAssertFalse(app.buttons["settings.assistant.reload"].exists)
        XCTAssertFalse(app.staticTexts["Noch keine Konten eingetragen."].exists)
    }

    // MARK: Helpers

    private func openSettings(_ account: Account) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = account.token
        app.launchEnvironment["TODO_DEBUG_STILL_PLACEHOLDERS"] = "1"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        // The first launch after an install answers 401 to its first requests; absorb it.
        app.launch(); Thread.sleep(forTimeInterval: 5); app.terminate()
        app.launch()
        app.tabBars.buttons["Projekte"].tap()
        let menu = app.buttons["accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        menu.tap()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.textFields["settings.search"].waitForExistence(timeout: 15), "settings hub")
        // Only an administrator has the page "Konten".
        openSettingsPage(app, account.token == seed.anna.token ? "adminAccounts" : "agentAccess")
        return app
    }

    /// The list is lazy: an element exists only once scrolled to. Keeps a little room below it for the note.
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<20 where !(element.exists && element.isHittable && element.frame.maxY < app.frame.height * 0.75) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element) reachable")
    }

    private func shot(_ app: XCUIApplication, _ name: String) throws {
        Thread.sleep(forTimeInterval: 1)
        let picture = app.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = "konten-\(name)-\(look)"; attachment.lifetime = .keepAlways; add(attachment)
        if let out { try picture.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/konten-\(name)-\(look).png")) }
    }

    private func path(_ account: Account) -> String { "/v1/admin/assistant-access/accounts/\(account.userID.uuidString)" }

    private func accountNames() throws -> [String] {
        let data = try send("GET", "/v1/admin/assistant-access", token: seed.anna.token)
        let overview = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(overview["accounts"] as? [[String: Any]]).compactMap { $0["name"] as? String }
    }

    private func setRules(_ rules: [String: Any]) throws {
        _ = try send("POST", "/__control", base: proxy, token: nil, body: JSONSerialization.data(withJSONObject: rules))
    }

    private func send(_ method: String, _ path: String, base: String? = nil, token: String?, body: Data? = nil) throws -> Data {
        var request = URLRequest(url: URL(string: (base ?? backend) + path)!)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = body; request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        final class Box: @unchecked Sendable { var data = Data(); var status = 0 }
        let box = Box()
        let done = expectation(description: path)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            box.data = data ?? Data(); box.status = (response as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertTrue((200..<300).contains(box.status), "\(method) \(path): \(box.status)")
        return box.data
    }
}
