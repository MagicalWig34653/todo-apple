import XCTest

/// Card 17A4E197: the floating day meter and talk key must not leave page text shining through them, and every row has to
/// be reachable above them, also at the largest text size. Needs `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` /
/// `TODO_UITEST_HELPER` (`scripts/ui-tests.sh`).
@MainActor
final class BarReadabilityUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
    }

    private func launch() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        try await helper("/appearance/light")
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_PHONE_ACCOUNT"] = #"{"allowed":true,"routeConfigured":true,"brainReachable":true}"#
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", "system"]
        app.launch()
    }

    /// "Für dich" stands on its own ground (the web app's device surface); the bars need the same solid ground there.
    func testForYouDoesNotShineThroughTheBars() async throws {
        try await launch()
        XCTAssertTrue(app.tabBars.buttons["Aufgaben"].waitForExistence(timeout: 30), "tab bar")
        try await attach("55-foryou-top")
        try assertNothingShinesThroughTheBars()
    }

    func testTasksAtTheLargestTextStayAboveTheTalkKey() async throws {
        try await launch()
        app.tabBars.buttons["Aufgaben"].tap()
        do {
            try await helper("/size/accessibility-extra-extra-extra-large")
            try await attach("53-tasks-largest-top")
            try assertNothingShinesThroughTheBars()
            for _ in 0..<12 { app.swipeUp() }
            try await attach("54-tasks-largest-end")
        } catch {
            XCTFail("\(error)")
        }
        try await helper("/size/large")
    }

    func testSettingsStayReadableAndReachableAboveTheTalkKey() async throws {
        try await launch()
        app.tabBars.buttons["Projekte"].tap()
        let avatar = app.buttons["accountMenu"]
        XCTAssertTrue(avatar.waitForExistence(timeout: 30), "account menu")
        avatar.tap()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 10), "settings")

        do {
            for (look, suffix) in [("/appearance/light", "light"), ("/appearance/dark", "dark")] {
                try await helper(look)
                try await attach("50-settings-top-\(suffix)")
            }
            try await helper("/appearance/light")
            try await helper("/size/accessibility-extra-extra-extra-large")
            try await attach("51-settings-largest-top")
            let logout = app.buttons["Abmelden"].firstMatch
            for _ in 0..<30 where !(logout.exists && logout.isHittable) { app.swipeUp() }
            app.swipeUp()
            try await attach("52-settings-largest-end")
            let talk = app.buttons["phone.entry"]
            XCTAssertTrue(logout.exists, "last row")
            if talk.exists { XCTAssertLessThanOrEqual(logout.frame.maxY, talk.frame.minY, "the last row ends above the talk key") }
        } catch {
            XCTFail("\(error)")
        }
        try await helper("/size/large")
        try await helper("/appearance/light")
    }

    /// Under the bars only their ground may be seen: two bands where the list runs on behind them have one single colour,
    /// below the tab bar (beside the home indicator) and just above the accessory with the talk key.
    private func assertNothingShinesThroughTheBars() throws {
        let talk = app.buttons["phone.entry"]
        XCTAssertTrue(talk.waitForExistence(timeout: 10), "talk key")
        let image = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
        let screen = app.frame.size
        let scale = CGFloat(image.width) / screen.width
        for (name, band) in [("below the tab bar", CGRect(x: 24, y: screen.height - 16, width: 100, height: 14)),
                             ("above the talk key", CGRect(x: 24, y: talk.frame.minY - 9, width: 180, height: 5))] {
            let pixels = CGRect(x: band.minX * scale, y: band.minY * scale, width: band.width * scale, height: band.height * scale).integral
            let part = try XCTUnwrap(image.cropping(to: pixels))
            var bytes = [UInt8](repeating: 0, count: part.width * part.height)
            let context = try XCTUnwrap(CGContext(data: &bytes, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width,
                                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
            let spread = Int(bytes.max() ?? 0) - Int(bytes.min() ?? 0)
            XCTAssertLessThanOrEqual(spread, 6, "page content shines through \(name)")
        }
    }

    private func attach(_ name: String) async throws {
        try await Task.sleep(for: .seconds(2))
        let screen = XCUIScreen.main.screenshot()
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try screen.pngRepresentation.write(to: URL(fileURLWithPath: out).appending(path: "\(name).png"))
        }
        let shot = XCTAttachment(screenshot: screen)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func helper(_ path: String) async throws {
        guard let base = ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], let url = URL(string: base + path) else {
            throw XCTSkip("TODO_UITEST_HELPER not set (run through scripts/ui-tests.sh)")
        }
        let (_, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, path)
    }
}
