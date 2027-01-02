import XCTest

/// Quick-add preview (card 8DB7E4F8): while typing, the sheet shows what it understood (due date, repetition) and the
/// lines vanish again when the text is removed. Real app against the real backend; nothing is saved.
/// Needs `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` like `TodoUITests` (skipped without). With `TODO_TOUR_OUT=<dir>` it also
/// writes PNGs before / while / after typing. The look (`TODO_TOUR_LOOK=light|dark`) only names the files: the appearance itself
/// is set on the simulator (`simctl ui <udid> appearance dark`, run with `TODO_UITEST_DEVICE`); neither the launch argument
/// nor `XCUIDevice.appearance` takes effect here.
@MainActor
final class QuickAddPreviewUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["TODO_UITEST_SERVER"] != nil else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
    }

    private var look: String { ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] ?? "light" }

    private func launch(select: String = "today", now: String = "12:00", arguments: [String] = []) {
        let env = ProcessInfo.processInfo.environment
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = env["TODO_UITEST_SERVER"]
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = env["TODO_UITEST_TOKEN"]
        app.launchEnvironment["TODO_DEBUG_SELECT"] = select
        app.launchArguments += arguments
        app.launchEnvironment["TODO_DEBUG_NOW"] = now
        app.launch()
        // `TODO_DEBUG_SELECT` switches the tab only after the first load, which takes long on a slow Mac: a sheet
        // opened before that loses what was typed.
        if ["today", "upcoming"].contains(select) {
            XCTAssertTrue(app.tabBars.buttons.matching(NSPredicate(format: "label == 'Aufgaben' AND isSelected == true"))
                .firstMatch.waitForExistence(timeout: 90), "\(select) is open")
        }
    }

    private func shot(_ name: String) {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testPreviewAppearsAndDisappears() {
        launch()
        XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 30))
        app.buttons["quickAddButton"].tap()
        let field = app.textFields["quickAddTitle"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        if let existing = field.value as? String, !existing.isEmpty, existing != "Was ist zu tun?" {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }

        // Before: plain sheet, nothing recognised.
        XCTAssertFalse(element("quickAddPreviewDue").exists, "no due preview before typing")
        XCTAssertFalse(element("quickAddPreviewRepeat").exists, "no repeat preview before typing")
        shot("quickadd-\(look)-1-vorher")

        // While: the repetition (with interval) and the due date it implies appear.
        let text = "Pflanzen giessen alle 2 Wochen"
        field.typeText(text)
        // First keyboard use on a fresh simulator shows the glide-typing intro; it covers the lower half and nothing else.
        if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
        let repeatLine = element("quickAddPreviewRepeat")
        XCTAssertTrue(repeatLine.waitForExistence(timeout: 30), "repeat preview appears")
        XCTAssertTrue(repeatLine.label.contains("Alle 2 Wochen"), "repeat preview names the interval: \(repeatLine.label)")
        let dueLine = element("quickAddPreviewDue")
        XCTAssertTrue(dueLine.waitForExistence(timeout: 30), "due preview appears")
        XCTAssertTrue(dueLine.label.contains("Heute"), "a repetition without a date starts today: \(dueLine.label)")
        shot("quickadd-\(look)-2-waehrend-wiederholung")

        // A typed date replaces the implied one.
        // Far enough ahead that the line shows the date itself, not "Morgen" or a weekday.
        let later = Calendar.current.date(byAdding: .day, value: 40, to: Date())!
        let format = DateFormatter()
        format.locale = Locale(identifier: "de_DE")
        format.dateFormat = " d.M."
        let typedDate = format.string(from: later)
        format.dateFormat = "d. MMM"
        field.typeText(typedDate)
        let absolute = NSPredicate(format: "label CONTAINS %@", format.string(from: later).trimmingCharacters(in: ["."]))
        expectation(for: absolute, evaluatedWith: element("quickAddPreviewDue"))
        waitForExpectations(timeout: 30)
        shot("quickadd-\(look)-3-waehrend-datum")

        // After: removing the text removes the preview.
        let typed = text.count + typedDate.count
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed))
        XCTAssertTrue(element("quickAddPreviewRepeat").waitForNonExistence(timeout: 30), "repeat preview disappears with the text")
        XCTAssertTrue(element("quickAddPreviewDue").waitForNonExistence(timeout: 30), "due preview disappears with the text")
        shot("quickadd-\(look)-4-nachher")
        app.terminate()
    }

    /// Card 1EFDA6B6: every due chip is visible without scrolling, and picking "Nächste Woche" saves next Monday.
    func testNextWeekPreset() async throws {
        for (name, dark, size) in [("light", false, nil), ("dark", true, nil),
                                   ("light-ax", false, "UICTContentSizeCategoryAccessibilityXXXL"),
                                   ("dark-ax", true, "UICTContentSizeCategoryAccessibilityXXXL")] as [(String, Bool, String?)] {
            try await appearance(dark: dark)
            launch(select: "upcoming", arguments: size.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? [])
            XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 30))
            app.buttons["quickAddButton"].tap()
            let field = app.textFields["quickAddTitle"]
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            let title = "Steuerunterlagen sortieren \(name)"
            // A slow Mac drops keys typed while the keyboard is still coming up.
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 30)
            field.typeText(title)
            if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
            XCTAssertEqual(field.value as? String, title, "the typed title is in the field")
            let chip = app.buttons["Nächste Woche"]
            XCTAssertTrue(chip.waitForExistence(timeout: 30))
            if size == nil {
                // The iPhone form is longer than the screen: the chips are dragged into view above the keyboard, and
                // its own time is a system date picker instead of the "Datum" chip.
                let screen = app.windows.firstMatch
                for _ in 0..<8 where !chip.isHittable {
                    screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                        .press(forDuration: 0.05, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
                }
                for label in ["Heute", "Morgen", "Wochenende", "Nächste Woche"] + (app.buttons["Datum"].exists ? ["Datum"] : []) {
                    let frame = app.buttons[label].firstMatch.frame
                    XCTAssertTrue(app.frame.contains(frame), "\(label) is cut off: \(frame) in \(app.frame)")
                }
            }
            chip.tap()
            XCTAssertTrue(chip.isSelected, "the picked chip says it is selected")
            shot("quickadd-nextweek-\(name)-1-chips")
            app.buttons["quickAddSave"].tap()
            if size == nil {
                let row = app.staticTexts[title]
                XCTAssertTrue(app.buttons["quickAddSave"].waitForNonExistence(timeout: 10))
                for _ in 0..<8 where !row.isHittable { app.swipeUp() }
                XCTAssertTrue(row.waitForExistence(timeout: 10), "the task is listed under Demnächst")
                // Scroll the row clear of the call button and tab bar, so the picture shows it with its day.
                if row.frame.maxY > app.frame.height * 0.6 { app.swipeUp(velocity: .slow) }
                // On a Sunday next Monday is "Morgen", on a Monday it is a week away and shown as a date.
                let weekday = Calendar.current.component(.weekday, from: Date())
                let format = DateFormatter()
                format.locale = Locale(identifier: "de_DE")
                format.dateFormat = "d. MMM"
                let day = weekday == 1 ? "Morgen 09:00" : weekday == 2 ? format.string(from: Date().addingTimeInterval(7 * 86_400)) : "Montag"
                let monday = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", day)).firstMatch
                XCTAssertTrue(monday.waitForExistence(timeout: 10), "the saved task is due on Monday")
                shot("quickadd-nextweek-\(name)-2-gespeichert")
            }
            app.terminate()
        }
        try await appearance(dark: false)
    }

    /// Acceptance findings B2 and B3: on a Sunday only the tapped chip is selected; an own time on next Monday stays visible.
    func testSundayAndOwnTime() async throws {
        for (name, dark) in [("light", false), ("dark", true)] {
            try await appearance(dark: dark)
            for (scene, now) in [("sunday", "2026-12-27 12:00"), ("owntime", "2026-12-22 12:00")] {
                launch(now: now)
                XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 30))
                app.buttons["quickAddButton"].tap()
                let field = app.textFields["quickAddTitle"]
                XCTAssertTrue(field.waitForExistence(timeout: 10))
                field.typeText("Steuerunterlagen sortieren")
                if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
                let chip = app.buttons["Nächste Woche"]
                XCTAssertTrue(chip.waitForExistence(timeout: 30))
                chip.tap()
                XCTAssertTrue(chip.isSelected)
                XCTAssertFalse(app.buttons["Morgen"].isSelected, "only the tapped chip")
                // The iPhone form shows the system date picker (compact), other widths the "Datum" chip with a calendar.
                if scene == "owntime", !app.buttons["Datum"].exists {
                    let time = app.datePickers.buttons.matching(NSPredicate(format: "label == %@ OR value == %@", "09:00", "09:00")).firstMatch
                    XCTAssertTrue(time.waitForExistence(timeout: 5), app.debugDescription)
                    time.tap()
                    app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "15")
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
                    let custom = app.datePickers.buttons.matching(NSPredicate(format: "label == %@ OR value == %@", "15:00", "15:00")).firstMatch
                    XCTAssertTrue(custom.waitForExistence(timeout: 5), "the own time is visible before saving")
                    XCTAssertFalse(chip.isSelected)
                }
                if scene == "owntime", app.buttons["Datum"].exists {
                    app.buttons["Datum"].tap()
                    Thread.sleep(forTimeInterval: 1)
                    shot("quickadd-\(scene)-\(name)-calendar")
                    XCTAssertGreaterThan(app.datePickers.firstMatch.frame.width, 280, "the calendar shows all seven days")
                    XCTAssertTrue(app.datePickers.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Monat")).firstMatch.isHittable, "the month can be changed")
                    let time = app.datePickers.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "09:00", "09:00")).firstMatch
                    XCTAssertTrue(time.waitForExistence(timeout: 30), app.debugDescription)
                    time.tap()
                    app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "15")
                    shot("quickadd-\(scene)-\(name)-picker")
                    // The first tap outside closes the time wheels, the second one the calendar sheet.
                    let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
                    outside.tap()
                    Thread.sleep(forTimeInterval: 1)
                    outside.tap()
                    let custom = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "15:00")).firstMatch
                    XCTAssertTrue(custom.waitForExistence(timeout: 30), "the own time is visible before saving")
                    XCTAssertTrue(custom.isSelected)
                    XCTAssertFalse(chip.isSelected)
                }
                shot("quickadd-\(scene)-\(name)")
                app.terminate()
            }
        }
        try await appearance(dark: false)
    }

    private func appearance(dark: Bool) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(dark ? "dark" : "light")")))
    }
}
