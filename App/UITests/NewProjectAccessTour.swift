import XCTest

/// Card 752EA185: "Freigeben für" in the new-project dialog against a scratch backend (seed: TodoCore
/// `LiveNewProjectAccessTests.testSeedAccessTour`: connections Brain with mandate, Wächter, Codex, each with the project "Umzug").
/// Needs `TODO_UITEST_SERVER`, `TODO_UITEST_TOKEN`, `TODO_TOUR_OUT` (directory), skipped otherwise.
/// Light: the dialog with the defaults (only the brain checked), Wächter checked too, create. The server now lists the new project
/// at Brain (connection and mandate) and Wächter, not at Codex. Dark: the dialog starts with that last choice (Brain, Wächter),
/// Wächter unchecked, create; the server lists it at Brain only. File names: `projekt-freigeben-<erstes-mal-hell|gewaehlt-hell|vorbelegt-dunkel>.png`.
final class NewProjectAccessTour: XCTestCase {
    private var out = ""
    private var server = ""
    private var token = ""

    func testNewProjectSharedWithChosenConnections() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let dir = env["TODO_TOUR_OUT"] else {
            throw XCTSkip("tour variables not set")
        }
        (self.server, self.token, out) = (server, token, dir)
        continueAfterFailure = false

        // A throw-away launch absorbs the 401 the first request after an install may answer.
        launch(dark: false).terminate()
        let before = try grants()
        XCTAssertEqual(before["Brain"], 1); XCTAssertEqual(before["Wächter"], 1); XCTAssertEqual(before["Codex"], 1)

        // Light: defaults, then Wächter as well.
        var app = launch(dark: false)
        openDialog(app, name: "Neu Hell")
        XCTAssertEqual(app.switches["project.access.Brain"].value as? String, "1", "the brain is checked the first time")
        XCTAssertEqual(app.switches["project.access.Wächter"].value as? String, "0")
        XCTAssertEqual(app.switches["project.access.Codex"].value as? String, "0")
        XCTAssertTrue(app.staticTexts["mit Brain-Vollmacht"].exists, "the brain is named as such")
        shot("projekt-freigeben-erstes-mal-hell")  // starting point: only the brain is on
        flip(app.switches["project.access.Wächter"])
        XCTAssertEqual(app.switches["project.access.Wächter"].value as? String, "1")
        shot("projekt-freigeben-gewaehlt-hell")  // Wächter switched on by the person
        app.buttons["project.new.save"].tap()
        XCTAssertTrue(waitGone(app.textFields["project.new.name"]))
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 8), "no 'sharing failed' notice")
        let afterLight = try waitForGrants { $0["Wächter"] == 2 }
        XCTAssertEqual(afterLight["Brain"], 2, "brain connection (and its mandate) got the project")
        XCTAssertEqual(afterLight["Codex"], 1, "not checked")
        app.terminate()

        // Dark: the last choice is remembered; uncheck Wächter again.
        app = launch(dark: true)
        openDialog(app, name: "Neu Dunkel")
        XCTAssertEqual(app.switches["project.access.Brain"].value as? String, "1")
        XCTAssertEqual(app.switches["project.access.Wächter"].value as? String, "1", "last choice is the default")
        XCTAssertEqual(app.switches["project.access.Codex"].value as? String, "0")
        shot("projekt-freigeben-vorbelegt-dunkel")  // second time: the last choice is the default
        flip(app.switches["project.access.Wächter"])
        XCTAssertEqual(app.switches["project.access.Wächter"].value as? String, "0")
        app.buttons["project.new.save"].tap()
        XCTAssertTrue(waitGone(app.textFields["project.new.name"]))
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 8))
        let afterDark = try waitForGrants { $0["Brain"] == 3 }
        XCTAssertEqual(afterDark["Wächter"], 2, "unchecked: no new project")
        XCTAssertEqual(afterDark["Codex"], 1)
        app.terminate()
    }

    // MARK: Helpers

    private func launch(dark: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects"
        app.launchArguments += ["-appearance.colorScheme", dark ? "dark" : "light"]
        app.launch()
        return app
    }

    private func openDialog(_ app: XCUIApplication, name: String) {
        let add = app.buttons["Projekt hinzufügen"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30), "add project")
        add.tap()
        let field = app.textFields["project.new.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText(name)
        XCTAssertTrue(app.switches["project.access.Brain"].waitForExistence(timeout: 15), "the sheet offers the connections")
    }

    /// Project count per living connection, straight from the server (`GET /oauth/grants`).
    private func grants() throws -> [String: Int] {
        var request = URLRequest(url: URL(string: "\(server)/oauth/grants")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        var result: [String: Int] = [:]
        var failure: Error?
        let done = expectation(description: "grants")
        URLSession.shared.dataTask(with: request) { data, _, error in
            defer { done.fulfill() }
            guard let data, let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { failure = error; return }
            for g in list where (g["revoked"] as? Bool) != true {
                let name = (g["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (g["client_name"] as? String) ?? ""
                result[name] = (g["project_ids"] as? [Any])?.count ?? 0
            }
        }.resume()
        wait(for: [done], timeout: 15)
        if let failure { throw failure }
        return result
    }

    private func waitForGrants(until condition: ([String: Int]) -> Bool) throws -> [String: Int] {
        var last: [String: Int] = [:]
        for _ in 0..<20 {
            last = try grants()
            if condition(last) { return last }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("server state never reached: \(last)")
        return last
    }

    private func waitGone(_ element: XCUIElement) -> Bool {
        let gone = NSPredicate(format: "exists == false")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: element)], timeout: 10) == .completed
    }

    /// The element's center is the label; the real switch sits at the trailing edge of the row.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }
}
