import XCTest

/// Settings of an administrator (backend ADR 0039, card 209CC3F7): the real app shows the allow list of internal deploy
/// targets as the real server has it, light and dark. Read only. Needs `TODO_UITEST_SERVER` and `TODO_UITEST_TOKEN` of an
/// administrator (scripts/ui-tests.sh); the test sets the list over HTTP and resets it afterwards.
final class DeployAllowListUITests: XCTestCase {
    private let key = "security.deployPrivateTargets"
    private let entries = ["intern.example.org", "10.45.0.0/24"]
    private var server = "", token = ""

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else { throw XCTSkip("server variables not set") }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        self.server = server; self.token = token
        continueAfterFailure = false
        let version = try currentVersion()
        _ = try call("PUT", "/v1/admin/settings/\(key)", body: ["value": entries.joined(separator: ", "), "version": version])
    }

    override func tearDownWithError() throws {
        guard !server.isEmpty else { return }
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
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.segmentedControls["settings.scheme"].waitForExistence(timeout: 15), "settings hub")
        // The list is lazy: the section exists only once scrolled to. Scroll on until its footer is on screen.
        let footer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sicherheit & interne Ziele'")).firstMatch
        for _ in 0..<14 where !(footer.exists && footer.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(footer.exists, "footer says who may use them and where to change the list")
        XCTAssertTrue(footer.label.contains("Server-Administratoren"), footer.label)
        for entry in entries { XCTAssertTrue(app.staticTexts[entry].exists, "entry \(entry)") }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "deploy-allow-list-\(scheme)"; attachment.lifetime = .keepAlways; add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/deploy-allow-list-\(scheme).png"))
        }
        app.terminate()
    }

    private func launch(_ scheme: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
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
