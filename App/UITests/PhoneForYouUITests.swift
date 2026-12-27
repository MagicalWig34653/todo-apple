import XCTest

/// Card 59C7CAC4: on the iPhone "Für dich" looks and reads like the phone view of the web app, under Apple's tab bar.
/// Runs against the local backend of `scripts/ui-tests.sh` (seeds FEED STATE BOARD W3 CHAT). Pictures of the page in
/// light and dark go to `TODO_TOUR_OUT`.
final class PhoneForYouUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    func testForYouReadsLikeThePhoneViewOfTheWebApp() async throws {
        try await appearance("light")
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        XCTAssertTrue(app.staticTexts["Was dich braucht und was in deinen Projekten passiert."].waitForExistence(timeout: 20), "hint of the PWA")
        XCTAssertFalse(app.navigationBars["Für dich"].exists, "the page brings its own head")
        XCTAssertEqual(app.tabBars.buttons.allElementsBoundByIndex.map(\.label), ["Für dich", "Aufgaben", "Projekte", "Suche"], "Apple's bar stays")
        let keys = ["assistant.open", "quickAddButton", "accountMenu"].map { app.buttons[$0] }
        for key in keys { XCTAssertTrue(key.isHittable, "\(key.identifier) in the head") }
        XCTAssertLessThan(keys[0].frame.maxX, keys[1].frame.minX)
        XCTAssertLessThan(keys[1].frame.maxX, keys[2].frame.minX)
        XCTAssertTrue(app.buttons["Nur an mich"].waitForExistence(timeout: 20), "segments")
        app.buttons["Ganzes Team"].tap()
        XCTAssertTrue(app.buttons["Ganzes Team"].isSelected)
        XCTAssertFalse(app.buttons["forYou.commandCenter"].exists, "no overview block, the PWA has none")
        XCTAssertFalse(app.buttons["moreViews.jump"].exists, "no jump line, the PWA has none")
        for dark in [false, true] {
            if dark {
                try await appearance("dark")
                app.terminate(); app.launch()
                XCTAssertTrue(app.buttons["Ganzes Team"].waitForExistence(timeout: 30))
                app.buttons["Ganzes Team"].tap()
            }
            try await Task.sleep(for: .seconds(3))
            let look = dark ? "dark" : "light"
            for page in 1...12 {
                shoot("app-\(look)-\(page)")
                app.swipeUp(velocity: .slow)
                try await Task.sleep(for: .seconds(1))
            }
            app.terminate(); app.launch()
            XCTAssertTrue(app.buttons["Nur an mich"].waitForExistence(timeout: 30))
            // Status bar and deploys arrive late and move the segments: tap once the page stands still.
            try await Task.sleep(for: .seconds(3))
            app.buttons["Nur an mich"].tap()
            XCTAssertTrue(app.buttons["Nur an mich"].isSelected)
            try await Task.sleep(for: .seconds(1))
            for page in 1...6 {
                shoot("app-\(look)-mine-\(page)")
                app.swipeUp(velocity: .slow)
                try await Task.sleep(for: .seconds(1))
            }
            app.terminate(); app.launch()
            XCTAssertTrue(app.buttons["Ganzes Team"].waitForExistence(timeout: 30))
            app.buttons["Ganzes Team"].tap()
        }
        try await appearance("light")
        let more = app.buttons["moreViews.now"]
        for _ in 0..<12 where !more.isHittable { app.swipeDown() }
        for _ in 0..<20 where !more.isHittable { app.swipeUp() }
        XCTAssertTrue(more.isHittable, "Weitere Ansichten")
        more.tap()
        XCTAssertTrue(app.navigationBars["Jetzt"].waitForExistence(timeout: 15) || app.staticTexts["Jetzt"].exists)
    }

    /// Nothing on the page is wider than the screen with the largest accessibility text (acceptance finding B1), in both
    /// parts of the page, light and dark.
    func testLargestTextStaysOnScreen() async throws {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        for look in ["light", "dark"] {
            try await appearance(look)
            for (segment, name) in [("Ganzes Team", "all"), ("Nur an mich", "mine")] {
                app.terminate(); app.launch()
                XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
                XCTAssertTrue(app.buttons[segment].waitForExistence(timeout: 30), "segments")
                try await Task.sleep(for: .seconds(3))
                app.buttons[segment].tap()
                try await Task.sleep(for: .seconds(1))
                // "Nur an mich" goes on to the own question, review and card.
                for page in 1...(name == "mine" ? 22 : 6) {
                    try assertNothingOffTheSides("\(look) \(name) page \(page)")
                    shoot("app-large-\(look)-\(name)-\(page)")
                    app.swipeUp(velocity: .slow)
                    try await Task.sleep(for: .seconds(1))
                }
            }
        }
        try await appearance("light")
    }

    /// "Ganzes Team": a question with options also takes an own answer, short options stand side by side, and a review
    /// says what is missing when "send back" is tapped without a note (findings B2, B3, B6).
    func testQuestionTakesAnOwnAnswerAndReviewAsksForTheNote() async throws {
        try await appearance("light")
        app.launch()
        XCTAssertTrue(app.buttons["Ganzes Team"].waitForExistence(timeout: 30), "segments")
        app.buttons["Ganzes Team"].tap()
        let field = app.descendants(matching: .any)["question.answer"].firstMatch
        for _ in 0..<12 where !field.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(field.isHittable, "own answer field")
        let options = ["Ja, mobil zuerst", "Desktop zuerst"].map { app.buttons[$0].firstMatch }
        XCTAssertTrue(options.allSatisfy(\.exists), "options of the seeded question")
        XCTAssertEqual(options[0].frame.midY, options[1].frame.midY, accuracy: 2, "side by side")
        shoot("app-light-question")
        let send = app.buttons["review.changes"].firstMatch
        // A key behind the talk bar counts as hittable, but the tap lands on the bar: bring it above the bar first.
        let bar = app.descendants(matching: .any)["phone.entry"].firstMatch
        for _ in 0..<12 where !send.isHittable || (bar.exists && send.frame.maxY > bar.frame.minY) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(send.isHittable && send.isEnabled, "send key of the review is live")
        shoot("app-light-review-before-send")
        send.tap()
        XCTAssertTrue(app.staticTexts["review.noteRequired"].waitForExistence(timeout: 5), "says what is missing")
        for _ in 0..<12 where !field.isHittable { app.swipeDown(velocity: .slow) }
        field.tap()
        field.typeText("Erst beides skizzieren")
        app.buttons["question.send"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Startseite zuerst auf Mobil"))
            .element(boundBy: 0).waitForNonExistence(timeout: 20), "the answered question leaves the list")
    }

    /// "Nur an mich" with everything the person can be responsible for (seed MINE), and the second step of a deletion,
    /// light and dark (acceptance finding B9).
    func testOwnEntriesAndTheSecondDeleteStep() async throws {
        for look in ["light", "dark"] {
            try await appearance(look)
            app.terminate(); app.launch()
            XCTAssertTrue(app.buttons["Nur an mich"].waitForExistence(timeout: 30), "segments")
            try await Task.sleep(for: .seconds(3))
            app.buttons["Nur an mich"].tap()
            var missing = ["Codex", "Soll ich den großen Saal reservieren?", "Der Flyer ist fertig gesetzt.",
                           "Newsletter verschicken", "Steuerunterlagen abgeben"]
            for _ in 0..<16 where !missing.isEmpty {
                missing.removeAll { app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", $0)).firstMatch.exists }
                if !missing.isEmpty { app.swipeUp(velocity: .slow) }
            }
            XCTAssertEqual(missing, [], "own entries under \"Nur an mich\"")
            // The file of an own review is named and can be opened and saved, like in the web app.
            let view = app.buttons["review.file.view"].firstMatch
            for _ in 0..<10 where !view.exists { app.swipeDown(velocity: .slow) }
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "flyer.png")).firstMatch.exists, "file name")
            XCTAssertTrue(view.exists && app.buttons["review.file.download"].firstMatch.exists, "view and download")
            app.terminate(); app.launch()
            XCTAssertTrue(app.buttons["Nur an mich"].waitForExistence(timeout: 30))
            try await Task.sleep(for: .seconds(3))
            app.buttons["Nur an mich"].tap()
            let rights = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "mit deiner Rolle (Verwalten)")).firstMatch
            for _ in 0..<8 where !rights.exists { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(rights.exists, "the access request names the role in words")
            app.terminate(); app.launch()
            XCTAssertTrue(app.buttons["Nur an mich"].waitForExistence(timeout: 30))
            try await Task.sleep(for: .seconds(3))
            let confirm = app.buttons.matching(identifier: "confirm.confirm").firstMatch
            for _ in 0..<12 where !confirm.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(confirm.isHittable, "deletion request")
            confirm.tap()
            XCTAssertTrue(app.buttons["confirm.run"].waitForExistence(timeout: 10), "second step")
            shoot("app-\(look)-delete-step")
        }
        try await appearance("light")
    }

    /// Loading, failed and empty, each told in the page's own words (finding B9). The answers come from the proxy.
    func testLoadingFailedAndEmptyStates() async throws {
        let env = ProcessInfo.processInfo.environment
        let proxy = try XCTUnwrap(env["TODO_UITEST_DELAY_PROXY"], "run through scripts/ui-tests.sh")
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        var look = "light"
        func rules(_ rules: [String: Any]) async throws {
            var request = URLRequest(url: try XCTUnwrap(URL(string: "\(proxy)/__control")))
            request.httpMethod = "POST"
            request.httpBody = try JSONSerialization.data(withJSONObject: rules)
            _ = try await URLSession.shared.data(for: request)
        }
        func state(_ name: String, _ marker: String, _ set: [String: Any]) async throws {
            try await rules(set)
            app.terminate(); app.launch()
            XCTAssertTrue(app.descendants(matching: .any)[marker].firstMatch.waitForExistence(timeout: 30), name)
            shoot("app-state-\(name)\(look == "dark" ? "-dark" : "")")
        }
        let day = "2026-12-24T08:00:00Z"
        for current in ["light", "dark"] {
        look = current
        let suffix = look == "dark" ? "-dark" : ""
        try await appearance(look)
        try await rules([:])
        try await state("loading", "forMe.loading", ["feed": ["delay": 20], "for-me": ["delay": 20]])
        // The placeholder goes away once the answers are there.
        XCTAssertTrue(app.descendants(matching: .any)["forMe.loading"].firstMatch.waitForNonExistence(timeout: 60), "loading ends")
        shoot("app-state-loading-after\(suffix)")
        try await state("failed", "forMe.retry", ["feed": ["status": 500], "for-me": ["status": 500]])
        // The web app says one thing, the reason in plain words, with the button next to it.
        XCTAssertTrue(app.staticTexts["Etwas ist schiefgelaufen. Bitte versuche es erneut."].exists, "the reason the web app gives")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3), "no alert on top of the card")
        // "Try again" with a working server: the card goes away and the page is back.
        try await rules([:])
        app.buttons["forMe.retry"].firstMatch.tap()
        XCTAssertTrue(app.buttons["forMe.retry"].firstMatch.waitForNonExistence(timeout: 30), "the error card goes away")
        shoot("app-state-failed-after\(suffix)")
        try await state("empty", "forMe.empty", [
            "feed": ["body": ["generatedAt": day, "mode": "all", "needsYou": [Any](), "needsYouTotal": 0, "posts": [Any]()]],
            "for-me": ["body": ["generatedAt": day, "tasks": [Any](), "questions": [Any](), "reviews": [Any](), "truncated": false]],
            "chat-unread": ["body": ["total": 0, "projects": [Any](), "forYou": [Any]()]],
        ])
        // The server answers normally again; pulling the page down, without a restart, brings the content back.
        try await rules([:])
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
        XCTAssertTrue(app.descendants(matching: .any)["forMe.empty"].firstMatch.waitForNonExistence(timeout: 30), "the empty page goes away")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Braucht dich")).firstMatch.waitForExistence(timeout: 30), "the content is back")
        try await Task.sleep(for: .seconds(2))  // the refresh spinner
        shoot("app-state-empty-after\(suffix)")
        }
        try await rules([:])
        try await appearance("light")
    }

    private func assertNothingOffTheSides(_ where_: String) throws {
        let width = app.windows.firstMatch.frame.width
        let snapshot = try app.windows.firstMatch.snapshot()
        var queue: [any XCUIElementSnapshot] = [snapshot]
        var outside: [String] = []
        while let element = queue.popLast() {
            // Images of a post scroll sideways on purpose.
            if element.elementType == .scrollView, element.frame.width <= width, element.frame.height < 260 { continue }
            queue += element.children
            guard element.elementType == .button || element.elementType == .staticText, element.frame.width > 0 else { continue }
            if element.frame.minX < -1 || element.frame.maxX > width + 1 {
                outside.append("\(element.identifier) „\(element.label)“ \(Int(element.frame.minX))–\(Int(element.frame.maxX))")
            }
        }
        XCTAssertTrue(outside.isEmpty, "\(where_), width \(Int(width)): \(outside.prefix(8))")
    }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(look)")))
    }

    private func shoot(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }
}
