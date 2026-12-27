import XCTest

/// Card 4C2C3685: no button waits for saving or reloading. Real app against the local backend behind
/// `scripts/selection-proxy.py`, which answers every request 2 s late. Run with
/// `TODO_TOUR_OUT=<dir> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/InstantActionsUITests`.
final class InstantActionsUITests: XCTestCase {
    private var token = "", proxy = "", out: String?
    private let app = XCUIApplication()
    private var dark: Bool { ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] == "dunkel" }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("needs scripts/ui-tests.sh")
        }
        self.token = token; self.proxy = proxy; out = env["TODO_TOUR_OUT"].flatMap { $0.isEmpty ? nil : $0 }
        try control([:])
    }

    override func tearDown() {
        if !proxy.isEmpty { try? control([:]) }
    }

    func testCardActionsShowAtOnceAndARefusalTakesBackOnlyItsEntry() throws {
        let project = try send("POST", "v1/projects", ["name": "Gartenfest"])["id"] as? String ?? ""
        let title = "Einladungen \(Int(Date().timeIntervalSince1970) % 100_000)"
        let card = try send("POST", "v1/tasks", ["projectID": project, "title": title])["id"] as? String ?? ""
        for text in ["Gästeliste prüfen", "Karten drucken"] { _ = try send("POST", "v1/tasks/\(card)/acceptance-criteria", ["text": text]) }
        let sub = try send("POST", "v1/tasks", ["projectID": project, "title": "Adressen sammeln"])["id"] as? String ?? ""
        _ = try send("PUT", "v1/tasks/\(sub)/structure", ["parentTaskID": card])

        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "task:\(title)"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "YES",
                               "-appearance.colorScheme", dark ? "dark" : "light"]
        app.launch()
        let first = row("Gästeliste prüfen"), second = row("Karten drucken")
        XCTAssertTrue(first.waitForExistence(timeout: 90), "the card is open")
        reveal(first)
        shot("1-before")

        try control(["all": ["delay": 2]])
        first.tap()
        XCTAssertEqual(first.value as? String, "Erfüllt", "ticked at the tap")
        XCTAssertFalse(try answered("criterion"), "shown before the server answered")
        shot("2-criterion-after-tap")

        let check = app.buttons["subtask.check"].firstMatch
        reveal(check)
        check.tap()
        shot("3-subtask-after-tap")
        XCTAssertEqual(check.label, "Wieder öffnen", "subtask ticked at the tap")

        let field = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'chat.field.task' AND (elementType == %d OR elementType == %d)",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)).firstMatch
        reveal(field)
        field.tap()
        field.typeText("Bitte bis Freitag")
        // Longer than 2 s only here: the message has to be scrolled into the picture while it is still on its way.
        try control(["all": ["delay": 12]])
        app.buttons["chat.send.task"].tap()
        let sending = app.descendants(matching: .any)["chat.bubble.sending"].firstMatch
        XCTAssertTrue(sending.exists, "the message stands in the history at the tap")
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        shot("4-comment-after-tap")
        try control(["all": ["delay": 2]])
        XCTAssertTrue(app.descendants(matching: .any)["chat.bubble.mine"].firstMatch.waitForExistence(timeout: 20), "saved")
        shot("4b-comment-saved")
        try waitForServer("criterion and subtask saved") {
            try self.completed(card) == ["Gästeliste prüfen"] && self.status(sub, in: project) == "done"
        }

        // The server refuses the next tick: only this entry springs back, and the message says which and why.
        try control(["all": ["delay": 2], "criterion": ["status": 403]])
        reveal(second)
        second.tap()
        XCTAssertEqual(second.value as? String, "Erfüllt", "ticked at the tap")
        shot("5-refused-after-tap")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20), "the refusal is reported")
        XCTAssertTrue(alert.staticTexts["Nicht gespeichert: „Karten drucken“"].exists, "it names the entry")
        shot("6-refused-message")
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(second.waitForExistence(timeout: 5), "the card stays open behind the message")
        XCTAssertEqual(second.value as? String, "Offen", "this one is back")
        XCTAssertEqual(first.value as? String, "Erfüllt", "the other one stays")
        shot("7-refused-taken-back")
        XCTAssertEqual(try completed(card), ["Gästeliste prüfen"])
    }

    private func row(_ text: String) -> XCUIElement {
        app.buttons.matching(identifier: "criteria.row").matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Well inside the window: a row at the bottom edge is "hittable" but lies under the chat field.
    private func reveal(_ element: XCUIElement) {
        let visible = { element.exists && self.app.windows.firstMatch.frame.insetBy(dx: 0, dy: 170).contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) }
        _ = element.waitForExistence(timeout: 10)
        for _ in 0..<12 where !visible() { app.swipeUp(velocity: .slow) }
        for _ in 0..<12 where !visible() { app.swipeDown(velocity: .slow) }
    }

    private func shot(_ name: String) {
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out { try? picture.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(dark ? "dark" : "light").png")) }
    }

    // MARK: Server

    private func completed(_ card: String) throws -> [String] {
        let list = try json("GET", "\(proxy)/v1/tasks/\(card)/acceptance-criteria", nil) as? [[String: Any]] ?? []
        return list.filter { $0["completed"] as? Bool == true }.compactMap { $0["text"] as? String }
    }

    private func status(_ task: String, in project: String) throws -> String? {
        let list = try json("GET", "\(proxy)/v1/tasks?projectID=\(project)", nil) as? [[String: Any]] ?? []
        return list.first { $0["id"] as? String == task }?["status"] as? String
    }

    private func answered(_ rule: String) throws -> Bool {
        (try json("GET", proxy + "/__log", nil) as? [[String: Any]] ?? []).contains { $0["rule"] as? String == rule }
    }

    private func waitForServer(_ what: String, _ done: () throws -> Bool) throws {
        let end = Date().addingTimeInterval(30)
        while try !done() {
            guard Date() < end else { return XCTFail(what) }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    private func control(_ rules: [String: Any]) throws { _ = try json("POST", proxy + "/__control", rules) }

    private func send(_ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> [String: Any] {
        try json(method, "\(proxy)/\(path)", body) as? [String: Any] ?? [:]
    }

    private func json(_ method: String, _ url: String, _ body: [String: Any]?) throws -> Any {
        var request = URLRequest(url: try XCTUnwrap(URL(string: url)))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        var data = Data(), status = 0
        let done = expectation(description: url)
        URLSession.shared.dataTask(with: request) { d, response, _ in
            data = d ?? Data(); status = (response as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill()
        }.resume()
        wait(for: [done], timeout: 30)
        XCTAssertTrue((200..<300).contains(status), "\(method) \(url): \(status)")
        return data.isEmpty ? [String: Any]() : try JSONSerialization.jsonObject(with: data)
    }
}
