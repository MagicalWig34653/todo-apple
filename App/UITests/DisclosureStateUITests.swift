import XCTest

/// Card C98E4DD3 on the iPhone: "Erledigt" (project page) and "Aktivität" (card window) say for VoiceOver whether they are open.
/// Real app against the real local backend, with its own project and finished task. Needs `TODO_UITEST_SERVER` /
/// `TODO_UITEST_TOKEN` (`scripts/ui-tests.sh`); skipped on iPad.
@MainActor
final class DisclosureStateUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone navigation")
    }

    func testCompletedAndActivitySayWhetherTheyAreOpen() async throws {
        let stamp = Int(Date().timeIntervalSince1970) % 1000000
        let name = "Aufklappen \(stamp)", title = "Fertige Karte \(stamp)"
        let project = try await request("POST", "/v1/projects", body: ["name": name])
        let projectID = try XCTUnwrap(project["id"] as? String, "created project")
        let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": title])
        let taskID = try XCTUnwrap(task["id"] as? String, "created task")
        try await request("PATCH", "/v1/tasks/\(taskID)", body: ["status": "done", "version": task["version"] ?? 1])
        // "Erledigte anzeigen" off, so the section starts closed and the button opens it.
        let prefs = try await request("GET", "/v1/me/project-prefs/\(projectID)")
        try await request("PATCH", "/v1/me/project-prefs/\(projectID)", body: ["revision": prefs["revision"] ?? 0, "showCompleted": false])

        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        // The list is lazy: a row below the fold does not exist until it is scrolled to.
        for _ in 0..<12 where !row.waitForExistence(timeout: 2) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists, "project row")
        // "Hittable" is not enough: the call bar floats over the lower rows and would take the tap.
        for _ in 0..<12 where !row.isHittable || row.frame.maxY > app.frame.height * 0.7 { app.swipeUp(velocity: .slow) }
        row.tap()

        let completed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Erledigt'")).firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 20), "Erledigt")
        expect(completed, "eingeklappt")
        completed.tap()
        expect(completed, "ausgeklappt")

        let finished = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(finished.waitForExistence(timeout: 10), "finished task listed")
        finished.tap()
        // iPhone like the web app: the activity is the tab "Verlauf" of the card (card 5A6D2F68), the tab says whether it is chosen.
        if UIDevice.current.userInterfaceIdiom == .phone {
            let history = app.buttons["Verlauf"]
            for _ in 0..<12 where !(history.exists && history.isHittable) { app.swipeUp(velocity: .slow) }
            XCTAssertFalse(history.isSelected)
            history.tap()
            XCTAssertTrue(history.isSelected, "Verlauf")
            return
        }
        let activity = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aktivität'")).firstMatch
        for _ in 0..<12 where !(activity.exists && activity.isHittable && activity.frame.maxY < app.frame.height * 0.7) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(activity.exists, "Aktivität")
        expect(activity, "eingeklappt")
        activity.tap()
        expect(activity, "ausgeklappt")
    }

    /// "Erledigte anzeigen" on (the default): the section starts open, a tap folds it and a second one unfolds it.
    func testCompletedFoldsWithShowCompletedOn() async throws {
        let stamp = Int(Date().timeIntervalSince1970) % 1000000
        let name = "Umzug \(stamp)", title = "Kartons besorgen"
        let project = try await request("POST", "/v1/projects", body: ["name": name])
        let projectID = try XCTUnwrap(project["id"] as? String, "created project")
        _ = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": "Nachsendeauftrag einrichten"])
        for done in [title, "Strom ummelden"] {
            let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": done])
            let taskID = try XCTUnwrap(task["id"] as? String, "created task")
            try await request("PATCH", "/v1/tasks/\(taskID)", body: ["status": "done", "version": task["version"] ?? 1])
        }

        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        // The list is lazy: a row below the fold does not exist until it is scrolled to.
        for _ in 0..<12 where !row.waitForExistence(timeout: 2) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists, "project row")
        for _ in 0..<12 where !row.isHittable || row.frame.maxY > app.frame.height * 0.7 { app.swipeUp(velocity: .slow) }
        row.tap()

        let completed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Erledigt'")).firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 20), "Erledigt")
        let finished = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        for look in ["light", "dark"] {
            try await appearance(look)
            expect(completed, "ausgeklappt")
            XCTAssertTrue(finished.waitForExistence(timeout: 10), "finished task listed")
            shot("\(look)-1-open")
            completed.tap()
            expect(completed, "eingeklappt")
            XCTAssertTrue(finished.waitForNonExistence(timeout: 10), "finished task folded away")
            shot("\(look)-2-folded")
            completed.tap()
            expect(completed, "ausgeklappt")
            XCTAssertTrue(finished.waitForExistence(timeout: 10), "finished task back")
            shot("\(look)-3-reopened")
        }
        try await appearance("light")
    }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "TODO_UITEST_HELPER")
        _ = try await URLSession.shared.data(from: URL(string: "\(helper)/appearance/\(look)")!)
        try await Task.sleep(for: .seconds(1))
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func expect(_ element: XCUIElement, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        let shows = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [shows], timeout: 10), .completed,
                       "value \(value), is \"\(element.exists ? "\(element.value ?? "")" : "missing")\"", file: file, line: line)
    }

    @discardableResult
    private func request(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: server + path)!)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body { r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(method) \(path) -> \(code): \(String(data: data, encoding: .utf8) ?? "")")
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
}
