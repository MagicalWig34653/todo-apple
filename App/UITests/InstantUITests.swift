import XCTest

/// Card C5E985D4: no waiting and no jumping. Real app against the local backend with a large account behind
/// `scripts/selection-proxy.py`, which slows every request down. Run with
/// `TODO_UITEST_LOAD=1 TODO_TOUR_OUT=<dir> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/InstantUITests`.
final class InstantUITests: XCTestCase {
    private var token = "", proxy = "", out: String?
    private var app = XCUIApplication()

    /// GitHub's virtual Macs need 2 to 3 s for a tap and a look, even for content that is already there. There the server
    /// is slowed far beyond that instead, so "at once" still means: not waiting for the server.
    private let sharedMachine = ProcessInfo.processInfo.environment["TODO_UITEST_SHARED_VM"] == "1"
    private var atOnce: TimeInterval { sharedMachine ? 6 : 1.8 }
    private var slowServer: Double { sharedMachine ? 8 : 2 }

    override func setUpWithError() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_LOAD"] == "1", let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("needs TODO_UITEST_LOAD=1 (run through scripts/ui-tests.sh)")
        }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        self.token = token; self.proxy = proxy; out = env["TODO_TOUR_OUT"].flatMap { $0.isEmpty ? nil : $0 }
        try control([:])
    }

    override func tearDown() {
        if !proxy.isEmpty { try? control([:]) }
    }

    /// An answered question disappears at the tap and does not come back while older lists are still on the way.
    func testAnsweredQuestionNeverComesBack() throws {
        launch()
        let question = firstQuestion()
        try control(["all": ["delay": slowServer]])
        app.swipeDown()  // a reload is on the way while the answer is given
        let option = app.buttons["Variante A"].firstMatch
        reveal(option)
        shot("answer-1-before")
        option.tap()
        shot("answer-2-after-tap")
        XCTAssertTrue(question.waitForNonExistence(timeout: atOnce), "the answered question is gone at once")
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
        try control(["answer": ["delay": sharedMachine ? 10 : 3, "status": 500]])
        let option = app.buttons["Variante A"].firstMatch
        reveal(option)
        option.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: atOnce), "gone at once")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 30), "the failure is reported")
        shot("answer-4-refused")
        app.alerts.buttons.firstMatch.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10), "the question is back")
    }

    /// Every page seen before shows content at the next tap, without waiting for the server. Writes the timings.
    func testVisitedPagesShowContentAtOnce() throws {
        // GitHub Mac, run 52818083370: the first pass (0.3 s delay) takes 640 s and the second (8 s delay) did not
        // finish within the remaining 560 s. Every wait inside keeps its own limit.
        executionTimeAllowance = 2400
        var lines: [String] = []
        // `TEST_RUNNER_TODO_TOUR_VIDEO=1`: only the slow connection, for a short screen recording.
        for delay in ProcessInfo.processInfo.environment["TODO_TOUR_VIDEO"] == "1" ? [2.0] : [0.3, slowServer] {
            try control([:])
            launch()
            try control(["all": ["delay": delay]])
            for page in pages {
                let first = time(page)
                page.leave()
                let again = time(page)
                page.leave()
                lines.append(String(format: "delay %.1f s | %@ | first %.1f s | again %.1f s", delay, page.name, first, again))
                try record(lines, "timings.txt")
                XCTAssertLessThan(again, atOnce, "\(page.name) again, at \(delay) s delay")
            }
            app.terminate()
        }
        print(lines.joined(separator: "\n"))
    }

    /// Card 59C7CAC4: how long "Für dich" itself takes, cold start and coming back to the tab. No limit: the numbers of a
    /// run with and without a change are compared (same runner type, median of five).
    func testForYouOpensAgain() throws {
        var lines: [String] = []
        for delay in [0.3, 2.0] {
            try control([:])
            launch()  // fills the remembered answers
            XCTAssertTrue(containing("Braucht dich").waitForExistence(timeout: 60))
            try control(["all": ["delay": delay]])
            var cold: [Double] = [], again: [Double] = []
            for _ in 0..<5 {
                app.terminate()
                var start = Date()
                app.launch()
                while !containing("Braucht dich").exists, Date().timeIntervalSince(start) < 60 {}
                cold.append(Date().timeIntervalSince(start))
                app.tabBars.buttons["Aufgaben"].tap()
                XCTAssertTrue(containing("Braucht dich").waitForNonExistence(timeout: 10))
                start = Date()
                app.tabBars.buttons["Für dich"].tap()
                while !containing("Braucht dich").exists, Date().timeIntervalSince(start) < 60 {}
                again.append(Date().timeIntervalSince(start))
                XCTAssertTrue(containing("Braucht dich").exists, "content")
            }
            lines.append(String(format: "delay %.1f s | Für dich | cold start %.1f s | back to the tab %.1f s (median of 5)",
                                delay, cold.sorted()[2], again.sorted()[2]))
            try record(lines, "timings-foryou.txt")
            app.terminate()
        }
        print(lines.joined(separator: "\n"))
    }

    /// Card 90421CDE: how long the first tap on "Aufgaben" and on "Suche" takes after a start, and the tap back. The markers
    /// exist with and without the change, so both runs measure the same (same machine, median of five, no limit).
    func testTasksAndSearchOpen() throws {
        try control([:])
        launch()  // fills the remembered answers
        XCTAssertTrue(containing("Braucht dich").waitForExistence(timeout: 60))
        try control(["all": ["delay": 0.3]])
        let tasks = app.descendants(matching: .any)["planSection"]
        let search = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType IN %@", [XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.searchField.rawValue])).firstMatch
        var opened: [String: [Double]] = [:]
        func tap(_ tab: String, until element: XCUIElement, as name: String) {
            let start = Date()
            app.tabBars.buttons[tab].tap()
            while !element.exists, Date().timeIntervalSince(start) < 60 {}
            opened[name, default: []].append(Date().timeIntervalSince(start))
            XCTAssertTrue(element.exists, name)
        }
        for _ in 0..<5 {
            app.terminate()
            app.launch()
            XCTAssertTrue(containing("Braucht dich").waitForExistence(timeout: 60))
            tap("Aufgaben", until: tasks, as: "Aufgaben first")
            tap("Suche", until: search, as: "Suche first")
            tap("Aufgaben", until: tasks, as: "Aufgaben again")
        }
        let lines = opened.sorted { $0.key < $1.key }
            .map { String(format: "%@ %.2f s (median of 5)", $0.key, $0.value.sorted()[2]) }
        try record(lines, "timings-tasks-search.txt")
        print(lines.joined(separator: "\n"))
    }

    /// The large case (`TODO_SEED_BIG=1`): a card with 50 pictures and one with 200 attachments. Writes the timings.
    func testCardsWithManyAttachments() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["TODO_SEED_BIG"] != "1", "needs TODO_SEED_BIG=1")
        var lines: [String] = []
        for delay in ProcessInfo.processInfo.environment["TODO_TOUR_VIDEO"] == "1" ? [2.0] : [0.3, 2.0] {
            for (name, title) in [("50 Bilder", "Bilderkarte"), ("200 Anhänge", "Anhangkarte")] {
                try control([:])
                launch()
                try control(["all": ["delay": delay]])
                let project = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Anhangprojekt")).firstMatch
                for _ in 0..<12 where !app.tabBars.buttons["Projekte"].exists { app.swipeDown() }
                app.tabBars.buttons["Projekte"].tap()
                reveal(project)
                project.tap()
                let card = containing(title)
                XCTAssertTrue(card.waitForExistence(timeout: 60))
                for visit in ["first", "again"] {
                    let start = Date()
                    card.tap()
                    let header = app.staticTexts["Anhänge"].firstMatch
                    let skeleton = app.descendants(matching: .any)["card.loading"].firstMatch
                    // Content stands when the placeholder is gone and the section is there, not merely its title.
                    while skeleton.exists || !header.exists, Date().timeIntervalSince(start) < 60 {}
                    let opened = Date().timeIntervalSince(start)
                    XCTAssertTrue(header.exists && !skeleton.exists, "\(name): content")
                    let file = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Bild 00")).firstMatch
                    // Rows are built as they come on screen, so scroll there; the scrolling counts into the picture time.
                    reveal(file)
                    XCTAssertTrue(file.exists && file.isHittable, "\(name): the first picture row")
                    app.swipeUp(velocity: .slow)  // a screen full of rows, not only the first one
                    // All pictures on screen: wait until no more magenta appears for longer than one more download takes.
                    var most = 0, completeAfter = 0.0, lastRise = Date()
                    while Date().timeIntervalSince(lastRise) < 2 * delay + 2, Date().timeIntervalSince(start) < 90 {
                        let hits = magentaPixels()
                        if hits > most + 100 { most = hits; lastRise = Date(); completeAfter = lastRise.timeIntervalSince(start) }
                    }
                    XCTAssertGreaterThan(most, 300, "\(name): pictures")
                    shot("files-\(title)-\(visit)-\(Int(delay * 10))")
                    lines.append(String(format: "delay %.1f s | %@ | %@ | tap to content %.1f s | tap to all pictures on screen %.1f s (with scrolling) | previews fetched %d",
                                        delay, name, visit, opened, completeAfter, try previewsFetched()))
                    try record(lines, "timings-files.txt")
                    if visit == "first" { back() }
                }
                app.terminate()
            }
        }
        print(lines.joined(separator: "\n"))
    }

    /// The seeded pictures are magenta noise: more of it than a few stray pixels means a thumbnail is on screen.
    private func magentaPixels() -> Int {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return 0 }
        let width = 300, height = 650
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return 0 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var hits = 0
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i] > 190 && pixels[i + 1] < 70 && pixels[i + 2] > 190 { hits += 1 }
        return hits
    }

    /// Picture downloads since the last rule change.
    private func previewsFetched() throws -> Int {
        var data = Data()
        let done = expectation(description: "proxy log")
        URLSession.shared.dataTask(with: try XCTUnwrap(URL(string: proxy + "/__log"))) { body, _, _ in data = body ?? Data(); done.fulfill() }.resume()
        wait(for: [done], timeout: 10)
        let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        return entries.filter { $0["rule"] as? String == "attachment-preview" }.count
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
        for _ in 0..<12 where !onScreen(element) { app.swipeUp() }
        for _ in 0..<24 where !onScreen(element) { app.swipeDown() }
    }

    /// Asking a half-built row of a long list whether it is hittable can fail the test, so its frame is checked first.
    private func onScreen(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame, window = app.windows.firstMatch.frame
        return !frame.isEmpty && window.insetBy(dx: 0, dy: 60).contains(CGPoint(x: frame.midX, y: frame.midY)) && element.isHittable
    }

    /// Scrolls until the element's frame is well inside the window, without asking whether it is hittable.
    private func bringIntoView(_ element: XCUIElement) {
        let visible = { element.exists && self.app.windows.firstMatch.frame.insetBy(dx: 0, dy: 110).contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) }
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<12 where !visible() { app.swipeUp() }
        for _ in 0..<24 where !visible() { app.swipeDown() }
    }

    private var pages: [Page] {
        // The tab bar shrinks while scrolling down; a swipe back brings all tabs.
        let tab = { (name: String) in
            let button = self.app.tabBars.buttons[name]
            for _ in 0..<24 where !button.exists { self.app.swipeDown() }
            _ = button.waitForExistence(timeout: 10)
            button.tap()
        }
        let project = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Lastprojekt 01")).firstMatch
        let card = containing("Lastkarte 001")
        let now = app.buttons["moreViews.now"]
        let overview = app.buttons["moreViews.overview"]
        return [
            Page(name: "Projekt", approach: { tab("Projekte"); self.reveal(project) }, open: { project.tap() },
                 marker: card, leave: { self.back(); tab("Für dich") }),
            Page(name: "Karte", approach: {
                tab("Projekte")
                self.reveal(project)
                project.tap()
                XCTAssertTrue(card.waitForExistence(timeout: 60))
            }, open: { card.tap() }, marker: containing("Lastfrage 01"), leave: { self.back(); self.back(); tab("Für dich") }),
            Page(name: "Steuerzentrale", approach: { self.reveal(overview) }, open: { overview.tap() },
                 marker: containing("Lastfrage"), leave: { self.back() }),
            Page(name: "Jetzt", approach: {
                let jump = self.app.buttons["moreViews.jump"]
                if jump.exists { jump.tap() }
                self.bringIntoView(now)
            }, open: { now.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }, marker: containing("Lastprojekt"), leave: { self.back() }),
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
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "YES",
                               "-appearance.colorScheme", ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] == "dunkel" ? "dark" : "light"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Für dich"].waitForExistence(timeout: 60), "signed in, tab bar")
        app.tabBars.buttons["Für dich"].tap()
    }

    /// The prompt of the first question with "Variante A" under "Braucht dich", scrolled into view.
    private func firstQuestion() -> XCUIElement {
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 60), "Für dich")
        // iPhone page (card 59C7CAC4): the team's questions are under "Ganzes Team".
        if app.buttons["Ganzes Team"].waitForExistence(timeout: 20) { app.buttons["Ganzes Team"].tap() }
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

    /// The timings so far: in the result bundle, and next to the pictures when a folder is given.
    private func record(_ lines: [String], _ name: String) throws {
        let text = lines.joined(separator: "\n")
        let attachment = XCTAttachment(string: text)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out { try text.write(toFile: out + "/" + name, atomically: true, encoding: .utf8) }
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
