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
