import XCTest

/// Card C7C51871: no hang over 100 ms at start, tab switch, card opening and scrolling, with a list of 1,500 cards. The app
/// records the hangs itself (`HangMonitor`); this walks the steps. Run with `TODO_UITEST_LOAD=1 TODO_SEED_LONG=1
/// TEST_RUNNER_TODO_UITEST_HANGS=1 TEST_RUNNER_TODO_TOUR_OUT=<dir> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/HangUITests`.
/// It reports; it does not fail on a number, because a shared simulator host stalls on its own (the CPU column tells).
final class HangUITests: XCTestCase {
    private var app = XCUIApplication()
    private var file = ""

    func testStartTabsCardAndScrolling() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_HANGS"] == "1", let token = env["TODO_UITEST_TOKEN"], let server = env["TODO_UITEST_SERVER"] else {
            throw XCTSkip("needs TODO_UITEST_HANGS=1 (run through scripts/ui-tests.sh)")
        }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        file = NSTemporaryDirectory() + "hangs-\(UUID().uuidString).txt"
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "1"]
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token

        // First launch fills the device (full sync); the measured one is the start of an installed app.
        app.launch()
        XCTAssertTrue(tab("Für dich").waitForExistence(timeout: 120))
        Thread.sleep(forTimeInterval: 30)
        app.terminate()
        app.launchEnvironment["TODO_DEBUG_KEEP_CACHE"] = "1"
        app.launchEnvironment["TODO_DEBUG_HANG_FILE"] = file
        app.launch()
        XCTAssertTrue(tab("Für dich").waitForExistence(timeout: 120))
        Thread.sleep(forTimeInterval: 8)

        step("tabs")
        for _ in 0..<3 {
            for name in ["Aufgaben", "Projekte", "Für dich"] { tab(name).tap(); Thread.sleep(forTimeInterval: 1.5) }
        }

        step("open list")
        tab("Projekte").tap()
        let project = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Langliste")).firstMatch
        for _ in 0..<20 where !(project.exists && project.isHittable) { app.swipeUp() }
        project.tap()
        let card = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Posten ")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 4)

        step("scroll")
        for _ in 0..<12 { app.swipeUp(velocity: .fast) }
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }

        step("open card")
        for _ in 0..<3 {
            let rows = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Posten "))
            let row = (0..<rows.count).lazy.map { rows.element(boundBy: $0) }.first { $0.isHittable }
            try XCTUnwrap(row, "a card on screen").tap()
            XCTAssertTrue(app.textFields["task.title"].firstMatch.waitForExistence(timeout: 30))
            Thread.sleep(forTimeInterval: 3)
            app.buttons["Fertig"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 2)
        }

        step("idle")  // the sync every 30 s publishes all lists again
        Thread.sleep(forTimeInterval: 65)

        let report = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
        print("hangs (step|wall ms|main thread CPU ms):\n\(report)")
        if let out = env["TODO_TOUR_OUT"], !out.isEmpty { try report.write(toFile: out + "/hangs.txt", atomically: true, encoding: .utf8) }
    }

    private func step(_ name: String) { try? name.write(toFile: file + ".step", atomically: true, encoding: .utf8) }

    /// The tab bar shrinks while scrolling down; a swipe back brings all tabs.
    private func tab(_ name: String) -> XCUIElement {
        let button = app.tabBars.buttons[name]
        for _ in 0..<6 where app.tabBars.firstMatch.exists && !button.exists { app.swipeDown() }
        return button
    }
}
