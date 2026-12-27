import XCTest

/// Card C7C51871: what stands on a card while a tapped question is still on the way (notification text, placeholder rows,
/// "no longer open", project name) appears and goes away again, also after a failure, when closed early and when the
/// server has nothing new. Real backend behind `scripts/selection-proxy.py` (run through `scripts/ui-tests.sh`); the
/// notification is the real delegate called by the debug build. `TODO_TOUR_OUT` writes before/during/after pictures.
final class PushNoticeStatesUITests: XCTestCase {
    private struct Asked { let projectID, projectName, taskID, questionID, payload: String }
    private var server = "", token = "", proxy = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("needs TODO_UITEST_SERVER/TOKEN/DELAY_PROXY (run through scripts/ui-tests.sh)")
        }
        self.server = server; self.token = token; self.proxy = proxy
        try control([:])
    }

    override func tearDown() {
        if !proxy.isEmpty { try? control([:]) }
    }

    // MARK: notification text

    func testTheNotificationTextGoesWhenTheAnswerArrives() throws {
        let app = try tap(ask(), rules: ["card-context": ["hold": true]], shot: "loading")
        let notice = element(app, "card.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        XCTAssertTrue(notice.label.contains("Antworten werden geladen"), notice.label)
        try shoot(app, "loading-during")
        try control([:])
        XCTAssertTrue(notice.waitForNonExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Den kleinen"].waitForExistence(timeout: 10))
        try shoot(app, "loading-after")
    }

    func testTheOfflineTextGoesWhenTheNetworkIsBack() throws {
        try recovers(from: ["all": ["drop": true]], shot: "offline")
    }

    func testTheTextGoesWhenTheServerRecoversFromAnError() throws {
        try recovers(from: ["card-context": ["status": 500]], shot: "error")
    }

    private func recovers(from rules: [String: Any], shot: String) throws {
        let app = try tap(ask(), rules: rules, shot: shot)
        let notice = element(app, "card.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        XCTAssertTrue(wait(20) { notice.label.contains("Keine Verbindung") }, notice.label)
        try shoot(app, "\(shot)-during")
        try control([:])
        XCTAssertTrue(notice.waitForNonExistence(timeout: 20), "the text stays although the server answers again")
        XCTAssertTrue(app.buttons["Den kleinen"].waitForExistence(timeout: 10))
        try shoot(app, "\(shot)-after")
    }

    func testClosingWhileLoadingLeavesNothingBehind() throws {
        let app = try tap(ask(), rules: ["card-context": ["hold": true]], shot: "abort")
        let notice = element(app, "card.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        try shoot(app, "abort-during")
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 10))
        try control([:])
        XCTAssertFalse(notice.waitForExistence(timeout: 5))
        try shoot(app, "abort-after")
    }

    // MARK: no longer open

    func testAWithdrawnQuestionSaysSoAndTheNextTargetDoesNot() throws {
        let asked = try ask()
        let next = try ask()
        // The notification names a question the card no longer has.
        let withdrawn = Asked(projectID: asked.projectID, projectName: asked.projectName, taskID: asked.taskID, questionID: asked.questionID,
                              payload: asked.payload.replacingOccurrences(of: asked.questionID.uppercased(), with: UUID().uuidString))
        let app = try tap(withdrawn, rules: ["card-context": ["hold": true]], shot: "closed")
        XCTAssertTrue(element(app, "card.notice").waitForExistence(timeout: 20))
        XCTAssertFalse(element(app, "card.closed").exists)
        try shoot(app, "closed-during")
        try control([:])
        XCTAssertTrue(element(app, "card.closed").waitForExistence(timeout: 20))
        XCTAssertTrue(element(app, "card.notice").waitForNonExistence(timeout: 10))
        try shoot(app, "closed-after")
        app.open(try XCTUnwrap(URL(string: "todolino://frage/\(next.questionID)")))
        XCTAssertTrue(element(app, "card.closed").waitForNonExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Den kleinen"].waitForExistence(timeout: 20))
        try shoot(app, "closed-next")
    }

    /// Nothing new to decide: answered elsewhere meanwhile, the card shows that answer instead of the notification text.
    func testTheNotificationTextGoesWhenTheQuestionWasAnsweredMeanwhile() throws {
        let asked = try ask()
        let app = try tap(asked, rules: ["card-context": ["hold": true]], shot: "answered")
        XCTAssertTrue(element(app, "card.notice").waitForExistence(timeout: 20))
        try shoot(app, "answered-during")
        _ = try request("POST", "/v1/questions/\(asked.questionID)/answer", ["answer": "Den kleinen", "version": 1])
        try control([:])
        XCTAssertTrue(element(app, "card.notice").waitForNonExistence(timeout: 20))
        try shoot(app, "answered-after")
        XCTAssertTrue(app.staticTexts["Diese Frage ist schon beantwortet."].waitForExistence(timeout: 10))
    }

    func testACardThatIsGoneDoesNotKeepTheNotificationText() throws {
        let app = try tap(ask(), rules: ["card-context": ["status": 404]], shot: "gone")
        XCTAssertTrue(element(app, "card.closed").waitForExistence(timeout: 20))
        XCTAssertTrue(element(app, "card.notice").waitForNonExistence(timeout: 10))
        try shoot(app, "gone-after")
    }

    // MARK: placeholder rows

    func testThePlaceholderRowsUnderTheQuestionGo() throws {
        try goes("card.loading", holding: "card-planning", then: nil, shot: "rows")
    }

    func testThePlaceholderRowsUnderTheQuestionGoAfterAFailure() throws {
        try goes("card.loading", holding: "card-planning", then: ["status": 500], shot: "rowserror")
    }

    func testTheAttachmentPlaceholderGoes() throws {
        try goes("card.files.loading", holding: "card-files", then: nil, shot: "files")
    }

    func testTheAttachmentPlaceholderGoesAfterAFailure() throws {
        try goes("card.files.loading", holding: "card-files", then: ["status": 500], shot: "fileserror")
    }

    private func goes(_ identifier: String, holding rule: String, then end: [String: Any]?, shot: String) throws {
        let app = try tap(ask(), rules: [rule: ["hold": true]], shot: shot)
        XCTAssertTrue(app.buttons["Den kleinen"].waitForExistence(timeout: 20))
        let placeholder = element(app, identifier)
        // On screen, not merely laid out below the fold: the pictures have to show it.
        func visible() -> Bool { placeholder.exists && placeholder.frame.maxY < app.frame.height - 120 }
        for _ in 0..<4 where !visible() { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(visible(), "\(placeholder.frame)")
        try shoot(app, "\(shot)-during")
        try control(end.map { [rule: $0] } ?? [:])
        XCTAssertTrue(placeholder.waitForNonExistence(timeout: 20))
        try shoot(app, "\(shot)-after")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3), "no alert over the card")
        XCTAssertTrue(app.buttons["Fertig"].firstMatch.isHittable, "the card is still there")
    }

    // MARK: project name

    func testACardOfANewProjectNeverStandsWithoutAName() throws {
        // A first start fills the cache; the project is created after the app was quit.
        let first = launch(try ask(), delivery: "600", keepCache: false)
        Thread.sleep(forTimeInterval: 9)
        try shoot(first, "project-before")
        first.terminate()
        let late = try ask(newProject: true)
        try control(["all": ["delay": 5.0]])
        let app = launch(late, delivery: "0", keepCache: true)
        let name = element(app, "card.project")
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        XCTAssertTrue(name.label.contains("Lädt") || name.label.contains(late.projectName), "only the colour dot at the top: \(name.label)")
        try shoot(app, "project-during")
        try control([:])
        XCTAssertTrue(wait(40) { name.label.contains(late.projectName) }, name.label)
        try shoot(app, "project-after")
    }

    // MARK: helpers

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func wait(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end { Thread.sleep(forTimeInterval: 0.3) }
        return condition()
    }

    private func shoot(_ app: XCUIApplication, _ name: String) throws {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.5)
        try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }

    /// The app runs and is in step, then the rules apply and the notification is tapped.
    private func tap(_ asked: Asked, rules: [String: Any], shot: String) throws -> XCUIApplication {
        let app = launch(asked, delivery: "12", keepCache: false)
        Thread.sleep(forTimeInterval: 9)
        try shoot(app, "\(shot)-before")
        try control(rules)
        return app
    }

    private func launch(_ asked: Asked, delivery: String, keepCache: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "1"]
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_DELIVER_RESPONSE"] = asked.payload
        app.launchEnvironment["TODO_DEBUG_DELIVER_ONLY"] = "didReceive"
        app.launchEnvironment["TODO_DEBUG_DELIVER_DELAY"] = delivery
        if keepCache { app.launchEnvironment["TODO_DEBUG_KEEP_CACHE"] = "1" }
        app.launch()
        return app
    }

    /// A card of its own with an open question, asked just now.
    private func ask(newProject: Bool = false) throws -> Asked {
        let project: [String: Any]
        if newProject {
            project = try XCTUnwrap(request("POST", "/v1/projects", ["name": "Neu \(UUID().uuidString.prefix(4))"]) as? [String: Any])
        } else {
            let projects = try XCTUnwrap(request("GET", "/v1/projects") as? [[String: Any]])
            project = try XCTUnwrap(projects.first { ($0["name"] as? String) == "Umzug" } ?? projects.first)
        }
        let projectID = try XCTUnwrap(project["id"] as? String)
        let projectName = try XCTUnwrap(project["name"] as? String)
        let task = try XCTUnwrap(request("POST", "/v1/tasks", ["projectID": projectID, "title": "Transporter mieten"]) as? [String: Any])
        let taskID = try XCTUnwrap(task["id"] as? String)
        let text = "Welchen Wagen soll ich reservieren?"
        let question = try XCTUnwrap(request("POST", "/v1/tasks/\(taskID.lowercased())/questions", ["prompt": text, "options": ["Den kleinen", "Den großen"]]) as? [String: Any])
        let questionID = try XCTUnwrap(question["id"] as? String)
        let payload = """
        {"aps":{"alert":{"title":"Rückfrage: Transporter mieten","body":"\(text)"},"category":"TODO_QUESTION","thread-id":"\(projectID.uppercased())"},\
        "kind":"question","taskID":"\(taskID.uppercased())","projectID":"\(projectID.uppercased())","subjectID":"\(questionID.uppercased())"}
        """
        return Asked(projectID: projectID, projectName: projectName, taskID: taskID, questionID: questionID.lowercased(), payload: payload)
    }

    private func control(_ rules: [String: Any]) throws { _ = try send(proxy, "POST", "/__control", rules) }
    private func request(_ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> Any { try send(server, method, path, body) }

    private func send(_ base: String, _ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> Any {
        var request = URLRequest(url: try XCTUnwrap(URL(string: base + path)))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let done = expectation(description: "\(method) \(path)")
        nonisolated(unsafe) var answer = Data()
        nonisolated(unsafe) var status = 0
        URLSession.shared.dataTask(with: request) { data, response, _ in
            answer = data ?? Data(); status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 30)
        XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(String(decoding: answer, as: UTF8.self))")
        return (try? JSONSerialization.jsonObject(with: answer)) ?? [:]
    }
}
