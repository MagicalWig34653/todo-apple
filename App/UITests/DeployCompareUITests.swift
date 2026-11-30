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
    func testTargetListErrorEmptyAndBackLight() throws { try checkTargetList(scheme: "light") }
    func testTargetListErrorEmptyAndBackDark() throws { try checkTargetList(scheme: "dark") }
    func testLeavingWhileLoadingLight() throws { try checkLeaving(scheme: "light") }
    func testLeavingWhileLoadingDark() throws { try checkLeaving(scheme: "dark") }
    func testExcludesShowAndSaveLight() throws { try checkExcludes(scheme: "light") }
    func testExcludesShowAndSaveDark() throws { try checkExcludes(scheme: "dark") }

    /// Card 2A06456E: the target's own excludes, the defaults on top, and a saved change that the server keeps.
    private func checkExcludes(scheme: String) throws {
        try prepare("Ausschluesse", scheme)
        let id = try addTarget("Beispiel Test", excludes: ["*.log", "/public/_archiv"])
        let app = openProject(scheme)
        openMenu(app).tap()
        let target = targetRow(app, "Beispiel Test")
        XCTAssertTrue(target.waitForExistence(timeout: 30), "target list")
        target.tap()
        let row = app.buttons["deploy.excludes"]
        XCTAssertTrue(row.waitForExistence(timeout: 30), "excludes row")
        XCTAssertTrue(row.label.contains("2"), row.label)
        row.tap()
        let editor = app.textViews["deploy.excludes.editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "editor")
        XCTAssertEqual(editor.value as? String, "*.log\n/public/_archiv")
        XCTAssertTrue(app.descendants(matching: .any)["deploy.excludes.defaults"].exists, "defaults shown")
        let save = app.buttons["deploy.excludes.save"]
        XCTAssertFalse(save.isEnabled, "nothing changed yet")
        try shot(app, "deploy-ausschluesse", scheme)
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95)).tap()
        editor.typeText("\n/server")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.descendants(matching: .any)["deploy.excludes.saved"].waitForExistence(timeout: 30), "saved")
        try shot(app, "deploy-ausschluesse-gesichert", scheme)
        let stored = try XCTUnwrap(try call("GET", "/v1/deploy-targets/\(id)") as? [String: Any])
        XCTAssertEqual((stored["rules"] as? [String: Any])?["excludes"] as? [String], ["*.log", "/public/_archiv", "/server"])
        // Back on the target the count follows.
        back(app, from: "Ausschlüsse")
        XCTAssertTrue(app.buttons["deploy.excludes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["deploy.excludes"].label.contains("3"), app.buttons["deploy.excludes"].label)
    }

    private func check(scheme: String) throws {
        try prepare("Abgleich", scheme)
        try addTarget("Gleichstand", excludes: ["designer.html", "inc/**"])
        try addTarget("Webseite Test")
        let app = openProject(scheme)
        let entry = openMenu(app)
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

        // Nothing new: the same state again. The indicator comes and goes, the result stays what it was.
        let again = app.buttons["deploy.start"]
        scrollUp(app, to: again)
        let first = source.label
        try delay(["deploy-compare": 6])
        again.tap()
        try shotWhileLoading(app, "deploy-erneut-waehrend", scheme)
        XCTAssertTrue(source.waitForExistence(timeout: 90), "second compare")
        assertNothingLoads(app)
        XCTAssertEqual(source.label, first, "nothing new")
        reveal(app, app.staticTexts["about.php"].firstMatch, path: "site/about.php")
        XCTAssertFalse(error.exists, "no error for an unchanged state")
        try shot(app, "deploy-erneut-ergebnis", scheme)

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

        // No differences: a target without the server-only files against a branch with the server's content.
        back(app, from: "Webseite Test")
        targetRow(app, "Gleichstand").tap()
        XCTAssertTrue(app.buttons["deploy.start"].waitForExistence(timeout: 60), "choice of the second target")
        let ref = app.textFields["deploy.ref"]
        ref.tap()
        ref.typeText("wie-server\n")
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare without differences")
        assertNothingLoads(app)
        let none = app.staticTexts["Keine Unterschiede."]
        let toggle = app.switches["deploy.onlyDiff"]
        for _ in 0..<8 where !(toggle.exists && toggle.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertFalse(none.exists)
        try shot(app, "deploy-gleich-vorher", scheme)
        // The row is one element; its inner switch is what reacts to a tap.
        if toggle.switches.firstMatch.exists { toggle.switches.firstMatch.tap() } else { toggle.tap() }
        XCTAssertTrue(none.waitForExistence(timeout: 10), "no differences is said")
        try shot(app, "deploy-gleich-keine", scheme)
        // Another branch with differences: the sentence is gone, the files are listed.
        scrollUp(app, to: ref)
        ref.tap()
        ref.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "wie-server".count))
        ref.typeText("feature/neu\n")
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare with differences")
        assertNothingLoads(app)
        XCTAssertTrue(none.waitForNonExistence(timeout: 10), "the sentence is gone")
        reveal(app, app.staticTexts["aktion.php"].firstMatch, path: "site/aktion.php")
        try shot(app, "deploy-gleich-weg", scheme)
        app.terminate()
    }

    /// A project without targets: a failed load says so and can be retried, the empty list says so, and both disappear.
    private func checkTargetList(scheme: String) throws {
        try prepare("Leer", scheme)
        let app = openProject(scheme)
        let entry = openMenu(app)
        try shot(app, "deploy-liste-vorher", scheme)
        try delay(["deploy-targets": 6], status: 500)
        entry.tap()
        try shotWhileLoading(app, "deploy-liste-waehrend", scheme)
        let error = app.descendants(matching: .any).matching(identifier: "deploy.error").firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 30), "failed load is said")
        assertNothingLoads(app)
        try shot(app, "deploy-liste-fehler", scheme)

        try delay(["deploy-targets": 6])
        app.buttons["deploy.retry"].tap()
        try shotWhileLoading(app, "deploy-liste-erneut-waehrend", scheme)
        let empty = app.staticTexts["Noch keine Deploy-Ziele."]
        XCTAssertTrue(empty.waitForExistence(timeout: 30), "empty list is said")
        assertNothingLoads(app)
        XCTAssertFalse(error.exists, "the error is gone")
        try shot(app, "deploy-liste-leer", scheme)

        // A target is added in the web app: the next look shows it and the sentence is gone.
        app.buttons["Fertig"].tap()
        try addTarget("Webseite Test")
        let reopen = openMenu(app)
        try shot(app, "deploy-liste-neu-vorher", scheme)
        reopen.tap()
        try shotWhileLoading(app, "deploy-liste-neu-waehrend", scheme)
        XCTAssertTrue(targetRow(app, "Webseite Test").waitForExistence(timeout: 30), "target list")
        assertNothingLoads(app)
        XCTAssertFalse(empty.exists, "the empty sentence is gone")
        XCTAssertFalse(error.exists)
        try shot(app, "deploy-liste-neu", scheme)
        app.terminate()
    }

    /// Leaving while each of the three requests is on the way: no indicator stays, no error appears, also not when the late
    /// answer would arrive, and opening again works.
    private func checkLeaving(scheme: String) throws {
        try prepare("Abbruch", scheme)
        try addTarget("Webseite Test")
        try mapRepository()
        let app = openProject(scheme)
        let error = app.descendants(matching: .any).matching(identifier: "deploy.error").firstMatch
        let start = app.buttons["deploy.start"]
        let source = app.staticTexts["deploy.source"]

        // 1. The target list: close the sheet.
        let entry = openMenu(app)
        try shot(app, "abbruch-ziele-vorher", scheme)
        try delay(["deploy-targets": 8])
        entry.tap()
        try shotWhileLoading(app, "abbruch-ziele-waehrend", scheme)
        app.buttons["Fertig"].tap()
        assertNothingLoads(app)
        assertNoLateError(app, error)
        try shot(app, "abbruch-ziele-nachher", scheme)
        try delay([:])
        openMenu(app).tap()
        let target = targetRow(app, "Webseite Test")
        XCTAssertTrue(target.waitForExistence(timeout: 30), "the list loads again")
        assertNothingLoads(app)
        XCTAssertFalse(error.exists)
        try shot(app, "abbruch-ziele-neu", scheme)

        // 2. Repository and branches: go back.
        try delay(["deploy-github": 8])
        target.tap()
        try shotWhileLoading(app, "abbruch-laden-waehrend", scheme)
        back(app, from: "Webseite Test")
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        assertNothingLoads(app)
        assertNoLateError(app, error)
        try shot(app, "abbruch-laden-nachher", scheme)
        try delay([:])
        target.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 60), "branches load again")
        assertNothingLoads(app)
        XCTAssertFalse(error.exists)
        try shot(app, "abbruch-laden-neu", scheme)

        // 3. The compare: go back.
        try delay(["deploy-compare": 8])
        start.tap()
        try shotWhileLoading(app, "abbruch-vergleich-waehrend", scheme)
        back(app, from: "Webseite Test")
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        assertNothingLoads(app)
        assertNoLateError(app, error)
        try shot(app, "abbruch-vergleich-nachher", scheme)
        try delay([:])
        target.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 60))
        assertNothingLoads(app)
        XCTAssertFalse(source.exists, "no result of the abandoned compare")
        XCTAssertFalse(error.exists)
        XCTAssertTrue(start.isEnabled, "a new compare can start")
        try shot(app, "abbruch-vergleich-neu", scheme)
        app.terminate()
    }

    /// Waits until the delayed answer of 8 s has arrived and checks that nothing complains.
    private func assertNoLateError(_ app: XCUIApplication, _ error: XCUIElement) {
        Thread.sleep(forTimeInterval: 9)
        XCTAssertFalse(error.exists, "no error after leaving")
        XCTAssertEqual(app.alerts.count, 0, "no alert after leaving")
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "no indicator after leaving")
    }

    private func openProject(_ scheme: String) -> XCUIApplication {
        // The first launch after an install answers 401 to its first requests; absorb it.
        let warm = launch(scheme); Thread.sleep(forTimeInterval: 6); warm.terminate()
        let app = launch(scheme)
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", projectName)).firstMatch
        for _ in 0..<14 where !(row.waitForExistence(timeout: 3) && row.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists, "project \(projectName)")
        row.tap()
        return app
    }

    /// Opens the project menu and returns its entry for the compare.
    private func openMenu(_ app: XCUIApplication) -> XCUIElement {
        let more = app.navigationBars.buttons["Mehr"]
        XCTAssertTrue(more.waitForExistence(timeout: 20), "project menu")
        more.tap()
        let entry = app.buttons["Deploy-Abgleich"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "menu entry")
        return entry
    }

    private func targetRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    private func back(_ app: XCUIApplication, from title: String) {
        let button = app.navigationBars[title].buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "back from \(title)")
        button.tap()
    }

    /// The spinner of a delayed request, photographed while it runs.
    private func shotWhileLoading(_ app: XCUIApplication, _ name: String, _ scheme: String) throws {
        XCTAssertTrue(app.activityIndicators.firstMatch.waitForExistence(timeout: 4), "loading indicator \(name)")
        try shot(app, name, scheme)
    }

    private func assertNothingLoads(_ app: XCUIApplication) {
        XCTAssertTrue(app.activityIndicators.firstMatch.waitForNonExistence(timeout: 15), "loading indicator ends")
    }

    /// Replaces the rules of the proxy: seconds per rule, optionally answered with `status` instead of the server's answer.
    private func delay(_ rules: [String: Int], status forced: Int = 200) throws {
        var request = URLRequest(url: URL(string: "\(proxy)/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules.mapValues { ["delay": $0, "status": forced] })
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

    /// A project of its own.
    private func prepare(_ name: String, _ scheme: String) throws {
        projectName = "\(name) \(scheme) \(Int(Date().timeIntervalSince1970) % 100_000)"
        projectID = try string(try call("POST", "/v1/projects", body: ["name": projectName]), "id")
    }

    /// One SFTP target of the project with a confirmed host key.
    @discardableResult private func addTarget(_ name: String, excludes: [String] = []) throws -> String {
        // The password of the throw-away SFTP container (main repository, scripts/test-deploy-servers.sh).
        var body: [String: Any] = ["name": name, "stage": "test", "protocol": "sftp", "host": "127.0.0.1", "port": sftpPort,
                                   "basePath": "site", "username": "deploy", "password": "sftp-Geheim-41d9"]
        if !excludes.isEmpty { body["rules"] = ["excludes": excludes] }
        let target = try string(try call("POST", "/v1/projects/\(projectID)/deploy-targets", body: body, expect: 201), "id")
        let tested = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(target)/test") as? [String: Any])
        let offered = try XCTUnwrap(tested["offeredHostKey"] as? [String: Any], "\(tested)")
        _ = try call("POST", "/v1/deploy-targets/\(target)/host-key", body: ["fingerprint": try string(offered, "fingerprint")])
        return target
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
