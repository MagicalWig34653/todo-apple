import XCTest

/// Card 90421CDE: on the iPhone "Aufgaben", "Suche" and "Neue Aufgabe" work and read like the phone view of the web app.
/// Runs against the local backend of `scripts/ui-tests.sh` with the extra data of `scripts/seed-tasks-search.py`
/// (`TODO_UITEST_SEED_CMD="python3 -I scripts/seed-tasks-search.py"`). Pictures in light, dark and with the largest
/// text go to `TODO_TOUR_OUT`.
@MainActor
final class PhoneTasksSearchUITests: XCTestCase {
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

    /// Filter the tasks by segment, create one with "+", find it again with the search.
    func testSegmentsCreateAndSearch() async throws {
        try await appearance("light")
        app.launch()
        openTab("Aufgaben")
        let sections = app.otherElements["planSection"]
        XCTAssertTrue(sections.waitForExistence(timeout: 20), "segments")
        XCTAssertFalse(app.navigationBars["Aufgaben"].exists, "the page brings its own head")
        sections.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Eingang'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Offene Aufgaben ohne Fälligkeit aus allen Projekten."].waitForExistence(timeout: 10))
        XCTAssertTrue(scrolled(text("Regenrinne planen")), "a task without date")
        XCTAssertTrue(scrolled(sections, up: true))
        sections.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Heute'")).firstMatch.tap()
        XCTAssertTrue(scrolled(text("Holzschutz kaufen")), "due today")
        XCTAssertTrue(scrolled(app.buttons["quickAddButton"], up: true), "\"+\" in the head")

        let title = "Dachlatten zählen \(Int(Date().timeIntervalSince1970) % 100_000)"
        app.buttons["quickAddButton"].tap()
        let field = app.textFields["quickAddTitle"].exists ? app.textFields["quickAddTitle"] : app.textViews["quickAddTitle"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the new task form")
        field.typeText(title)
        // The fields below the keyboard are reachable and belong to the new task.
        let priority = app.buttons["create.priority"]
        dragUp(until: priority)
        priority.tap()
        app.buttons["Hoch"].firstMatch.tap()
        shoot("segments-filled")
        app.buttons["quickAddSave"].tap()
        XCTAssertTrue(app.buttons["quickAddSave"].waitForNonExistence(timeout: 10), "form closed")
        let listed = scrolled(text(title))
        shoot("segments-saved")
        if !listed {
            XCTAssertTrue(scrolled(sections, up: true))
            sections.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Eingang'")).firstMatch.tap()
            _ = scrolled(text(title))
            shoot("segments-inbox")
        }
        XCTAssertTrue(listed, "due today, because the form was opened on Heute")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS 'Hoch'", title)).firstMatch.exists, "with its priority")

        openTab("Suche")
        let search = app.textFields["search.field"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Dachlatten\n")
        XCTAssertTrue(text(title).waitForExistence(timeout: 20), "the new task is found")
        search.doubleTap()
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "gibtesnicht\n")
        XCTAssertTrue(app.staticTexts["Keine Treffer."].waitForExistence(timeout: 20), "empty result says so")
    }

    /// A saved filter runs with a tap; a label is created and removed again.
    func testSavedFilterAndLabels() async throws {
        try await appearance("light")
        app.launch()
        openTab("Suche")
        let filter = app.buttons["Einkaufsliste"]
        XCTAssertTrue(scrolled(filter), "saved filter")
        filter.tap()
        XCTAssertTrue(scrolled(text("Holzschutz kaufen"), up: true), "hit of the filter")
        let name = "Probe \(Int(Date().timeIntervalSince1970) % 100_000)"
        let field = app.textFields["search.newLabel"]
        XCTAssertTrue(scrolled(field))
        field.tap()
        field.typeText(name + "\n")
        let chip = app.buttons[name]
        XCTAssertTrue(scrolled(chip), "new label listed")
        XCTAssertTrue(scrolled(app.buttons["Label \(name) entfernen"]))
        app.buttons["Label \(name) entfernen"].tap()
        app.buttons["Löschen"].firstMatch.tap()
        XCTAssertTrue(chip.waitForNonExistence(timeout: 10), "label removed")
    }

    func testPicturesLight() async throws { try await pictures("light", large: false) }
    func testPicturesDark() async throws { try await pictures("dark", large: false) }
    func testPicturesLargeText() async throws { try await pictures("light", large: true) }

    private func pictures(_ look: String, large: Bool) async throws {
        try await appearance(look)
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let suffix = large ? "large" : look
        openTab("Aufgaben")
        let sections = app.otherElements["planSection"]
        XCTAssertTrue(sections.waitForExistence(timeout: 30))
        try await Task.sleep(for: .seconds(3))
        for (segment, name) in [("Heute", "today"), ("Eingang", "inbox"), ("Anstehend", "upcoming"), ("Als Nächstes", "upnext")] {
            let key = sections.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", segment)).firstMatch
            XCTAssertTrue(scrolled(key, up: true), segment)
            key.tap()
            try await Task.sleep(for: .seconds(2))
            shoot("app-\(suffix)-\(name)")
            if large || name == "today" { try assertNothingOffTheSides(name) }
        }
        openTab("Suche")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 10))
        try await Task.sleep(for: .seconds(2))
        shoot("app-\(suffix)-search")
        try assertNothingOffTheSides("search")
        app.textFields["search.field"].tap()
        app.textFields["search.field"].typeText("Holz\n")
        try await Task.sleep(for: .seconds(2))
        shoot("app-\(suffix)-search-hits")
        app.buttons["quickAddButton"].exists ? app.buttons["quickAddButton"].tap() : openTab("Aufgaben")
        if !app.buttons["quickAddSave"].waitForExistence(timeout: 3) {
            XCTAssertTrue(scrolled(app.buttons["quickAddButton"], up: true))
            app.buttons["quickAddButton"].tap()
        }
        XCTAssertTrue(app.buttons["quickAddSave"].waitForExistence(timeout: 10))
        try await Task.sleep(for: .seconds(2))
        shoot("app-\(suffix)-create")
        try assertNothingOffTheSides("create")
        dragUp(until: app.buttons["create.priority"])
        try await Task.sleep(for: .seconds(1))
        shoot("app-\(suffix)-create-2")
        try assertNothingOffTheSides("create-2")
    }

    // MARK: Helpers

    private func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        // The bar folds away while scrolled down; scrolling back up brings every tab back. A list that is at its top
        // already cannot scroll, so then the folded bar is opened with a tap, as a person would.
        for _ in 0..<3 where !tab.waitForExistence(timeout: 2) { app.swipeDown() }
        if !tab.exists { app.tabBars.buttons.firstMatch.tap() }
        XCTAssertTrue(tab.waitForExistence(timeout: 30), name)
        tab.tap()
    }

    private func text(_ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func scrolled(_ element: XCUIElement, up: Bool = false) -> Bool {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<10 where !(element.exists && element.isHittable) { up ? app.swipeDown() : app.swipeUp() }
        return element.exists && element.isHittable
    }

    /// A short drag above the keyboard; `swipeUp` starts on the keyboard or the footer and moves nothing.
    private func dragUp(until element: XCUIElement) {
        let screen = app.windows.firstMatch
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) reachable")
    }

    private func assertNothingOffTheSides(_ where_: String) throws {
        let width = app.windows.firstMatch.frame.width
        var queue: [any XCUIElementSnapshot] = [try app.windows.firstMatch.snapshot()]
        var outside: [String] = []
        while let element = queue.popLast() {
            queue += element.children
            guard element.elementType == .button || element.elementType == .staticText, element.frame.width > 0 else { continue }
            if element.frame.minX < -1 || element.frame.maxX > width + 1 {
                outside.append("„\(element.label)“ \(Int(element.frame.minX))–\(Int(element.frame.maxX))")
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
