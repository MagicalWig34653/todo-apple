import XCTest

/// Settings of an administrator (backend ADR 0039, card 209CC3F7): the real app shows the allow list of internal deploy
/// targets as the real server has it, light and dark: filled, changed to empty, and gone when the settings cannot be read.
/// Read only. Needs `TODO_UITEST_SERVER` and `TODO_UITEST_TOKEN` of an administrator and `TODO_UITEST_DELAY_PROXY`
/// (scripts/ui-tests.sh); the test sets the list over HTTP and resets it afterwards.
final class DeployAllowListUITests: XCTestCase {
    private let key = "security.deployPrivateTargets"
    private let entries = ["intern.example.org", "10.45.0.0/24"]
    private var server = "", token = "", proxy = ""

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"],
              let proxy = env["TODO_UITEST_DELAY_PROXY"] else { throw XCTSkip("server variables not set") }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        self.server = server; self.token = token; self.proxy = proxy
        continueAfterFailure = false
        let version = try currentVersion()
        _ = try call("PUT", "/v1/admin/settings/\(key)", body: ["value": entries.joined(separator: ", "), "version": version])
    }

    override func tearDownWithError() throws {
        guard !server.isEmpty else { return }
        try rules([:])
        _ = try call("DELETE", "/v1/admin/settings/\(key)?version=\(try currentVersion())")
    }

    func testAdministratorSeesTheAllowListLight() throws { try check(scheme: "light") }
    func testAdministratorSeesTheAllowListDark() throws { try check(scheme: "dark") }

    private func check(scheme: String) throws {
        // The first launch after an install answers 401 to its first requests; absorb it.
        let warm = launch(scheme); Thread.sleep(forTimeInterval: 6); warm.terminate()
        let app = launch(scheme)
        app.tabBars.buttons["Projekte"].tap()
        let menu = app.buttons["accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        menu.tap()
        // Before: the answer with the list is held back, the section is not there yet.
        try rules(["admin-settings": ["delay": 45]])
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.segmentedControls["settings.scheme"].waitForExistence(timeout: 15), "settings hub")
        // The list is lazy: the section exists only once scrolled to.
        let footer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sicherheit & interne Ziele'")).firstMatch
        toEnd(app)
        XCTAssertFalse(footer.exists, "no section before the answer")
        try shot(app, "deploy-allow-list-vorher", scheme)
        // The answer arrives; the section grows above "Abmelden", its footer may be below the screen.
        let deadline = Date().addingTimeInterval(70)
        while !(footer.exists && footer.isHittable) && Date() < deadline { app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 1) }
        XCTAssertTrue(footer.exists, "the section appears with the answer")
        XCTAssertTrue(footer.label.contains("Server-Administratoren"), footer.label)
        for entry in entries { XCTAssertTrue(app.staticTexts[entry].exists, "entry \(entry)") }
        try shot(app, "deploy-allow-list", scheme)

        // The list is emptied in the web app: reloading shows the empty sentence, the entries are gone.
        _ = try call("DELETE", "/v1/admin/settings/\(key)?version=\(try currentVersion())")
        try rules([:])
        pullToRefresh(app)
        let empty = app.staticTexts["Keine internen Ziele freigegeben."]
        toBottom(app, until: empty)
        XCTAssertTrue(empty.waitForExistence(timeout: 20), "empty list is said")
        for entry in entries { XCTAssertFalse(app.staticTexts[entry].exists, "entry \(entry) is gone") }
        try shot(app, "deploy-allow-list-leer", scheme)

        // The settings cannot be read (no administrator answer): the whole section disappears.
        try rules(["admin-settings": ["status": 403]])
        pullToRefresh(app)
        toEnd(app)
        XCTAssertTrue(footer.waitForNonExistence(timeout: 20), "the section is gone")
        XCTAssertFalse(empty.exists, "the empty sentence is gone")
        XCTAssertFalse(app.staticTexts["Interne Deploy-Ziele"].exists, "the heading is gone")
        try shot(app, "deploy-allow-list-weg", scheme)
        app.terminate()
    }

    private func toBottom(_ app: XCUIApplication, until element: XCUIElement) {
        for _ in 0..<16 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    /// The very end of the settings: past the runner section, down to "Abmelden".
    private func toEnd(_ app: XCUIApplication) {
        toBottom(app, until: app.buttons["settings.runner.pair"])
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(app.buttons["Abmelden"].waitForExistence(timeout: 5), "end of the settings")
    }

    private func pullToRefresh(_ app: XCUIApplication) {
        let account = app.staticTexts["Name"]
        for _ in 0..<12 where !(account.exists && account.isHittable) { app.swipeDown(velocity: .fast) }
        Thread.sleep(forTimeInterval: 1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)))
        Thread.sleep(forTimeInterval: 4)
    }

    private func shot(_ app: XCUIApplication, _ name: String, _ scheme: String) throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name)-\(scheme)"; attachment.lifetime = .keepAlways; add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(scheme).png"))
        }
    }

    private func rules(_ rules: [String: Any]) throws {
        var request = URLRequest(url: URL(string: "\(proxy)/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        var status = 0
        let done = expectation(description: "proxy")
        URLSession.shared.dataTask(with: request) { _, r, _ in status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertEqual(status, 200, "proxy rules")
    }

    private func launch(_ scheme: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", scheme, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    private func currentVersion() throws -> Int {
        let overview = try XCTUnwrap(try call("GET", "/v1/admin/settings") as? [String: Any])
        let settings = try XCTUnwrap(overview["settings"] as? [[String: Any]])
        return try XCTUnwrap(settings.first { $0["key"] as? String == key }?["version"] as? Int, "server knows the setting")
    }

    private func call(_ method: String, _ path: String, body: [String: Any]? = nil) throws -> Any {
        var request = URLRequest(url: URL(string: "\(server)\(path)")!)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        var data: Data?; var status = 0
        let done = expectation(description: path)
        URLSession.shared.dataTask(with: request) { d, r, _ in data = d; status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertEqual(status, 200, "\(method) \(path)")
        return try JSONSerialization.jsonObject(with: data ?? Data())
    }
}
