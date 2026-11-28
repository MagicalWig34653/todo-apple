import XCTest

/// Card A8BCD1F3 (TestFlight feedback): switching tabs while a screen loads showed "Der Server ist nicht erreichbar",
/// because SwiftUI cancels the screen's `.task`. Real app against the local backend behind `scripts/selection-proxy.py`,
/// which holds the answers so the switch happens while the request is on the way. Needs `TODO_UITEST_TOKEN` and
/// `TODO_UITEST_DELAY_PROXY` (set by `scripts/ui-tests.sh`); `TODO_TOUR_OUT` writes the screenshots.
final class TabSwitchUITests: XCTestCase {
    private var token = "", proxy = "", out: String?

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("TODO_UITEST_TOKEN / _DELAY_PROXY not set (run through scripts/ui-tests.sh)")
        }
        self.token = token; self.proxy = proxy; out = env["TODO_TOUR_OUT"]
        try control([:])
    }

    override func tearDown() {
        if !proxy.isEmpty { try? control([:]) }
    }

    func testSwitchingTabsWhileLoadingShowsNoNetworkAlert() throws { try switchTabs(look: "hell") }

    func testSwitchingTabsWhileLoadingShowsNoNetworkAlertInDarkMode() throws { try switchTabs(look: "dunkel") }

    private func switchTabs(look: String) throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "today"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
                               "-appearance.colorScheme", look == "dunkel" ? "dark" : "light"]
        app.launch()
        let tab = { (name: String) in app.tabBars.buttons[name] }
        XCTAssertTrue(tab("Für dich").waitForExistence(timeout: 30), "signed in, tab bar")

        // "Für dich": the feed has never been loaded, its request is held while the person moves on.
        try control(["feed": ["delay": 8]])
        shot(app, "1-feed-vorher-\(look)")
        tab("Für dich").tap()
        Thread.sleep(forTimeInterval: 2)
        shot(app, "2-feed-waehrend-\(look)")
        tab("Projekte").tap()
        expectNoAlert(app, "after leaving Für dich", picture: "x-feed-verlassen-\(look)")
        tab("Für dich").tap()
        expectNoAlert(app, "back on Für dich", picture: "x-feed-zurueck-\(look)")
        try control([:])
        Thread.sleep(forTimeInterval: 10)
        expectNoAlert(app, "Für dich after the answer", picture: "x-feed-geladen-\(look)")
        shot(app, "3-feed-nachher-\(look)")

        // The Steuerzentrale, pushed from "Für dich", the same way.
        try control(["command-center": ["delay": 8]])
        let overview = app.buttons["forYou.commandCenter"]
        XCTAssertTrue(overview.waitForExistence(timeout: 20), "agent overview")
        shot(app, "4-zentrale-vorher-\(look)")
        overview.tap()
        Thread.sleep(forTimeInterval: 2)
        shot(app, "5-zentrale-waehrend-\(look)")
        tab("Planen").tap()
        expectNoAlert(app, "after leaving the Steuerzentrale", picture: "x-zentrale-verlassen-\(look)")
        tab("Für dich").tap()
        expectNoAlert(app, "back on the Steuerzentrale", picture: "x-zentrale-zurueck-\(look)")
        try control([:])
        Thread.sleep(forTimeInterval: 10)
        expectNoAlert(app, "Steuerzentrale after the answer", picture: "x-zentrale-geladen-\(look)")
        shot(app, "6-zentrale-nachher-\(look)")
    }

    private func expectNoAlert(_ app: XCUIApplication, _ moment: String, picture: String) {
        let appeared = app.alerts.firstMatch.waitForExistence(timeout: 3)
        if appeared { shot(app, "fehler-\(picture)") }
        XCTAssertFalse(appeared, "\(moment): alert \(appeared ? app.alerts.firstMatch.label : "")")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out {
            try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }

    private func control(_ rules: [String: Any]) throws {
        var request = URLRequest(url: URL(string: proxy + "/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        let done = expectation(description: "proxy rules")
        URLSession.shared.dataTask(with: request) { _, response, _ in
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 15)
    }
}
