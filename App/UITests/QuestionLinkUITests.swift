import XCTest

/// `todolino://frage/<id>` (card 5B57CF02): a link from outside opens the question's card. The link goes through the
/// system (`XCUIApplication.open`, i.e. the registered URL scheme), no test hook. Cases: app running, app not running,
/// question answered meanwhile (hint instead of error), question unknown (notice). Needs `TODO_UITEST_SERVER`,
/// `TODO_UITEST_TOKEN` and the demo seed; optional `TODO_TOUR_OUT` for the pictures.
final class QuestionLinkUITests: XCTestCase {
    private var server = "", token = "", out: String?
    private struct Ask { let id: String, taskID: String, options: [String] }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token; out = env["TODO_TOUR_OUT"]
    }

    func testRunningAppOpensTheOpenQuestion() throws {
        let ask = try newQuestion("Soll die Startseite zuerst auf Mobil optimiert werden?")
        let app = launch(dark: false, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30), "on the search screen before the link")
        XCTAssertFalse(app.textFields["task.title"].exists)
        shoot("laeuft-hell-1-vorher")
        let before = XCUIScreen.main.screenshot().pngRepresentation
        open(app, ask)
        shootFirstChange("laeuft-hell-2-waehrend", from: before)
        assertOpenCard(app)
        shoot("laeuft-hell-3-nachher")
    }

    /// Card DA5A63AE: the app is running but not in front; the link brings it back and opens the card.
    func testBackgroundedAppOpensTheOpenQuestion() throws {
        let ask = try newQuestion("Soll das Kontaktformular ein Pflichtfeld Telefon bekommen?")
        let app = launch(dark: false, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.wait(for: .runningBackgroundSuspended, timeout: 10), "in the background")
        open(app, ask)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "the link brings the app back")
        assertOpenCard(app)
    }

    func testClosedAppIsStartedAndOpensTheOpenQuestion() throws {
        let ask = try newQuestion("Welche Farbe bekommt der Knopf auf der Startseite?")
        let app = launch(dark: true, select: nil, start: false)
        XCUIDevice.shared.press(.home)
        shoot("aus-dunkel-1-vorher")   // the app is not running: the home screen
        let before = XCUIScreen.main.screenshot().pngRepresentation
        open(app, ask, running: false)
        shootFirstChange("aus-dunkel-2-waehrend", from: before)
        assertOpenCard(app)
        shoot("aus-dunkel-3-nachher")
    }

    func testAnsweredQuestionOpensItsCardWithAHintNotAnError() throws {
        let ask = try newQuestion("Soll der Newsletter-Hinweis bleiben?", options: ["Ja", "Nein"])
        _ = try post("/v1/questions/\(ask.id.lowercased())/answer", ["answer": ask.options.first ?? "Ja"])
        let app = launch(dark: false, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30))
        shoot("beantwortet-hell-1-vorher")
        let before = XCUIScreen.main.screenshot().pngRepresentation
        open(app, ask)
        shootFirstChange("beantwortet-hell-2-waehrend", from: before)
        let card = app.descendants(matching: .any).matching(identifier: "card.focus.question").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30), "the asked question is outlined, not another one")
        XCTAssertTrue(card.staticTexts["Diese Frage ist schon beantwortet."].exists, "hint inside the outlined question")
        XCTAssertTrue(card.staticTexts["Aufgabe: Design-Review vorbereiten"].exists, "says which task the question belongs to")
        // `isHittable` fails the test by itself while the sheet still settles ("activation point invalid"); wait for the frame.
        let question = card.staticTexts["Soll der Newsletter-Hinweis bleiben?"]
        let onScreen = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in app.windows.firstMatch.frame.contains(question.frame) }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [onScreen], timeout: 10), .completed, "the asked question is on screen")
        XCTAssertFalse(app.staticTexts["Die Rückfrage oder das Review ist nicht mehr offen."].exists, "one hint, not two")
        XCTAssertFalse(app.alerts.firstMatch.exists, "no error alert")
        shoot("beantwortet-hell-3-nachher")
    }

    func testUnknownQuestionSaysSoInsteadOfFailing() throws {
        let app = launch(dark: true, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30))
        shoot("unbekannt-dunkel-1-vorher")
        let before = XCUIScreen.main.screenshot().pngRepresentation
        open(app, Ask(id: UUID().uuidString, taskID: "", options: []))
        shootFirstChange("unbekannt-dunkel-2-waehrend", from: before)
        let notice = app.alerts.firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "notice")
        XCTAssertTrue(notice.staticTexts["Diese Frage gibt es nicht mehr oder du kannst sie nicht sehen."].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "task.title").firstMatch.exists, "no card")
        shoot("unbekannt-dunkel-3-nachher")
        notice.buttons.firstMatch.tap()
    }

    /// The lookup fails (the proxy answers 500 for /v1/questions): a notice that fits a button as well as a link.
    func testFailedLookupSaysSoAndAsksToTryAgain() throws {
        let proxy = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"])
        let ask = try newQuestion("Wann soll die Seite live gehen?")
        try control(proxy, ["questions": ["status": 500]])
        defer { try? control(proxy, [:]) }
        let app = launch(dark: false, select: "search", server: proxy)
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30))
        shoot("offline-hell-1-vorher")
        let before = XCUIScreen.main.screenshot().pngRepresentation
        open(app, ask)
        shootFirstChange("offline-hell-2-waehrend", from: before)
        let notice = app.alerts.firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 30), "notice")
        XCTAssertTrue(notice.staticTexts["Die Frage konnte nicht geladen werden. Prüfe die Verbindung und versuche es noch einmal."].exists)
        shoot("offline-hell-3-nachher")
        notice.buttons.firstMatch.tap()
    }

    // MARK: Helpers

    private func control(_ proxy: String, _ rules: [String: Any]) throws {
        var request = URLRequest(url: URL(string: proxy + "/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        _ = try send(request)
    }

    private func assertOpenCard(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "card.focus.question").firstMatch.waitForExistence(timeout: 30), "the card is open and the question outlined", file: file, line: line)
        XCTAssertFalse(app.staticTexts["Die Rückfrage oder das Review ist nicht mehr offen."].exists, file: file, line: line)
    }

    /// Running app: the link comes through the system, the app is not launched again. Closed app (`running: false`): Xcode
    /// starts it with the link (and the debug sign-in, which only a launch from Xcode can hand over).
    private func open(_ app: XCUIApplication, _ ask: Ask, running: Bool = true) {
        let url = URL(string: "todolino://frage/\(ask.id)")!
        if running { XCUIDevice.shared.system.open(url) } else { app.open(url) }
        // The simulator asks once whether Todolino may open the link.
        let sheet = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Öffnen"]
        if sheet.exists { sheet.tap() }
    }

    private func launch(dark: Bool, select: String?, start: Bool = true, server override: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = override ?? server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        if let select { app.launchEnvironment["TODO_DEBUG_SELECT"] = select }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        if start { app.launch() }
        return app
    }

    /// `settle: false` takes the picture at once (the card or the notice is still coming in): "während" of the sequence.
    /// The first picture after `reference` that differs from it: what the screen shows while the link is being followed.
    private func shootFirstChange(_ name: String, from reference: Data?) {
        guard out != nil else { return }
        let end = Date().addingTimeInterval(20)
        while Date() < end {
            let png = XCUIScreen.main.screenshot().pngRepresentation
            if png != reference { save(png, name); return }
        }
    }

    private func save(_ png: Data, _ name: String) {
        guard let out else { return }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? png.write(to: URL(fileURLWithPath: "\(out)/frage-link-\(device)-\(name).png"))
    }

    private func shoot(_ name: String, settle: Bool = true) {
        guard let out else { return }
        if settle { Thread.sleep(forTimeInterval: 1.5) }
        save(XCUIScreen.main.screenshot().pngRepresentation, name)
    }

    /// A real open question on a task of the demo seed, asked the way an agent asks (POST /v1/tasks/{id}/questions).
    private func newQuestion(_ prompt: String, options: [String]? = nil) throws -> Ask {
        let tasks = try XCTUnwrap(get("/v1/tasks") as? [[String: Any]], "GET /v1/tasks")
        let task = try XCTUnwrap(tasks.first { ($0["title"] as? String) == "Design-Review vorbereiten" }, "demo seed task")
        let taskID = try XCTUnwrap(task["id"] as? String)
        var body: [String: Any] = ["prompt": prompt, "blocking": true, "agentName": "Claude"]
        if let options { body["options"] = options }
        let q = try XCTUnwrap(post("/v1/tasks/\(taskID.lowercased())/questions", body) as? [String: Any], "ask")
        return Ask(id: try XCTUnwrap(q["id"] as? String), taskID: taskID, options: options ?? [])
    }

    private func get(_ path: String) throws -> Any { try send(URLRequest(url: URL(string: server + path)!)) }

    private func post(_ path: String, _ body: [String: Any]) throws -> Any {
        var request = URLRequest(url: URL(string: server + path)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try send(request)
    }

    private func send(_ original: URLRequest) throws -> Any {
        var request = original
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        final class Box: @unchecked Sendable { var data: Data? }
        let box = Box()
        let done = expectation(description: request.url!.path)
        URLSession.shared.dataTask(with: request) { data, _, _ in box.data = data; done.fulfill() }.resume()
        wait(for: [done], timeout: 15)
        return try XCTUnwrap(box.data.flatMap { try? JSONSerialization.jsonObject(with: $0) }, "answer of \(request.url!.path)")
    }
}
