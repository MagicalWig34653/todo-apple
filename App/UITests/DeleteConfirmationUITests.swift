import XCTest

/// Card 0149A439 on the iPhone: every way of deleting a project or a task asks first. "Abbrechen" keeps everything,
/// "Löschen" deletes. Real app against the real local backend; each path gets its own project and task and is checked
/// on the server. Needs `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` / `TODO_UITEST_HELPER` (`scripts/ui-tests.sh`).
/// Light and dark: the helper's `/appearance/…`; pictures are attached to the result bundle.
@MainActor
final class DeleteConfirmationUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private var projectName = ""
    private var title = ""
    private var projectID = ""
    private var taskID = ""

    override func setUp() async throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone navigation")
        let stamp = Int(Date().timeIntervalSince1970) % 1000000
        projectName = "Gartenhaus \(stamp)"; title = "Farbe kaufen \(stamp)"
        let project = try await request("POST", "/v1/projects", body: ["name": projectName])
        projectID = try XCTUnwrap(project["id"] as? String, "created project")
        let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": title])
        taskID = try XCTUnwrap(task["id"] as? String, "created task")
    }

    func testProjectInSidebarAsksFirst() async throws {
        try launch()
        let row = projectRow()
        try await check(question: projectQuestion, picture: "sidebar", path: "/v1/projects/\(projectID)") {
            row.press(forDuration: 1.2)
            tap(app.buttons["Projekt löschen"])
        }
    }

    func testProjectPageMenuAsksFirst() async throws {
        try launch()
        projectRow().tap()
        try await check(question: projectQuestion, picture: "projectpage", path: "/v1/projects/\(projectID)") {
            tap(app.buttons["Mehr"])
            tap(app.buttons["Projekt löschen"])
        }
    }

    func testTaskSwipeAsksFirst() async throws {
        try launch()
        projectRow().tap()
        let row = taskElement()
        try await check(question: taskQuestion, picture: "swipe", path: "/v1/tasks/\(taskID)") {
            row.swipeLeft()
            tap(app.buttons["Löschen"])
        }
    }

    func testTaskListContextMenuAsksFirst() async throws {
        try launch()
        projectRow().tap()
        let row = taskElement()
        try await check(question: taskQuestion, picture: "listmenu", path: "/v1/tasks/\(taskID)") {
            row.press(forDuration: 1.2)
            tap(app.buttons["Löschen"])
        }
    }

    func testTaskOnBoardAsksFirst() async throws {
        let prefs = try await request("GET", "/v1/me/project-prefs/\(projectID)")
        try await request("PATCH", "/v1/me/project-prefs/\(projectID)", body: ["revision": prefs["revision"] ?? 0, "view": "board"])
        try launch()
        projectRow().tap()
        let card = taskElement()
        try await check(question: taskQuestion, picture: "board", path: "/v1/tasks/\(taskID)") {
            card.press(forDuration: 1.2)
            tap(app.buttons["Löschen"])
        }
    }

    func testTaskWindowAsksFirst() async throws {
        try launch()
        projectRow().tap()
        taskElement().tap()
        try await check(question: taskQuestion, picture: "window", path: "/v1/tasks/\(taskID)") {
            tap(app.navigationBars.buttons["Mehr"].firstMatch)
            tap(app.buttons["Löschen"])
        }
    }

    // MARK: Helpers

    private var projectQuestion: String { "Projekt „\(projectName)“ mit allen Unterprojekten und Aufgaben löschen?" }
    private var taskQuestion: String { "Aufgabe „\(title)“ samt Unteraufgaben endgültig löschen?" }

    /// Asks, cancels and finds everything still there (light and dark), then asks again and deletes.
    private func check(question: String, picture: String, path: String, delete: () -> Void) async throws {
        let alert = app.alerts.firstMatch
        for look in ["light", "dark"] {
            try await helper("/appearance/\(look)")
            delete()
            let asked = alert.waitForExistence(timeout: 10)
            if !asked {
                try await Task.sleep(for: .seconds(3))
                let gone = try await status(path) == 404
                XCTFail(gone ? "deleted without asking" : "no question")
                return
            }
            XCTAssertTrue(alert.staticTexts[question].exists || alert.label == question, "question: \(alert.debugDescription)")
            try await Task.sleep(for: .seconds(1))
            attach("\(picture)-\(look)-1-question")
            tap(alert.buttons["Abbrechen"])
            XCTAssertTrue(alert.waitForNonExistence(timeout: 10), "question closed")
            try await Task.sleep(for: .seconds(2))
            let kept = try await status(path)
            XCTAssertEqual(kept, 200, "Abbrechen keeps it")
            attach("\(picture)-\(look)-2-cancelled")
        }
        try await helper("/appearance/light")
        delete()
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "question")
        tap(alert.buttons["Löschen"])
        var code = 200
        for _ in 0..<40 where code != 404 {
            try await Task.sleep(for: .milliseconds(500))
            code = try await status(path)
        }
        XCTAssertEqual(code, 404, "Löschen deletes")
        attach("\(picture)-light-3-deleted")
    }

    private func launch() throws {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        app.tabBars.buttons["Projekte"].tap()
    }

    private func projectRow() -> XCUIElement {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", projectName)).firstMatch
        // The list is lazy: a row below the fold does not exist yet.
        if !row.waitForExistence(timeout: 10) { for _ in 0..<12 where !row.exists { app.swipeUp(velocity: .slow) } }
        XCTAssertTrue(row.exists, "project row")
        // "Hittable" is not enough: the call bar floats over the lower rows and would take the tap.
        for _ in 0..<12 where !row.isHittable || row.frame.maxY > app.frame.height * 0.7 { app.swipeUp(velocity: .slow) }
        return row
    }

    private func taskElement() -> XCUIElement {
        let row = app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "task")
        return row
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element)")
        element.tap()
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func helper(_ path: String) async throws {
        guard let base = ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], let url = URL(string: base + path) else {
            throw XCTSkip("TODO_UITEST_HELPER not set (run through scripts/ui-tests.sh)")
        }
        let (_, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "helper call \(path)")
        try await Task.sleep(for: .seconds(1))
    }

    private func status(_ path: String) async throws -> Int {
        var r = URLRequest(url: URL(string: server + path)!)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await URLSession.shared.data(for: r)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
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
