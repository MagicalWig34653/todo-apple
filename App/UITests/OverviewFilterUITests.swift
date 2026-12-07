import XCTest

/// Filtering the project tab "Überblick" (docs/UEBERBLICK-FILTER.md) against a real local backend. The test builds its own large
/// project over REST, goes through the loopback proxy of `scripts/ui-tests.sh` and checks there that changing filters loads nothing.
/// With `TODO_TOUR_OUT=<dir>` it writes PNGs; `TODO_TOUR_LOOK=light|dark` chooses the appearance.
@MainActor
final class OverviewFilterUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var proxy = ""
    private var token = ""
    private let stamp = Int(Date().timeIntervalSince1970) % 100000

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN / TODO_UITEST_DELAY_PROXY not set")
        }
        self.server = server; self.token = token; self.proxy = proxy
    }

    private var look: String { ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] ?? "light" }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    // MARK: Server

    @discardableResult
    private func call(_ method: String, _ url: String, body: [String: Any]? = nil) async throws -> Any? {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body { r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(method) \(url) -> \(code): \(String(data: data, encoding: .utf8) ?? "")")
        return try? JSONSerialization.jsonObject(with: data)
    }

    private func id(_ method: String, _ path: String, _ body: [String: Any]) async throws -> String {
        let answer = try await call(method, server + path, body: body) as? [String: Any]
        return try XCTUnwrap(answer?["id"] as? String, "id of \(path)")
    }

    private struct Seeded { let project: String, label: String, milestone: String, login: String, export: String }

    /// A project with 160 cards: one that every filter dimension finds, one that none of them finds, and 158 others.
    private func seed() async throws -> Seeded {
        let s = Seeded(project: "Filterprojekt \(stamp)", label: "dringend-\(stamp)", milestone: "Beta \(stamp)",
                       login: "Login-Formular bauen", export: "Export prüfen")
        let me = try await call("GET", server + "/v1/me") as? [String: Any]
        let userID = try XCTUnwrap(me?["id"] as? String)
        let project = try await id("POST", "/v1/projects", ["name": s.project])
        try await call("PATCH", server + "/v1/me/project-prefs/\(project)", body: ["revision": 0, "mode": "management"])
        let login = try await id("POST", "/v1/tasks", ["projectID": project, "title": s.login])
        _ = try await id("POST", "/v1/tasks", ["projectID": project, "title": s.export])
        for i in 1...158 { _ = try await id("POST", "/v1/tasks", ["projectID": project, "title": "Füllkarte \(i)"]) }
        try await call("PUT", server + "/v1/tasks/\(login)/assignee", body: ["assigneeID": userID])
        let label = try await id("POST", "/v1/labels", ["name": s.label])
        try await call("PUT", server + "/v1/tasks/\(login)/labels/\(label)")
        let yesterday = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-86_400))
        try await call("PUT", server + "/v1/planning/tasks/\(login)", body: ["priority": 1, "dueAt": yesterday, "reminders": [String]()])
        let milestone = try await id("POST", "/v1/planning/milestones", ["projectID": project, "title": s.milestone])
        try await call("PUT", server + "/v1/planning/milestones/\(milestone)/tasks/\(login)")
        return s
    }

    // MARK: App

    private func element(_ identifier: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: identifier).firstMatch }
    private func card(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    private func openOverview(_ project: String) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects"
        app.launchEnvironment["TODO_DEBUG_CC_MODE"] = "list"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dark" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let named = NSPredicate(format: "label == %@", project)
        let row = isPad ? app.staticTexts.matching(named).firstMatch : app.buttons.matching(named).firstMatch
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        if !row.waitForExistence(timeout: 30) { app.terminate(); app.launch() }
        XCTAssertTrue(row.waitForExistence(timeout: 30), "the new project is listed")
        for _ in 0..<5 where !(row.exists && row.frame.maxY < app.frame.height - 100) { app.swipeUp() }
        row.tap()
        let tab = app.buttons["project.agents"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 20), "project page with the tab Überblick")
        tab.tap()
        XCTAssertTrue(element("ofilter.search").waitForExistence(timeout: 30), "filter bar in the overview")
    }

    private func choose(_ chip: String, _ option: String) {
        let button = element("ofilter.\(chip)")
        XCTAssertTrue(button.waitForExistence(timeout: 5), "chip \(chip)")
        if !button.isHittable { element("ofilter.chips").swipeLeft() }
        if !button.isHittable { element("ofilter.chips").swipeRight() }
        button.tap()
        let item = app.buttons[option].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "option \(option) of \(chip)")
        item.tap()
    }

    private func count(_ expected: String, _ message: String) {
        let value = element("ofilter.count")
        let ok = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expected), object: value)
        XCTAssertEqual(XCTWaiter().wait(for: [ok], timeout: 10), .completed, "\(message): \(value.exists ? value.label : "no count")")
    }

    private func shot(_ name: String) {
        let picture = XCUIScreen.main.screenshot()
        let full = "ueberblick-\(isPad ? "ipad" : "iphone")-\(look == "dark" ? "dunkel" : "hell")-\(name)"
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = full; attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? picture.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent(full + ".png"))
    }

    // MARK: Tests

    func testFilterCombineResetAndSaveOnALargeProject() async throws {
        let s = try await seed()
        openOverview(s.project)
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 20), "cards of the project")
        shot("1-ohne-filter")
        try await call("POST", proxy + "/__control", body: [:])   // from here on every overview load is logged

        let search = element("ofilter.search")
        search.tap()
        search.typeText("login\n")
        count("1 Treffer", "text")
        XCTAssertTrue(card(s.login).exists)
        XCTAssertFalse(card(s.export).exists)
        element("ofilter.reset").tap()
        XCTAssertTrue(element("ofilter.count").waitForNonExistence(timeout: 5), "no count without a filter")

        choose("who", "Mir"); count("1 Treffer", "mine")
        choose("status", "Offen"); count("1 Treffer", "mine and open")
        choose("label", s.label); count("1 Treffer", "with label")
        choose("milestone", s.milestone); count("1 Treffer", "with milestone")
        choose("due", "Überfällig"); count("1 Treffer", "all dimensions")
        XCTAssertTrue(card(s.login).exists)
        shot("2-kombiniert")
        choose("due", "Ohne Frist")
        XCTAssertTrue(element("ofilter.empty").waitForExistence(timeout: 5), "understandable empty state")
        shot("3-leer")
        app.buttons["Alle zurücksetzen"].firstMatch.tap()
        choose("who", "Niemandem"); count("159 Treffer", "nobody")

        let log = try await call("GET", proxy + "/__log") as? [[String: Any]] ?? []
        XCTAssertEqual(log.filter { $0["rule"] as? String == "command-center" }.count, 0, "changing filters loads nothing")

        // Saved filters live on the server (shared with the PWA).
        element("ofilter.reset").tap()
        search.tap()
        search.typeText("Export\n")
        count("1 Treffer", "text again")
        let name = "Nur Export \(stamp)"
        choose("saved", "Aktuellen Filter speichern …")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "name prompt")
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText(name)
        alert.buttons["Sichern"].tap()
        element("ofilter.reset").tap()
        choose("saved", name)
        count("1 Treffer", "saved filter applied")
        XCTAssertTrue(card(s.export).exists)
        shot("4-gespeichert")
        choose("saved", "Löschen")
        app.buttons["„\(name)“ löschen"].firstMatch.tap()
        var left = true
        for _ in 0..<20 where left {
            try await Task.sleep(for: .milliseconds(250))
            let items = (try await call("GET", server + "/v1/filters") as? [String: Any])?["items"] as? [[String: Any]] ?? []
            left = items.contains { $0["name"] as? String == name }
        }
        XCTAssertFalse(left, "deleted on the server")
    }
}
