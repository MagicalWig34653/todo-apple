import XCTest

/// Pictures of every view switcher of a project on the iPhone (card 11F45981), against the real local backend with made-up
/// data. Runs only with `TODO_TOUR_OUT=<dir>` (see `scripts/ui-tests.sh`); `TODO_TOUR_LOOK=light|dark` chooses the appearance.
@MainActor
final class ViewSwitcherTourUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private var out = ""
    private let projectName = "Gartenhaus Seeblick"

    private var look: String { ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] == "dark" ? "dark" : "light" }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let out = env["TODO_TOUR_OUT"], !out.isEmpty else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN / TODO_TOUR_OUT not set")
        }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tour")
        self.server = server; self.token = token; self.out = out
    }

    @discardableResult
    private func call(_ method: String, _ path: String, _ body: [String: Any]) async throws -> String {
        var r = URLRequest(url: URL(string: server + path)!)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(method) \(path) -> \(code): \(String(decoding: data, as: UTF8.self))")
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["id"] as? String ?? ""
    }

    func testViewSwitchers() async throws {
        let project = try await call("POST", "/v1/projects", ["name": projectName])
        try await call("PATCH", "/v1/me/project-prefs/\(project)", ["revision": 0, "mode": "management"])
        var tasks: [String] = []
        for title in ["Farbe für die Fassade kaufen", "Dielen abschleifen", "Schrauben nachbestellen"] {
            tasks.append(try await call("POST", "/v1/tasks", ["projectID": project, "title": title]))
        }
        try await call("POST", "/v1/tasks/\(tasks[0])/questions", ["prompt": "Soll die Fassade grau oder weiß werden?", "options": ["Grau", "Weiß"], "blocking": false])
        try await call("POST", "/v1/tasks/\(tasks[1])/questions", ["prompt": "Reicht die vorhandene Schleifmaschine?", "options": ["Ja", "Nein"], "blocking": false])

        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects"
        app.launchArguments = ["-push.primerDismissed", "YES", "-appearance.colorScheme", look,
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", projectName)).firstMatch
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        if !row.waitForExistence(timeout: 30) { app.terminate(); app.launch() }
        for _ in 0..<8 where !row.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the new project is listed")
        for _ in 0..<5 where !(row.exists && row.frame.maxY < app.frame.height - 100) { app.swipeUp() }
        row.tap()

        let layout = app.segmentedControls["project.layout"]
        XCTAssertTrue(layout.waitForExistence(timeout: 20), "project page")
        // One slider everywhere: the project areas are as high as the system segmented control below them.
        let area = app.buttons["project.tab.tasks"]
        XCTAssertEqual(area.frame.height, layout.buttons["Liste"].frame.height, accuracy: 3, "same slider height")
        layout.buttons["Liste"].tap()
        try await shot("1-tasks-list")
        layout.buttons["Board"].tap()
        try await shot("2-tasks-board")
        layout.buttons["Liste"].tap()
        app.buttons["project.tab.chat"].tap()
        try await shot("3-chat")

        app.buttons["project.tab.deploy"].tap()
        try await shot("4-deploy")
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 30), "project list")
        row.tap()

        app.buttons["project.agents"].firstMatch.tap()
        let questions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Fragen")).firstMatch
        XCTAssertTrue(questions.waitForExistence(timeout: 30), "sections of the overview")
        try await shot("5-overview-board")
        questions.tap()
        try await shot("6-overview-questions")
        app.buttons["Updates"].firstMatch.tap()
        try await shot("7-overview-updates")

        app.tabBars.buttons["Aufgaben"].tap()
        XCTAssertTrue(app.segmentedControls["planSection"].waitForExistence(timeout: 15), "tasks tab")
        try await shot("8-all-tasks")
    }

    private func shot(_ name: String) async throws {
        try await Task.sleep(for: .seconds(2))
        let picture = XCUIScreen.main.screenshot()
        try picture.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("switcher-\(look)-\(name).png"))
    }
}
