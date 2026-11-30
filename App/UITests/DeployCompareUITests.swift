import XCTest

/// Deploy compare against GitHub (backend ADR 0041/0042 addendum, card A291CAB7): the real app compares a real SFTP target with
/// a repository the server reads itself, light and dark. No folder is chosen and nothing is uploaded. The test prepares its own
/// project, target and GitHub connection over HTTP. The app talks to the server through scripts/selection-proxy.py, which delays
/// the three deploy requests so that every loading indicator is seen before, while and after. Run it with
/// scripts/deploy-ui-e2e.sh (real server, SFTP container, GitHub stand-in); without those variables it is skipped.
final class DeployCompareUITests: XCTestCase {
    private var server = "", token = "", github = "", proxy = "", sftpPort = 0
    private var projectName = "", projectID = ""

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"],
              let github = env["TODO_UITEST_GITHUB_URL"], let port = env["TODO_UITEST_SFTP_PORT"].flatMap(Int.init),
              let proxy = env["TODO_UITEST_DELAY_PROXY"]
        else { throw XCTSkip("deploy servers not set (scripts/deploy-ui-e2e.sh)") }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        self.server = server; self.token = token; self.github = github; self.proxy = proxy; sftpPort = port
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        if !proxy.isEmpty { try delay([:]) }
    }

    func testCompareAgainstGitHubLight() throws { try check(scheme: "light") }
    func testCompareAgainstGitHubDark() throws { try check(scheme: "dark") }

    private func check(scheme: String) throws {
        try prepare(scheme)
        // The first launch after an install answers 401 to its first requests; absorb it.
        let warm = launch(scheme); Thread.sleep(forTimeInterval: 6); warm.terminate()
        let app = launch(scheme)
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", projectName)).firstMatch
        for _ in 0..<10 where !(row.waitForExistence(timeout: 3) && row.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists, "project \(projectName)")
        row.tap()
        let more = app.navigationBars.buttons["Mehr"]
        XCTAssertTrue(more.waitForExistence(timeout: 20), "project menu")
        more.tap()
        let entry = app.buttons["Deploy-Abgleich"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "menu entry")
        try shot(app, "deploy-ziele-vorher", scheme)
        try delay(["deploy-targets": 6])
        entry.tap()
        try shotWhileLoading(app, "deploy-ziele-waehrend", scheme)
        let target = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Webseite Test'")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 30), "target list")
        assertNothingLoads(app)
        try shot(app, "deploy-ziele", scheme)
        try delay(["deploy-github": 6])
        target.tap()
        try shotWhileLoading(app, "deploy-laden-waehrend", scheme)

        // Nothing mapped yet: the reason is said in words, with a way to try again.
        let error = app.descendants(matching: .any).matching(identifier: "deploy.error").firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 60), "no repository mapped")
        assertNothingLoads(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'kein passendes Repository'")).firstMatch.exists)
        try shot(app, "deploy-nicht-zugeordnet", scheme)
        try mapRepository()
        try delay([:])
        app.buttons["deploy.retry"].tap()

        let start = app.buttons["deploy.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 60), "branches loaded")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'main (Standard)' OR value CONTAINS 'main (Standard)'")).firstMatch.exists)
        try shot(app, "deploy-auswahl", scheme)
        try delay(["deploy-compare": 6])
        start.tap()
        try shotWhileLoading(app, "deploy-vergleich-waehrend", scheme)
        let source = app.staticTexts["deploy.source"]
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare result")
        assertNothingLoads(app)
        XCTAssertTrue(source.label.hasPrefix("Verglichen mit alice/site, Branch main, Commit "), source.label)
        reveal(app, app.staticTexts["about.php"].firstMatch, path: "site/about.php")
        try shot(app, "deploy-ergebnis", scheme)

        // A branch that does not exist: the reason, no result.
        let field = app.textFields["deploy.ref"]
        scrollUp(app, to: field)
        field.tap()
        field.typeText("gibt/es-nicht")
        try shot(app, "deploy-fehler-vorher", scheme)
        try delay(["deploy-compare": 6])
        field.typeText("\n")
        try shotWhileLoading(app, "deploy-fehler-waehrend", scheme)
        let missing = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Diesen Branch gibt es im Repository nicht'")).firstMatch
        XCTAssertTrue(missing.waitForExistence(timeout: 60), "missing branch is named")
        XCTAssertFalse(source.exists, "no result for a missing branch")
        assertNothingLoads(app)
        try shot(app, "deploy-fehler-branch", scheme)
        try delay([:])

        // Another branch from the list.
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "gibt/es-nicht".count))
        field.typeText("\n")
        scrollUp(app, to: app.descendants(matching: .any)["deploy.branch"])
        app.descendants(matching: .any).matching(identifier: "deploy.branch").firstMatch.tap()
        app.buttons["feature/neu"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        for _ in 0..<6 where !start.isHittable { app.swipeUp(velocity: .slow) }
        start.tap()
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare of the branch")
        XCTAssertTrue(source.label.contains("Branch feature/neu"), source.label)
        reveal(app, app.staticTexts["aktion.php"].firstMatch, path: "site/aktion.php")
        try shot(app, "deploy-branch", scheme)
        app.terminate()
    }

    /// The spinner of a delayed request, photographed while it runs.
    private func shotWhileLoading(_ app: XCUIApplication, _ name: String, _ scheme: String) throws {
        XCTAssertTrue(app.activityIndicators.firstMatch.waitForExistence(timeout: 4), "loading indicator \(name)")
        try shot(app, name, scheme)
    }

    private func assertNothingLoads(_ app: XCUIApplication) {
        XCTAssertTrue(app.activityIndicators.firstMatch.waitForNonExistence(timeout: 15), "loading indicator ends")
    }

    /// Replaces the delays of the proxy (seconds per rule).
    private func delay(_ rules: [String: Int]) throws {
        var request = URLRequest(url: URL(string: "\(proxy)/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules.mapValues { ["delay": $0] })
        var status = 0
        let done = expectation(description: "proxy")
        URLSession.shared.dataTask(with: request) { _, r, _ in status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertEqual(status, 200, "proxy rules")
    }

    /// Scrolls the lazy list until the row of one server path exists.
    private func reveal(_ app: XCUIApplication, _ fallback: XCUIElement, path: String) {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", path)).firstMatch
        for _ in 0..<10 where !(row.exists || fallback.exists) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists || fallback.exists, "file \(path) is listed")
    }

    private func scrollUp(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(element)")
    }

    private func shot(_ app: XCUIApplication, _ name: String, _ scheme: String) throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name)-\(scheme)"; attachment.lifetime = .keepAlways; add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(scheme).png"))
        }
    }

    private func launch(_ scheme: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", scheme, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    // MARK: Server setup

    /// A project of its own with one SFTP target and a confirmed host key.
    private func prepare(_ scheme: String) throws {
        projectName = "Abgleich \(scheme) \(Int(Date().timeIntervalSince1970) % 100_000)"
        projectID = try string(try call("POST", "/v1/projects", body: ["name": projectName]), "id")
        // The password of the throw-away SFTP container (main repository, scripts/test-deploy-servers.sh).
        let target = try string(try call("POST", "/v1/projects/\(projectID)/deploy-targets", body: [
            "name": "Webseite Test", "stage": "test", "protocol": "sftp", "host": "127.0.0.1", "port": sftpPort, "basePath": "site",
            "username": "deploy", "password": "sftp-Geheim-41d9"], expect: 201), "id")
        let tested = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(target)/test") as? [String: Any])
        let offered = try XCTUnwrap(tested["offeredHostKey"] as? [String: Any], "\(tested)")
        _ = try call("POST", "/v1/deploy-targets/\(target)/host-key", body: ["fingerprint": try string(offered, "fingerprint")])
    }

    /// Connects the GitHub account "alice" of the stand-in (once per server) and releases her repository for the project.
    private func mapRepository() throws {
        var connections = try XCTUnwrap((try call("GET", "/v1/github") as? [String: Any])?["connections"] as? [[String: Any]])
        if connections.isEmpty {
            let state = try XCTUnwrap(URLComponents(string: try string(try call("POST", "/v1/github/connect", body: ["mode": "install"]), "url"))?
                .queryItems?.first { $0.name == "state" }?.value)
            var install = try XCTUnwrap(URLComponents(string: "\(github)/fake/install"))
            install.queryItems = [URLQueryItem(name: "user", value: "alice"), URLQueryItem(name: "state", value: state)]
            let back = try XCTUnwrap(try redirect(try XCTUnwrap(install.url)).queryItems)
            func value(_ name: String) throws -> String { try XCTUnwrap(back.first { $0.name == name }?.value, name) }
            let done = try XCTUnwrap(try call("POST", "/v1/github/setup", body: [
                "state": try value("state"), "installationID": try value("installation_id"), "code": try value("code")]) as? [String: Any])
            connections = try XCTUnwrap(done["connections"] as? [[String: Any]])
        }
        let connection = try string(try XCTUnwrap(connections.first), "id")
        _ = try call("POST", "/v1/projects/\(projectID)/github-repositories", body: ["connectionID": connection, "repository": "alice/site"], expect: nil)
    }

    private func string(_ object: Any, _ key: String) throws -> String {
        try XCTUnwrap((object as? [String: Any])?[key] as? String, "\(key) in \(object)")
    }

    /// `expect: nil` accepts any success status.
    @discardableResult
    private func call(_ method: String, _ path: String, body: [String: Any]? = nil, expect: Int? = nil) throws -> Any {
        var request = URLRequest(url: URL(string: "\(server)\(path)")!)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        var data: Data?; var status = 0
        let done = expectation(description: path)
        URLSession.shared.dataTask(with: request) { d, r, _ in data = d; status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 70)
        let text = String(decoding: data ?? Data(), as: UTF8.self)
        if let expect { XCTAssertEqual(status, expect, "\(method) \(path): \(text)") }
        else { XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(text)") }
        return (data?.isEmpty ?? true) ? [String: Any]() : try JSONSerialization.jsonObject(with: data ?? Data())
    }

    /// The target of one redirect of the stand-in, without following it.
    private func redirect(_ url: URL) throws -> URLComponents {
        final class Stay: NSObject, URLSessionTaskDelegate {
            func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
        }
        let session = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var location: String?
        let done = expectation(description: "redirect")
        session.dataTask(with: url) { _, r, _ in location = (r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"); done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        return try XCTUnwrap(URLComponents(string: try XCTUnwrap(location, "redirect of \(url.path)")))
    }
}
