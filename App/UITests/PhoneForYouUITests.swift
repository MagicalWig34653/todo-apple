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
            for page in 1...5 {
                shoot("app-\(dark ? "dark" : "light")-\(page)")
                app.swipeUp(velocity: .slow)
                try await Task.sleep(for: .seconds(1))
            }
        }
        try await appearance("light")
        let more = app.buttons["moreViews.now"]
        for _ in 0..<12 where !more.isHittable { app.swipeDown() }
        for _ in 0..<20 where !more.isHittable { app.swipeUp() }
        XCTAssertTrue(more.isHittable, "Weitere Ansichten")
        more.tap()
        XCTAssertTrue(app.navigationBars["Jetzt"].waitForExistence(timeout: 15) || app.staticTexts["Jetzt"].exists)
    }

    /// Nothing on the page is wider than the screen with the largest accessibility text (acceptance finding B1).
    func testLargestTextStaysOnScreen() async throws {
        try await appearance("light")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        XCTAssertTrue(app.buttons["Ganzes Team"].waitForExistence(timeout: 30), "segments")
        app.buttons["Ganzes Team"].tap()
        try await Task.sleep(for: .seconds(3))
        for page in 1...6 {
            try assertNothingOffTheSides("page \(page)")
            shoot("app-large-\(page)")
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(1))
        }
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
        for _ in 0..<12 where !send.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(send.isHittable && send.isEnabled, "send key of the review is live")
        send.tap()
        XCTAssertTrue(app.staticTexts["review.noteRequired"].waitForExistence(timeout: 5), "says what is missing")
        for _ in 0..<12 where !field.isHittable { app.swipeDown(velocity: .slow) }
        field.tap()
        field.typeText("Erst beides skizzieren")
        app.buttons["question.send"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Startseite zuerst auf Mobil"))
            .element(boundBy: 0).waitForNonExistence(timeout: 20), "the answered question leaves the list")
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
