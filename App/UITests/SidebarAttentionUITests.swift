import XCTest

/// Card 652BCAD4: project rows (iPhone tab "Projekte", iPad sidebar) mark open questions and reviews, blocking ones
/// separately; the mark follows an answer. Real app against the real backend, fresh seed per look:
/// `TODO_UITEST_SEEDS=SIDEBAR scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/SidebarAttentionUITests/testLight`
/// (then `testDark`). With `TODO_TOUR_OUT=<dir>` the pictures are written as `markierung-<device>-<look>-<name>.png`.
@MainActor
final class SidebarAttentionUITests: XCTestCase {
    private var app: XCUIApplication!
    private var look = "hell"
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_SERVER"] != nil, env["TODO_UITEST_TOKEN"] != nil else { throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set") }
    }

    override func tearDown() async throws {
        if let run = testRun, run.totalFailureCount > 0, app != nil { shot("fehler") }
        app?.terminate()
    }

    func testLight() throws { try run("hell") }
    func testDark() throws { try run("dunkel") }

    private func run(_ look: String) throws {
        self.look = look
        launch()
        expect("Gartenhaus", contains: "3 offen, davon 1 blockierend")
        expect("Website-Relaunch", contains: "Fragen und Reviews für dich: 1 offen")
        expect("Umzug", contains: "Fragen und Reviews für dich: 1 offen") // sum of the collapsed sub-project
        reveal("Sport")
        XCTAssertTrue(row("Sport").exists, "Sport is listed")
        XCTAssertFalse(value("Sport").contains("Fragen und Reviews"), "nothing open, no mark")
        shot("1-offen")

        answer("Beton")
        showProjects()
        expect("Gartenhaus", contains: "Fragen und Reviews für dich: 2 offen")
        XCTAssertFalse(value("Gartenhaus").contains("blockierend"), "the blocking question is answered")
        shot("2-blockierende-beantwortet")

        answer("Ja, mobil zuerst")
        showProjects()
        let gone = NSPredicate { [unowned self] _, _ in MainActor.assumeIsolated { !self.value("Website-Relaunch").contains("Fragen und Reviews") } }
        reveal("Website-Relaunch")
        XCTAssertTrue(row("Website-Relaunch").exists, "the row is still there")
        wait(for: [expectation(for: gone, evaluatedWith: nil)], timeout: 20)
        shot("3-markierung-weg")
    }

    private func row(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value != ''", name)).firstMatch
    }
    private func value(_ name: String) -> String { row(name).exists ? (row(name).value as? String ?? "") : "" }

    /// The iPad sidebar has more above the projects than fits: rows below the edge exist only once scrolled to.
    private func reveal(_ name: String) {
        guard pad else { return }
        let sidebar = app.collectionViews.containing(NSPredicate(format: "label == 'Für dich'")).firstMatch
        for _ in 0..<4 where !(row(name).exists && row(name).isHittable) { sidebar.swipeUp(velocity: .slow) }
    }

    private func expect(_ name: String, contains text: String) {
        reveal(name)
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value CONTAINS %@", name, text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 20), "\(name): '\(text)', is '\(value(name))'")
    }

    /// Answers one open question with its option button on "Für dich".
    private func answer(_ option: String) {
        if pad {
            let feed = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Für dich'")).firstMatch
            let sidebar = app.collectionViews.firstMatch
            for _ in 0..<4 where !(feed.exists && feed.isHittable) { sidebar.swipeDown() }
            feed.tap()
        }
        else { app.tabBars.buttons["Für dich"].tap() }
        let button = app.buttons[option].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), "option \(option)")
        for _ in 0..<8 where !button.isHittable { app.swipeUp() }
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 20), "answered")
    }

    private func showProjects() {
        if !pad { app.tabBars.buttons["Projekte"].tap() }
    }

    private func launch() {
        let env = ProcessInfo.processInfo.environment
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = env["TODO_UITEST_SERVER"]
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = env["TODO_UITEST_TOKEN"]
        if !pad { app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects" }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if pad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        // On iPad the project rows may be below the edge: wait for the sidebar itself.
        let ready = pad ? app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Für dich'")).firstMatch : row("Gartenhaus")
        if !ready.waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(ready.waitForExistence(timeout: 30), "project list is shown")
    }

    private func shot(_ name: String) {
        let full = "markierung-\(pad ? "ipad" : "iphone")-\(look)-\(name)"
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = full
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? picture.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(full).png"))
    }
}
