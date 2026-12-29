import XCTest

/// Card 648EAA28: on the iPhone a project's board and list look and work like the phone view of the web app.
/// Runs against the local backend of `scripts/ui-tests.sh` with a project of its own, deleted afterwards.
/// Pictures go to `TODO_TOUR_OUT`.
final class PhoneProjectUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private var projectID = ""
    private let projectName = "Gartenhaus Ostwind"

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server
        self.token = token
        projectID = try await id(of: request("POST", "/v1/projects", body: ["name": projectName]))
        let columns = "/v1/projects/\(projectID)/columns"
        let open = try await id(of: request("POST", columns, body: ["name": "Ideen", "color": "#EB8909"]))
        let done = try await id(of: request("POST", columns, body: ["name": "Fertig", "color": "#058527", "isDone": true]))
        for (title, column) in [("Zaun streichen", open), ("Holz bestellen", open), ("Fundament prüfen", done)] {
            let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": title, "description": "Vor dem Wochenende."])
            _ = try await request("PUT", "/v1/tasks/\(id(of: task))/column", body: ["version": version(of: task), "columnID": column])
        }
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    override func tearDown() async throws {
        if !projectID.isEmpty { _ = try? await request("DELETE", "/v1/projects/\(projectID)") }
    }

    func testBoardAndListReadAndWorkLikeThePhoneViewOfTheWebApp() async throws {
        try await appearance("light")
        openProject()
        XCTAssertTrue(app.staticTexts["project.title"].waitForExistence(timeout: 20), "the page brings its own head")
        XCTAssertFalse(app.segmentedControls["project.layout"].exists, "no second switch of the old page")

        app.buttons["project.view.board"].tap()
        let lanes = app.buttons.matching(identifier: "column.menu")
        XCTAssertTrue(lanes.firstMatch.waitForExistence(timeout: 20), "count screens")
        XCTAssertEqual(lanes.count, 2)
        XCTAssertEqual(lanes.element(boundBy: 0).frame.minY, lanes.element(boundBy: 1).frame.minY, accuracy: 1, "two columns side by side")
        XCTAssertLessThanOrEqual(lanes.element(boundBy: 1).frame.maxX, app.windows.firstMatch.frame.width, "both on screen")
        XCTAssertTrue(app.buttons["Zaun streichen"].exists, "card")
        try await shoot("app-board-light")

        lanes.element(boundBy: 0).tap()
        app.buttons["Aufgabe hinzufügen"].firstMatch.tap()
        let field = app.textFields["board.addTask"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "line for the new task")
        field.typeText("Dach decken\n")
        try await expectTask("Dach decken") { _ in true }

        app.terminate()
        openProject()
        app.buttons["project.view.board"].tap()
        let card = app.buttons["Holz bestellen"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.press(forDuration: 1.2)
        app.buttons["Als erledigt markieren"].firstMatch.tap()
        try await expectTask("Holz bestellen") { $0 == "done" }

        app.buttons["project.view.list"].tap()
        XCTAssertTrue(app.textFields["list.addTask"].firstMatch.waitForExistence(timeout: 10), "quick line under each column")
        let row = app.buttons["Zaun streichen"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "row")
        try await shoot("app-list-light")
        row.swipeRight()
        let done = app.buttons["Als erledigt markieren"].firstMatch
        if done.waitForExistence(timeout: 2) && done.isHittable && done.frame.minX < 100 { done.tap() }
        try await expectTask("Zaun streichen") { $0 == "done" }

        app.buttons["project.more"].tap()
        for entry in ["Anzeige", "Teilen", "Beschreibung", "Umbenennen", "Projekt löschen"] {
            XCTAssertTrue(app.buttons[entry].waitForExistence(timeout: 5), "\(entry) stays reachable")
        }
        try await shoot("app-menu-light")

        try await appearance("dark")
        app.terminate()
        openProject()
        app.buttons["project.view.board"].tap()
        XCTAssertTrue(lanes.firstMatch.waitForExistence(timeout: 20))
        try await shoot("app-board-dark")
        app.buttons["project.view.list"].tap()
        XCTAssertTrue(app.textFields["list.addTask"].firstMatch.waitForExistence(timeout: 10))
        try await shoot("app-list-dark")
        try await appearance("light")
    }

    func testLargestTextStaysOnScreen() async throws {
        try await appearance("light")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        openProject()
        for view in ["board", "list"] {
            let key = app.buttons["project.view.\(view)"]
            XCTAssertTrue(key.waitForExistence(timeout: 20))
            key.tap()
            try await Task.sleep(for: .seconds(2))
            let width = app.windows.firstMatch.frame.width
            for name in ["project.more", "project.view.chat", "project.title"] where app.descendants(matching: .any)[name].firstMatch.exists {
                XCTAssertLessThanOrEqual(app.descendants(matching: .any)[name].firstMatch.frame.maxX, width + 1, name)
            }
            let card = app.buttons["Zaun streichen"]
            for _ in 0..<6 where !card.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(card.isHittable, "\(view): a task is reachable")
            XCTAssertGreaterThanOrEqual(card.frame.minX, -1)
            XCTAssertLessThanOrEqual(card.frame.maxX, width + 1, "\(view): the task fits the screen")
            try await shoot("app-\(view)-large")
            for _ in 0..<6 where !key.isHittable { app.swipeDown() }
        }
    }

    private func openProject() {
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", projectName)).firstMatch
        if !row.waitForExistence(timeout: 10) || !row.isHittable { for _ in 0..<12 where !row.isHittable { app.swipeUp(velocity: .slow) } }
        XCTAssertTrue(row.exists, "project row")
        row.tap()
    }

    private func expectTask(_ title: String, _ holds: (String) -> Bool) async throws {
        for _ in 0..<30 {
            let answer = try await request("GET", "/v1/tasks?projectID=\(projectID)")
            let tasks = (answer as? [[String: Any]]) ?? ((answer as? [String: Any])?["items"] as? [[String: Any]]) ?? []
            if tasks.contains(where: { $0["title"] as? String == title && holds($0["status"] as? String ?? "") }) { return }
            try await Task.sleep(for: .milliseconds(500))
        }
        XCTFail("the server does not have \(title) as expected")
    }

    private func id(of answer: Any) throws -> String { try XCTUnwrap((answer as? [String: Any])?["id"] as? String) }
    private func version(of answer: Any) throws -> Int { try XCTUnwrap((answer as? [String: Any])?["version"] as? Int) }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(look)")))
    }

    private func shoot(_ name: String) async throws {
        try await Task.sleep(for: .seconds(2))
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }

    private func request(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> Any {
        var request = URLRequest(url: try XCTUnwrap(URL(string: server + path)))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(String(decoding: data, as: UTF8.self))")
        return data.isEmpty ? [String: Any]() : try JSONSerialization.jsonObject(with: data)
    }
}
