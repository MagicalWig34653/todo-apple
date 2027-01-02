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
        try await check(question: projectQuestion, picture: "sidebar", kind: .project) {
            row.press(forDuration: 1.2)
            tap(app.buttons["Projekt löschen"])
        }
    }

    func testProjectPageMenuAsksFirst() async throws {
        try launch()
        projectRow().tap()
        try await check(question: projectQuestion, picture: "projectpage", kind: .project) {
            // iPhone: the menu sits beside the project's name; iPad: in the toolbar.
            let menu = app.buttons["project.menu"]
            tap(menu.waitForExistence(timeout: 5) ? menu : app.buttons["Mehr"])
            tap(app.buttons["Projekt löschen"])
        }
    }

    func testTaskSwipeAsksFirst() async throws {
        try launch()
        projectRow().tap()
        let row = taskElement()
        try await check(question: taskQuestion, picture: "swipe", kind: .task) {
            row.swipeLeft()
            tap(app.buttons["Löschen"])
        }
    }

    func testTaskListContextMenuAsksFirst() async throws {
        try launch()
        projectRow().tap()
        let row = taskElement()
        try await check(question: taskQuestion, picture: "listmenu", kind: .task) {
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
        try await check(question: taskQuestion, picture: "board", kind: .task) {
            card.press(forDuration: 1.2)
            tap(app.buttons["Löschen"])
        }
    }

    func testTaskWindowAsksFirst() async throws {
        try launch()
        projectRow().tap()
        taskElement().tap()
        try await check(question: taskQuestion, picture: "window", kind: .task) {
            tap(app.navigationBars.buttons["Mehr"].firstMatch)
            tap(app.buttons["Löschen"])
        }
    }

    // MARK: Helpers

    private enum Kind { case project, task }

    private var projectQuestion: String { "Projekt „\(projectName)“ mit allen Unterprojekten und Aufgaben löschen?" }
    private var taskQuestion: String { "Aufgabe „\(title)“ samt Unteraufgaben endgültig löschen?" }

    /// Asks, cancels and finds everything still there (light and dark), then asks again and deletes.
    private func check(question: String, picture: String, kind: Kind, delete: () -> Void) async throws {
        let alert = app.alerts.firstMatch
        for look in ["light", "dark"] {
            try await helper("/appearance/\(look)")
            delete()
            let asked = alert.waitForExistence(timeout: 10)
            if !asked {
                try await Task.sleep(for: .seconds(3))
                let kept = try await exists(kind)
                XCTFail(kept ? "no question" : "deleted without asking")
                return
            }
            XCTAssertTrue(alert.staticTexts[question].exists || alert.label == question, "question: \(alert.debugDescription)")
            try await Task.sleep(for: .seconds(1))
            attach("\(picture)-\(look)-1-question")
            tap(alert.buttons["Abbrechen"])
            XCTAssertTrue(alert.waitForNonExistence(timeout: 10), "question closed")
            try await Task.sleep(for: .seconds(2))
            let kept = try await exists(kind)
            XCTAssertTrue(kept, "Abbrechen keeps it")
            attach("\(picture)-\(look)-2-cancelled")
        }
        try await helper("/appearance/light")
        delete()
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "question")
        tap(alert.buttons["Löschen"])
        var left = true
        for _ in 0..<40 where left {
            try await Task.sleep(for: .milliseconds(500))
            left = try await exists(kind)
        }
        XCTAssertFalse(left, "Löschen deletes")
        try await Task.sleep(for: .seconds(1))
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

    /// The server has no GET for a single project or task, so the lists are read.
    private func exists(_ kind: Kind) async throws -> Bool {
        let id = kind == .project ? projectID : taskID
        var r = URLRequest(url: URL(string: server + (kind == .project ? "/v1/projects" : "/v1/tasks?projectID=\(projectID)"))!)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        // The task list of a deleted project answers 404.
        if code == 404 { return false }
        XCTAssertEqual(code, 200, "list")
        let items = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]], "list")
        return items.contains { ($0["id"] as? String)?.caseInsensitiveCompare(id) == .orderedSame }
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
