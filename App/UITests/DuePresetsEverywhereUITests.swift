import XCTest

/// Card 1EFDA6B6: quick add, the swipe dialog, the context menu and the task window offer the same four due presets,
/// and each choice reaches the server (checked by relaunching on the task). Real app against the real backend.
/// Needs `scripts/ui-tests.sh`; with `TODO_TOUR_OUT=<dir>` it writes one PNG per place, light and dark.
@MainActor
final class DuePresetsEverywhereUITests: XCTestCase {
    private var app: XCUIApplication!
    private let presets = ["Heute", "Morgen", "Wochenende", "Nächste Woche"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["TODO_UITEST_SERVER"] != nil else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
    }

    // One test per look: both in one ran past the 15 minutes a single test may take on a slow Mac.
    func testEveryPlaceOffersTheSamePresetsLight() async throws {
        try await everyPlace("hell", "Steuerunterlagen sortieren")
    }

    func testEveryPlaceOffersTheSamePresetsDark() async throws {
        try await everyPlace("dunkel", "Winterreifen abholen")
    }

    private func everyPlace(_ look: String, _ title: String) async throws {
        try await appearance(dark: look == "dunkel")

        // 1. Quick add
        launch(select: "upcoming")
        tap(app.buttons["quickAddButton"])
        let field = app.textFields["quickAddTitle"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // A slow Mac drops keys typed while the keyboard is still coming up.
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 30)
        field.typeText(title)
        if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
        XCTAssertEqual(field.value as? String, title, "the typed title is in the field")
        assertPresets("quick add")
        tap(app.buttons["Nächste Woche"])
        shot("\(look)-1-schnell-hinzufuegen")
        app.buttons["quickAddSave"].tap()
        XCTAssertTrue(app.buttons["quickAddSave"].waitForNonExistence(timeout: 30))
        arrived(title, days: daysUntil(weekday: 2, includingToday: false), time: "09:00", "\(look)-1-angekommen")

        // 2. Swipe dialog
        launch(select: "upcoming")
        row(title).swipeLeft()
        // On a slow Mac the swipe is sometimes not taken (the list redraws under it): one more try.
        if !app.buttons["Verschieben"].waitForExistence(timeout: 10) { row(title).swipeLeft() }
        tap(app.buttons["Verschieben"])
        XCTAssertTrue(app.buttons["Kein Datum"].waitForExistence(timeout: 30), "dialog is open")
        assertPresets("swipe dialog")
        shot("\(look)-2-wischen-dialog")
        tapTopmost("Morgen")
        settle()
        arrived(title, days: 1, time: "09:00", "\(look)-2-angekommen")

        // 3. Context menu
        launch(select: "upcoming")
        row(title).press(forDuration: 1.2)
        tap(app.buttons["Verschieben"])
        XCTAssertTrue(app.buttons["Kein Datum"].waitForExistence(timeout: 30), "submenu is open")
        assertPresets("context menu")
        shot("\(look)-3-kontextmenue")
        tapTopmost("Wochenende")
        settle()
        let saturday = daysUntil(weekday: 7, includingToday: true)
        arrived(title, days: saturday, time: "09:00", "\(look)-3-angekommen")

        // 4. Task window (the app is still on the task)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", dueText(days: saturday, time: "09:00"))).firstMatch)
        XCTAssertTrue(app.buttons["Kein Datum"].waitForExistence(timeout: 30), "due menu is open")
        assertPresets("task window")
        shot("\(look)-4-aufgabenfenster")
        tapTopmost("Heute")
        settle()
        arrived(title, days: 0, time: "17:00", "\(look)-4-angekommen")
        app.terminate()
        try await appearance(dark: false)
    }

    private func launch(select: String) {
        app?.terminate()
        let env = ProcessInfo.processInfo.environment
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = env["TODO_UITEST_SERVER"]
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = env["TODO_UITEST_TOKEN"]
        app.launchEnvironment["TODO_DEBUG_SELECT"] = select
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        app.launch()
        // `TODO_DEBUG_SELECT` switches the tab only after the first load, which takes long on a slow Mac: a sheet
        // opened before that loses what was typed.
        if ["today", "upcoming"].contains(select) {
            XCTAssertTrue(app.tabBars.buttons.matching(NSPredicate(format: "label == 'Aufgaben' AND isSelected == true"))
                .firstMatch.waitForExistence(timeout: 90), "\(select) is open")
        }
    }

    /// Relaunches on the task, so the due text comes from the server.
    private func arrived(_ title: String, days: Int, time: String, _ name: String) {
        launch(select: "task:\(title)")
        let due = dueText(days: days, time: time)
        let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", due)).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 30), "the task window shows \(due)")
        shot(name)
    }

    /// The row of the task, scrolled clear of the navigation bar and the tab bar.
    private func row(_ title: String) -> XCUIElement {
        let row = app.staticTexts[title].firstMatch
        // Scrolling while the list is still loading pushes the row under the navigation bar, where it still counts
        // as hittable but a swipe on it does nothing.
        _ = row.waitForExistence(timeout: 30)
        let height = app.frame.height
        for _ in 0..<10 {
            guard row.exists else { app.swipeUp(velocity: .slow); continue }
            let y = row.frame.midY
            if row.isHittable && (height * 0.2 ... height * 0.65).contains(y) { break }
            // Drag by the distance that is missing: a whole swipe overshoots and goes back and forth.
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let distance = max(-height * 0.3, min(height * 0.3, height * 0.4 - y))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(title) is listed")
        return row
    }

    private func assertPresets(_ place: String) {
        for preset in presets {
            XCTAssertTrue(app.buttons[preset].firstMatch.waitForExistence(timeout: 5), "\(place) offers \(preset)")
        }
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 30), "\(element) exists")
        element.tap()
    }

    /// Menus and dialogs come after the screen underneath, which may have a button of the same name.
    private func tapTopmost(_ label: String) {
        let match = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last { $0.isHittable }
        XCTAssertNotNil(match, "\(label) can be tapped")
        match?.tap()
    }

    /// Lets the write reach the server before the app is terminated.
    private func settle() { Thread.sleep(forTimeInterval: 3) }

    private func daysUntil(weekday: Int, includingToday: Bool) -> Int {
        let calendar = Calendar.current
        let ahead = (weekday - calendar.component(.weekday, from: Date()) + 7) % 7
        return ahead == 0 && !includingToday ? 7 : ahead
    }

    private func dueText(days: Int, time: String) -> String {
        let date = Calendar.current.date(byAdding: .day, value: days, to: Date())!
        let format = DateFormatter()
        format.locale = Locale(identifier: "de_DE")
        // Like the app: a date in another year carries the year (next week across New Year).
        format.dateFormat = days < 7 ? "EEEE" : Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year) ? "d. MMM" : "d. MMM yyyy"
        let day = days == 0 ? "Heute" : days == 1 ? "Morgen" : format.string(from: date)
        return "\(day) \(time)"
    }

    private func shot(_ name: String) {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        Thread.sleep(forTimeInterval: 1)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }

    private func appearance(dark: Bool) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(dark ? "dark" : "light")")))
    }
}
