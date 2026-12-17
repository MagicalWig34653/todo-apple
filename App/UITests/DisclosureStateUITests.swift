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
        XCTAssertTrue(row.waitForExistence(timeout: 20), "project row")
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
        let activity = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aktivität'")).firstMatch
        for _ in 0..<12 where !(activity.exists && activity.isHittable && activity.frame.maxY < app.frame.height * 0.7) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(activity.exists, "Aktivität")
        expect(activity, "eingeklappt")
        activity.tap()
        expect(activity, "ausgeklappt")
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
