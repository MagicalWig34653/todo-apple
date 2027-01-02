import XCTest

/// Card 3694F5FE: on the iPhone tab "Projekte" the own projects must not disappear behind their heading. Real app against the
/// real local backend (`scripts/ui-tests.sh`, standard seeds, project "Sport"); skipped without `TODO_UITEST_SERVER` /
/// `TODO_UITEST_TOKEN` and on iPad (the sidebar keeps its collapsible sections). With `TODO_TOUR_OUT=<dir>` the pictures are
/// also written as `projekte-<look>-<name>.png`; they are attached to the result in any case.
@MainActor
final class ProjectsTabUITests: XCTestCase {
    private var app: XCUIApplication!

    // Synchronous on purpose, and going on after a failure: one run shows every way the section can be lost.
    override func setUpWithError() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_SERVER"] != nil, env["TODO_UITEST_TOKEN"] != nil else { throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set") }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "the tab exists on iPhone only")
    }

    override func tearDownWithError() throws { app?.terminate() }

    func testOwnProjectsStayVisible() throws {
        for look in ["hell", "dunkel"] {
            launch(look)
            XCTAssertTrue(own.waitForExistence(timeout: 15), "\(look): open on first sight")
            shot(look, "1-offen")

            heading.tap()
            XCTAssertFalse(form.waitForExistence(timeout: 2), "\(look): the heading is not a button for a new project")
            closeForm()
            XCTAssertTrue(stays(), "\(look): visible after a tap on the heading")
            shot(look, "2-nach-tipp-ueberschrift")

            switchTabs()
            XCTAssertTrue(stays(), "\(look): visible after switching tabs")

            // Where the system put the disclosure chevron: the trailing end of the heading row. Without the chevron the plus
            // button reaches there, so the new project form may open; the projects have to stay either way.
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.windows.firstMatch.frame.width - 36, dy: heading.frame.midY)).tap()
            _ = form.waitForExistence(timeout: 2)
            shot(look, "3-nach-tipp-rand")
            closeForm()
            XCTAssertTrue(stays(), "\(look): visible after a tap at the end of the heading row")

            // A second tap on the heading: whatever the first one did can be taken back.
            heading.tap()
            closeForm()
            XCTAssertTrue(stays(), "\(look): visible after a second tap on the heading")
            switchTabs()

            app.terminate()
            launch(look)
            XCTAssertTrue(own.waitForExistence(timeout: 15), "\(look): visible after a restart")
            shot(look, "4-nach-neustart")

            app.buttons["Projekt hinzufügen"].firstMatch.tap()
            XCTAssertTrue(form.waitForExistence(timeout: 10), "\(look): plus opens the new project form")
            closeForm()
            XCTAssertTrue(stays(), "\(look): visible after the plus button")
            app.terminate()
        }
    }

    /// The iPhone page is not a list (rows are buttons); the iPad sidebar has cells.
    private var own: XCUIElement {
        let sport = NSPredicate(format: "label == 'Sport'")
        return UIDevice.current.userInterfaceIdiom == .pad ? app.cells.containing(sport).firstMatch : app.buttons.matching(sport).firstMatch
    }
    private var form: XCUIElement { app.navigationBars["Neues Projekt"] }

    private func closeForm() {
        guard form.exists else { return }
        form.buttons["Abbrechen"].tap()
        _ = form.waitForNonExistence(timeout: 5)
    }

    private func switchTabs() {
        app.tabBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Projekte"].tap()
    }

    private var heading: XCUIElement { app.staticTexts["Meine Projekte"].firstMatch }

    /// Still there once any collapse animation is over.
    private func stays() -> Bool {
        Thread.sleep(forTimeInterval: 2)
        return own.exists && own.isHittable
    }

    private func launch(_ look: String) {
        let env = ProcessInfo.processInfo.environment
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = env["TODO_UITEST_SERVER"]
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = env["TODO_UITEST_TOKEN"]
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        if !heading.waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(heading.waitForExistence(timeout: 30), "the tab Projekte is shown")
    }

    private func shot(_ look: String, _ name: String) {
        let full = "projekte-\(look)-\(name)"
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
