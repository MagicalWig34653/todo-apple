import XCTest

/// Card C7C51871: no hang over 100 ms at start, tab switch, card opening and scrolling, with a list of 1,500 cards. The app
/// records the hangs and walks the steps itself (`HangMonitor`); this only launches it. Run with `TODO_UITEST_LOAD=1 TODO_SEED_LONG=1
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
        XCTAssertTrue(app.tabBars.buttons["Für dich"].waitForExistence(timeout: 120))
        Thread.sleep(forTimeInterval: 30)
        app.terminate()
        app.launchEnvironment["TODO_DEBUG_KEEP_CACHE"] = "1"
        app.launchEnvironment["TODO_DEBUG_HANG_FILE"] = file
        app.launchEnvironment["TODO_DEBUG_HANG_WALK"] = "1"
        app.launch()
        // No element queries from here on: they would make the app build its accessibility tree, a hang of its own.
        var report = ""
        for _ in 0..<150 where !report.contains("done") {
            Thread.sleep(forTimeInterval: 2)
            report = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
            if report.contains("error:") { break }
        }
        print("hangs (step|wall ms|main thread CPU ms):\n\(report)")
        if let out = env["TODO_TOUR_OUT"], !out.isEmpty { try report.write(toFile: out + "/hangs.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(report.contains("done"), "the walk did not finish")
    }
}
