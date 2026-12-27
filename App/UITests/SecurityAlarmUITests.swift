import XCTest

/// Card 6B3F41C9: a question marked as security alarm is recognisable in the app (For you, card, card chat, Now) and its
/// notification is time-sensitive. Real app against a real backend; needs a server that knows `alarm` (skipped otherwise).
/// Needs `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` like `TodoUITests`. With `TODO_TOUR_OUT=<dir>` it writes captioned PNGs;
/// `TODO_TOUR_LOOK=light|dark` sets the appearance and names them.
@MainActor
final class SecurityAlarmUITests: XCTestCase {
    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let stamp = Int(Date().timeIntervalSince1970) % 100000
    private var projectName: String { "Zuhause \(stamp)" }
    private var cardTitle: String { "Server im Keller \(stamp)" }
    private let alarm = "Ein neues Gerät hat sich angemeldet. Warst du das?"
    private let ordinary = "Wochenbericht montags oder freitags?"

    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var look: String { env["TODO_TOUR_LOOK"] ?? "light" }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        if environment["TODO_UITEST_SERVER"] == nil || environment["TODO_UITEST_TOKEN"] == nil { throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set") }
    }

    private func post(_ path: String, _ body: [String: Any]?) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: env["TODO_UITEST_SERVER"]! + path)!)
        r.httpMethod = body == nil ? "GET" : "POST"
        r.setValue("Bearer \(env["TODO_UITEST_TOKEN"]!)", forHTTPHeaderField: "Authorization")
        if let body { r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(path) -> \(code): \(String(data: data, encoding: .utf8) ?? "")")
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func seed() async throws {
        let me = try await post("/v1/me", nil)["id"] as! String
        let project = try await post("/v1/projects", ["name": projectName])["id"] as! String
        func card(_ title: String) async throws -> String { try await post("/v1/tasks", ["projectID": project, "title": title])["id"] as! String }
        _ = try await post("/v1/tasks/\(try await card("Wochenbericht \(stamp)"))/questions",
                           ["prompt": ordinary, "options": ["Montags", "Freitags"], "assigneeID": me, "agentName": "Claude Code"])
        let asked = try await post("/v1/tasks/\(try await card(cardTitle))/questions",
                                   ["prompt": alarm, "options": ["Nein, bitte prüfen", "Ja, das war ich"], "assigneeID": me, "alarm": true,
                                    "agentName": "Einbruchs-Überwachung"])
        if asked["alarm"] as? Bool != true { throw XCTSkip("this server does not know security alarms yet") }
    }

    private func launch(select: String? = nil, extra: [String: String] = [:]) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = env["TODO_UITEST_SERVER"]
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = env["TODO_UITEST_TOKEN"]
        if let select { app.launchEnvironment["TODO_DEBUG_SELECT"] = select }
        for (key, value) in extra { app.launchEnvironment[key] = value }
        app.launchArguments += ["-appearance.colorScheme", look == "dark" ? "dark" : "light"]
        app.launch()
    }

    private var word: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Sicherheitsalarm'")).firstMatch }

    /// Scrolls until the element can be tapped (lazy stacks create rows near the visible area only).
    private func reveal(_ element: XCUIElement) {
        _ = element.waitForExistence(timeout: 15)
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.exists && element.isHittable, "not on screen: \(element)")
    }

    /// In portrait the iPad starts with the sidebar collapsed.
    private func showSidebar(for entry: XCUIElement) {
        guard !entry.waitForExistence(timeout: 10) else { return }
        let toggle = app.buttons.matching(NSPredicate(format: "identifier == 'ToggleSidebar' OR label BEGINSWITH 'Seitenleiste'")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "the sidebar can be opened")
        toggle.tap()
    }

    /// Answers the system's permission prompt, which would otherwise cover the app in a picture.
    private func allowNotifications() {
        let allow = NSPredicate(format: "label IN %@", ["Erlauben", "Allow"])
        for _ in 0..<8 {
            // Depending on the OS version the prompt lives in SpringBoard or in the app's own hierarchy.
            let button = springboard.buttons.matching(allow).firstMatch
            if button.exists { button.tap(); break }
            if app.buttons.matching(allow).firstMatch.exists { app.buttons.matching(allow).firstMatch.tap(); break }
            sleep(1)
        }
    }

    private func shot(_ name: String, _ caption: String) {
        guard let out = env["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        Thread.sleep(forTimeInterval: 1.5)
        let screen = XCUIScreen.main.screenshot().image
        let width = screen.size.width
        let device = isPad ? "iPad" : "iPhone"
        let text = NSAttributedString(string: "\(device), \(look == "dark" ? "dunkel" : "hell"). Hier prüfen: \(caption)",
                                      attributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: UIColor.black])
        let head = ceil(text.boundingRect(with: CGSize(width: width - 24, height: 400), options: .usesLineFragmentOrigin, context: nil).height) + 24
        let format = UIGraphicsImageRendererFormat()
        format.scale = screen.scale
        let picture = UIGraphicsImageRenderer(size: CGSize(width: width, height: screen.size.height + head), format: format).image { context in
            UIColor(red: 1, green: 0.93, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: head))
            text.draw(with: CGRect(x: 12, y: 12, width: width - 24, height: head - 24), options: .usesLineFragmentOrigin, context: nil)
            screen.draw(at: CGPoint(x: 0, y: head))
        }
        try? picture.pngData()?.write(to: URL(fileURLWithPath: "\(out)/alarm-\(device.lowercased())-\(look)-\(name).png"))
    }

    func testAlarmIsRecognisableAndArrivesAsNotification() async throws {
        try await seed()

        launch(select: "task:\(cardTitle)")
        allowNotifications()
        XCTAssertTrue(word.waitForExistence(timeout: 30), "card: the question says it is a security alarm")
        reveal(word) // the card opens as a half sheet: bring the question into view
        shot("1-karte", "in der Karte steht „Sicherheitsalarm“ rot mit Warndreieck")
        app.terminate()

        launch()
        let forYou = isPad ? app.descendants(matching: .any)["sidebar.forYou"] : app.tabBars.buttons["Für dich"]
        if isPad { showSidebar(for: forYou) }
        XCTAssertTrue(forYou.waitForExistence(timeout: 30))
        forYou.tap()
        reveal(word)
        // Bring the whole alarm card above the bars, not only its mark.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(word.isHittable, "For you: the alarm is still on screen")
        shot("2-fuer-dich", "in „Für dich“ ist nur der Alarm rot gekennzeichnet")
        let now = app.buttons["moreViews.now"]
        reveal(now)
        let screen = app.descendants(matching: .any)["now.screen"]
        for _ in 0..<4 where !screen.exists {
            if now.exists && now.isHittable { now.tap() }
            if !screen.waitForExistence(timeout: 5) { app.swipeUp() }
        }
        XCTAssertTrue(screen.exists, "Now is open")
        // No scrolling: the heading and the first alarm are both on the first screen.
        // The For-you list stays in the hierarchy behind, so look for a match that can be tapped.
        var alarmOnScreen = false
        for _ in 0..<15 where !alarmOnScreen {
            alarmOnScreen = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Sicherheitsalarm'"))
                .allElementsBoundByIndex.contains { $0.isHittable }
            if !alarmOnScreen { sleep(1) }
        }
        XCTAssertTrue(alarmOnScreen, "Now: the alarm is on screen")
        XCTAssertTrue(app.staticTexts["Jetzt"].firstMatch.isHittable, "Now: the heading is on screen")
        shot("3-jetzt", "in „Jetzt“ steht beim Alarm „Sicherheitsalarm“")
        app.terminate()

        launch(select: "project:\(projectName)")
        let chat = app.buttons["project.tab.chat"]
        XCTAssertTrue(chat.waitForExistence(timeout: 30))
        chat.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier == 'chat.row.card' AND label BEGINSWITH %@", cardTitle)).firstMatch
        reveal(row)
        row.tap()
        XCTAssertTrue(word.waitForExistence(timeout: 20), "card chat: the question says it is a security alarm")
        shot("4-karten-chat", "im Chat der Karte steht „Sicherheitsalarm“ über der Frage")
        app.terminate()

        try await notifications()
    }

    /// With `TODO_UITEST_PUSH_DIR` the host delivers the server's payloads with `simctl push` (needs a signed simulator build
    /// for the time-sensitive entitlement): iOS itself then labels the alarm "DRINGLICH"
    /// (its German word for time-sensitive) and the ordinary question not.
    /// Without it (CI) the app schedules the alarm locally and only its arrival is checked.
    private func notifications() async throws {
        let dir = env["TODO_UITEST_PUSH_DIR"]
        let payload = #"{"aps":{"alert":{"title":"Sicherheitsalarm","body":"\#(alarm)"},"category":"TODO_QUESTION","sound":"default","interruption-level":"time-sensitive"},"kind":"question"}"#
        launch(extra: ["TODO_DEBUG_LOCAL_PUSH": payload, "TODO_DEBUG_LOCAL_PUSH_DELAY": dir == nil ? "15" : "3600"])
        allowNotifications()
        sleep(2)
        XCUIDevice.shared.press(.home)
        guard let dir else {
            _ = notification(containing: "Sicherheitsalarm")
            return
        }
        try Data().write(to: URL(fileURLWithPath: "\(dir)/push-normal"))
        let ordinaryBanner = notification(containing: "Wochenbericht")
        XCTAssertFalse(isTimeSensitive(ordinaryBanner), "an ordinary question is not time-sensitive: \(ordinaryBanner.label)")
        shot("6-normale-frage", "die normale Rückfrage kommt ohne den Hinweis „Dringlich“")
        XCTAssertTrue(ordinaryBanner.waitForNonExistence(timeout: 30))
        try Data().write(to: URL(fileURLWithPath: "\(dir)/push-alarm"))
        let banner = notification(containing: "Sicherheitsalarm")
        XCTAssertTrue(isTimeSensitive(banner), "iOS treats the alarm as time-sensitive: \(banner.label)")
        shot("5-mitteilung", "bei „Sicherheitsalarm“ steht „Dringlich“: iOS stuft die Mitteilung als zeitkritisch ein")
    }

    private func isTimeSensitive(_ banner: XCUIElement) -> Bool {
        ["dringlich", "zeitkritisch", "time sensitive"].contains { banner.label.lowercased().contains($0) }
    }

    private func notification(containing text: String) -> XCUIElement {
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'NotificationShortLookView' AND label CONTAINS %@", text)).firstMatch
        let any = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        if !any.waitForExistence(timeout: 40) {
            // Some simulators present no banners (see `PushOpenUITests`): pull down the notification list instead.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.001))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)))
        }
        XCTAssertTrue(any.waitForExistence(timeout: 20), "the notification is shown: \(text)")
        let found = banner.exists ? banner : any
        print("notification: \(found.label)")
        return found
    }
}
