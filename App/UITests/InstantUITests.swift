import XCTest

/// Card C5E985D4: no waiting and no jumping. Real app against the local backend with a large account behind
/// `scripts/selection-proxy.py`, which slows every request down. Run with
/// `TODO_UITEST_LOAD=1 TODO_TOUR_OUT=<dir> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/InstantUITests`.
final class InstantUITests: XCTestCase {
    private var token = "", proxy = "", out: String?
    private var app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_LOAD"] == "1", let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("needs TODO_UITEST_LOAD=1 (run through scripts/ui-tests.sh)")
        }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        self.token = token; self.proxy = proxy; out = env["TODO_TOUR_OUT"]
        try control([:])
    }

    override func tearDown() {
        if !proxy.isEmpty { try? control([:]) }
    }

    /// An answered question disappears at the tap and does not come back while older lists are still on the way.
    func testAnsweredQuestionNeverComesBack() throws {
        launch()
        let question = firstQuestion()
        try control(["all": ["delay": 2]])
        app.swipeDown()  // a reload is on the way while the answer is given
        let option = app.buttons["Variante A"].firstMatch
        reveal(option)
        shot("answer-1-before")
        option.tap()
        shot("answer-2-after-tap")
        XCTAssertTrue(question.waitForNonExistence(timeout: 1.5), "the answered question is gone at once")
        for second in 1...10 {
            if second == 3 || second == 6 { app.swipeDown() }
            Thread.sleep(forTimeInterval: 1)
            XCTAssertFalse(question.exists, "came back after \(second) s")
        }
        shot("answer-3-ten-seconds-later")
    }

    /// Counter-check: when the server refuses the answer, the question returns together with a message.
    func testRefusedAnswerComesBackWithAMessage() throws {
        launch()
        let question = firstQuestion()
        try control(["answer": ["delay": 3, "status": 500]])
        let option = app.buttons["Variante A"].firstMatch
        reveal(option)
        option.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 1.5), "gone at once")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 15), "the failure is reported")
        shot("answer-4-refused")
        app.alerts.buttons.firstMatch.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10), "the question is back")
    }

    /// Every page seen before shows content at the next tap, without waiting for the server. Writes the timings.
    func testVisitedPagesShowContentAtOnce() throws {
        var lines: [String] = []
        // `TEST_RUNNER_TODO_TOUR_VIDEO=1`: only the slow connection, for a short screen recording.
        for delay in ProcessInfo.processInfo.environment["TODO_TOUR_VIDEO"] == "1" ? [2.0] : [0.3, 2.0] {
            try control([:])
            launch()
            try control(["all": ["delay": delay]])
            for page in pages {
                let first = time(page)
                page.leave()
                let again = time(page)
                page.leave()
                lines.append(String(format: "delay %.1f s | %@ | first %.1f s | again %.1f s", delay, page.name, first, again))
                if let out { try lines.joined(separator: "\n").write(toFile: out + "/timings.txt", atomically: true, encoding: .utf8) }
                XCTAssertLessThan(again, 1.8, "\(page.name) again, at \(delay) s delay")
            }
            app.terminate()
        }
        print(lines.joined(separator: "\n"))
    }

    // MARK: Pages

    private struct Page {
        let name: String
        /// The way there, up to the last tap (not timed: it is the test tool scrolling).
        let approach: () -> Void
        let open: () -> Void
        let marker: XCUIElement
        let leave: () -> Void
    }

    private func containing(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }

    private func reveal(_ element: XCUIElement) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp() }
        for _ in 0..<24 where !(element.exists && element.isHittable) { app.swipeDown() }
    }

    private var pages: [Page] {
        // The tab bar shrinks while scrolling down; a swipe back brings all tabs.
        let tab = { (name: String) in
            let button = self.app.tabBars.buttons[name]
            for _ in 0..<12 where !button.exists { self.app.swipeDown() }
            button.tap()
        }
        let project = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Lastprojekt 01")).firstMatch
        let card = containing("Lastkarte 001")
        let now = app.buttons["moreViews.now"]
        let overview = app.buttons["forYou.commandCenter"]
        return [
            Page(name: "Steuerzentrale", approach: { self.reveal(overview) }, open: { overview.tap() },
                 marker: containing("Lastfrage"), leave: { self.back() }),
            Page(name: "Jetzt", approach: {
                let jump = self.app.buttons["moreViews.jump"]
                if jump.exists { jump.tap() }
                self.reveal(now)
            }, open: { now.tap() }, marker: containing("Lastprojekt"), leave: { self.back() }),
            Page(name: "Projekt", approach: { tab("Projekte"); self.reveal(project) }, open: { project.tap() },
                 marker: card, leave: { self.back(); tab("Für dich") }),
            Page(name: "Karte", approach: {
                tab("Projekte")
                self.reveal(project)
                project.tap()
                XCTAssertTrue(card.waitForExistence(timeout: 60))
            }, open: { card.tap() }, marker: containing("Lastfrage 01"), leave: { self.back(); self.back(); tab("Für dich") }),
        ]
    }

    /// Seconds from the last tap until the marker is on screen.
    private func time(_ page: Page) -> Double {
        page.approach()
        let start = Date()
        page.open()
        // Not `waitForExistence`: it looks only once a second.
        while !page.marker.exists, Date().timeIntervalSince(start) < 60 {}
        let seconds = Date().timeIntervalSince(start)
        XCTAssertTrue(page.marker.exists, "\(page.name): content")
        shot("page-\(page.name)")
        return seconds
    }

    // MARK: Helpers

    private func launch() {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
                               "-appearance.colorScheme", ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] == "dunkel" ? "dark" : "light"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Für dich"].waitForExistence(timeout: 60), "signed in, tab bar")
        app.tabBars.buttons["Für dich"].tap()
    }

    /// The prompt of the first question with "Variante A" under "Braucht dich", scrolled into view.
    private func firstQuestion() -> XCUIElement {
        XCTAssertTrue(app.buttons["forYou.commandCenter"].waitForExistence(timeout: 60), "Für dich")
        let option = app.buttons["Variante A"].firstMatch
        _ = option.waitForExistence(timeout: 30)
        reveal(option)
        XCTAssertTrue(option.isHittable, "an open question with options")
        let shown = containing("Welche Variante soll gebaut werden?")
        XCTAssertTrue(shown.exists, "its prompt")
        let question = containing(String(shown.label.prefix(12)))  // "Lastfrage NN", this one question
        // The whole question in the picture, not only its buttons.
        for _ in 0..<4 where !question.isHittable { app.swipeDown(velocity: .slow) }
        return question
    }

    private func shot(_ name: String) {
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out { try? picture.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png")) }
    }

    private func control(_ rules: [String: Any]) throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: proxy + "/__control")))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        let done = expectation(description: "proxy rules")
        URLSession.shared.dataTask(with: request) { _, _, _ in done.fulfill() }.resume()
        wait(for: [done], timeout: 10)
    }
}
