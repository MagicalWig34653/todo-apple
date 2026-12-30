import UIKit
import XCTest

/// Card 0D43EA32: "Übersicht" and "Jetzt" on the iPhone read like the phone view of the web app. Needs the seed of
/// scripts/seed-dashboard.py (TODO_UITEST_DASHBOARD=1).
@MainActor
final class PhoneStartUITests: XCTestCase {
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

    func testStartReadsLikeThePhoneViewOfTheWebApp() async throws {
        for dark in [false, true] {
            try await appearance(dark ? "dark" : "light")
            openStart()
            XCTAssertEqual(app.tabBars.buttons.allElementsBoundByIndex.map(\.label), ["Übersicht", "Für dich", "Aufgaben", "Projekte", "Suche"], "Apple's bar stays")
            XCTAssertTrue(app.descendants(matching: .any)["start.widget.openTasks"].firstMatch.waitForExistence(timeout: 30), "widgets")
            XCTAssertTrue(app.staticTexts["start.summary"].label.contains("überfällig"), "summary of the web app")
            try await Task.sleep(for: .seconds(3))
            let rawKey = NSPredicate(format: "label CONTAINS 'activity.'")
            XCTAssertFalse(app.staticTexts.matching(rawKey).firstMatch.exists, "no raw string keys on the page")
            tour("start-\(dark ? "dark" : "light")")
            app.terminate()
        }
        try await appearance("light")
    }

    func testCustomizeHidesAWidgetAndResetBringsItBack() async throws {
        try await appearance("light")
        openStart()
        let customize = app.buttons["start.customize"]
        XCTAssertTrue(customize.waitForExistence(timeout: 30))
        customize.tap()
        let toggle = app.buttons["start.toggle.openTasks"]
        for _ in 0..<6 where !toggle.isHittable { app.swipeUp(velocity: .slow) }
        toggle.tap()
        shoot("start-light-customize")
        for _ in 0..<6 where !customize.isHittable { app.swipeDown() }
        customize.tap()
        XCTAssertFalse(app.descendants(matching: .any)["start.widget.openTasks"].firstMatch.exists, "hidden widgets leave the page")
        // Saved for the account: a fresh launch shows the same.
        app.terminate()
        openStart()
        XCTAssertTrue(app.descendants(matching: .any)["start.widget.projects"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(app.descendants(matching: .any)["start.widget.openTasks"].firstMatch.exists, "still hidden")
        app.buttons["start.customize"].tap()
        app.buttons["start.reset"].tap()
        app.buttons["start.customize"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["start.widget.openTasks"].firstMatch.waitForExistence(timeout: 10), "reset brings it back")
    }

    func testNowReadsLikeThePhoneViewOfTheWebApp() async throws {
        for dark in [false, true] {
            try await appearance(dark ? "dark" : "light")
            app.launch()
            openNow()
            try await Task.sleep(for: .seconds(3))
            tour("now-\(dark ? "dark" : "light")")
            app.terminate()
        }
        try await appearance("light")
    }

    /// Nothing on either page is wider than the screen with the largest accessibility text.
    func testLargestTextStaysOnScreen() async throws {
        try await appearance("light")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        openStart()
        XCTAssertTrue(app.descendants(matching: .any)["start.widget.openTasks"].firstMatch.waitForExistence(timeout: 30))
        try await Task.sleep(for: .seconds(3))
        for page in 1...5 {
            try assertNothingOffTheSides("start page \(page)")
            shoot("start-large-\(page)")
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(1))
        }
        openNow()
        try await Task.sleep(for: .seconds(3))
        for page in 1...4 {
            try assertNothingOffTheSides("now page \(page)")
            shoot("now-large-\(page)")
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(1))
        }
    }

    /// Both pages say that they are loading and that loading failed, and "Erneut versuchen" brings the content. The
    /// requests are held and failed by `scripts/selection-proxy.py`.
    func testLoadingAndFailureSayWhatHappens() async throws {
        let proxy = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"], "run through scripts/ui-tests.sh")
        try await appearance("light")
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        addTeardownBlock { try? await Self.control(proxy, [:]) }

        try await Self.control(proxy, ["command-center": ["hold": true]])
        app.launch()
        let start = app.tabBars.buttons["Übersicht"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "signed in")
        shoot("state-start-1-before")
        start.tap()
        let loading = app.descendants(matching: .any)["start.widget.loading"].firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 20), "loading is visible")
        shoot("state-start-2-loading")
        try await Self.control(proxy, ["command-center": ["status": 500]])
        let retry = app.buttons["start.widget.retry"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 30), "a failed load offers another try")
        XCTAssertTrue(app.staticTexts["start.widget.failed"].firstMatch.exists, "and says so")
        shoot("state-start-3-failed")
        try await Self.control(proxy, [:])
        retry.tap()
        XCTAssertTrue(retry.waitForNonExistence(timeout: 30), "the content is back")
        XCTAssertFalse(loading.exists)
        shoot("state-start-4-after")

        try await Self.control(proxy, ["overview-now": ["hold": true]])
        openNow()
        let spinner = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Wird geladen …")).firstMatch
        XCTAssertTrue(spinner.waitForExistence(timeout: 20), "loading is visible")
        shoot("state-now-2-loading")
        try await Self.control(proxy, ["overview-now": ["status": 500]])
        let again = app.buttons["Erneut versuchen"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 30), "a failed load offers another try")
        shoot("state-now-3-failed")
        try await Self.control(proxy, [:])
        again.tap()
        XCTAssertTrue(again.waitForNonExistence(timeout: 30), "the content is back")
        XCTAssertTrue(app.descendants(matching: .any)["now.screen"].firstMatch.exists)
        shoot("state-now-4-after")
    }

    private static func control(_ proxy: String, _ rules: [String: Any]) async throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: proxy + "/__control")))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        _ = try await URLSession.shared.data(for: request)
    }

    private func openStart() {
        app.terminate()
        app.launch()
        let tab = app.tabBars.buttons["Übersicht"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "signed in")
        tab.tap()
        XCTAssertTrue(app.staticTexts["start.greeting"].waitForExistence(timeout: 20))
    }

    /// The web app's phone bar has no place for "Jetzt": it is linked at the end of "Für dich".
    private func openNow() {
        // A fresh start: the bar folds away while scrolling and does not come back reliably at huge text.
        app.terminate()
        app.launch()
        let tab = app.tabBars.buttons["Für dich"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "signed in")
        tab.tap()
        let row = app.buttons["moreViews.now"]
        for _ in 0..<20 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.isHittable, "Weitere Ansichten")
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["now.screen"].firstMatch.waitForExistence(timeout: 20))
    }

    private func tour(_ name: String) {
        for page in 1...9 {
            shoot("app-\(name)-\(page)")
            app.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 1)
        }
    }

    private func assertNothingOffTheSides(_ where_: String) throws {
        let width = app.windows.firstMatch.frame.width
        var queue: [any XCUIElementSnapshot] = [try app.windows.firstMatch.snapshot()]
        var outside: [String] = []
        while let element = queue.popLast() {
            queue += element.children
            guard element.elementType == .button || element.elementType == .staticText, element.frame.width > 0 else { continue }
            if element.frame.minX < -1 || element.frame.maxX > width + 1 {
                outside.append("\(element.identifier) „\(element.label)“ \(Int(element.frame.minX))–\(Int(element.frame.maxX))")
            }
        }
        XCTAssertEqual(outside, [], where_)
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
