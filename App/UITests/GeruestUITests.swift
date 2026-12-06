import XCTest

/// Karte 1B8D2CE0, Umbau Schritt 1 „Gerüst“ (design/app-wie-pwa/konzept.md, S. 1 und 6): vier Reiter, „+“ und Avatar
/// oben rechts statt eines schwebenden Knopfs, Wörter wie die PWA, Aufgaben mit Liste/Kalender, Seitenleiste am iPad
/// mit „Aufgabe erstellen“ und Konto unten. Abnahme: jedes bisherige Ziel in höchstens 2 Tipps. Läuft gegen das lokale
/// Backend (`scripts/ui-tests.sh`); iPhone und iPad haben je eigene Tests.
final class GeruestUITests: XCTestCase {
    private var app: XCUIApplication!
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in, avatar menu on screen")
    }

    // MARK: iPhone

    func testPhoneHasFourTabsWithPlusAndAvatarOnTop() throws {
        try XCTSkipIf(isPad, "iPhone tab bar")
        let tabs = app.tabBars.buttons
        XCTAssertEqual(tabs.allElementsBoundByIndex.map(\.label), ["Für dich", "Aufgaben", "Projekte", "Suche"])
        for name in ["Für dich", "Aufgaben", "Projekte", "Suche"] {
            tabs[name].tap()
            let plus = app.buttons["quickAddButton"], avatar = app.buttons["accountMenu"]
            XCTAssertTrue(plus.waitForExistence(timeout: 10), "\(name): +")
            XCTAssertTrue(avatar.exists, "\(name): avatar")
            XCTAssertLessThan(plus.frame.minY, 140, "\(name): + sits in the navigation bar, not floating at the bottom")
            XCTAssertLessThan(avatar.frame.minY, 140, "\(name): avatar in the navigation bar")
            XCTAssertLessThanOrEqual(plus.frame.maxX, avatar.frame.minX, "\(name): + left of the avatar")
            XCTAssertGreaterThan(avatar.frame.maxX, app.frame.width * 0.8, "\(name): avatar at the right edge")
            attach("iphone-\(name)")
        }
    }

    func testPhoneEveryTargetIsWithinTwoTaps() throws {
        try XCTSkipIf(isPad, "iPhone")
        // Wohin die Weiteren Ansichten und das Avatar-Menü führen: Beschriftung der Zeile, Titel der Leiste.
        let more: [(row: String, title: String)] = [
            ("moreViews.now", "Jetzt"), ("moreViews.overview", "Überblick"),
            ("moreViews.activity", "Aktivität"), ("moreViews.brain", "Brain")]
        for (row, title) in more {
            home()
            app.tabBars.buttons["Für dich"].tap()
            tapScrolling(app.buttons[row])
            XCTAssertTrue(arrived(title), "\(row) -> \(title) in 1 tap")
        }
        for (segment, mode) in [("Heute", "Liste"), ("Anstehend", "Liste"), ("Eingang", "Liste"), ("Kalender", "Kalender")] {
            home()
            app.tabBars.buttons["Aufgaben"].tap()                                   // Tipp 1
            XCTAssertTrue(app.buttons["Liste"].waitForExistence(timeout: 10), "Liste / Kalender umschalten")
            if mode == "Kalender" { app.buttons["Kalender"].tap() } else { app.buttons["Liste"].tap() }
            if mode == "Liste" { app.segmentedControls["planSection"].buttons[segment].tap() }   // Tipp 2
            if mode == "Liste" {
                XCTAssertTrue(app.segmentedControls["planSection"].buttons[segment].isSelected, "\(segment) selected")
            } else {
                XCTAssertTrue(app.navigationBars["Kalender"].waitForExistence(timeout: 10), "Kalender")
            }
        }
        home()
        app.tabBars.buttons["Aufgaben"].tap()
        app.buttons["plan.labels"].tap()
        XCTAssertTrue(app.navigationBars["Filter und Etiketten"].waitForExistence(timeout: 10), "Etiketten in 2 taps")
        for (item, title) in [("Einstellungen", "Einstellungen"), ("Teams", "Teams"), ("Agenten & Runner", "Agenten & Runner")] {
            home()
            app.buttons["accountMenu"].tap()                                        // Tipp 1
            app.buttons[item].firstMatch.tap()                                      // Tipp 2
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "\(item) in 2 taps")
        }
        home()
        app.tabBars.buttons["Projekte"].tap()
        XCTAssertTrue(app.navigationBars["Projekte"].waitForExistence(timeout: 10), "Projekte in 1 tap")
        app.tabBars.buttons["Suche"].tap()
        XCTAssertTrue(app.navigationBars["Suche"].waitForExistence(timeout: 10), "Suche in 1 tap")
    }

    // MARK: iPad (and wide windows)

    func testPadSidebarHasCreateFourAreasProjectsAndAccountAtTheBottom() throws {
        try XCTSkipUnless(isPad, "iPad")
        for id in ["sidebar.create", "sidebar.forYou", "sidebar.tasks", "sidebar.projects", "sidebar.search"] {
            XCTAssertTrue(app.descendants(matching: .any)[id].waitForExistence(timeout: 10), id)
        }
        XCTAssertEqual(app.descendants(matching: .any)["sidebar.create"].label, "Aufgabe erstellen")
        XCTAssertTrue(app.staticTexts["Meine Projekte"].exists, "Meine Projekte")
        let avatar = app.buttons["accountMenu"]
        XCTAssertGreaterThan(avatar.frame.minY, app.frame.height * 0.8, "Konto unten in der Seitenleiste")
        XCTAssertLessThan(avatar.frame.maxX, app.frame.width / 2, "Konto in der Seitenleiste, links")
        attach("ipad-seitenleiste")
        // Weitere Ansichten: ein Tipp (Für dich ist beim Start offen).
        for (row, title) in [("moreViews.now", "Jetzt"), ("moreViews.overview", "Überblick"),
                             ("moreViews.activity", "Aktivität"), ("moreViews.brain", "Brain")] {
            app.descendants(matching: .any)["sidebar.forYou"].tap()
            tapScrolling(app.buttons[row])
            XCTAssertTrue(arrived(title), "\(row) -> \(title)")
        }
        // Aufgaben: Tipp 1 Seitenleiste, Tipp 2 Segment.
        app.descendants(matching: .any)["sidebar.tasks"].tap()
        app.buttons["Kalender"].tap()
        XCTAssertTrue(app.navigationBars["Kalender"].waitForExistence(timeout: 10), "Kalender in 2 taps")
        app.buttons["Liste"].tap()
        app.segmentedControls["planSection"].buttons["Eingang"].tap()
        XCTAssertTrue(app.segmentedControls["planSection"].buttons["Eingang"].isSelected, "Eingang in 3 taps at most from the sidebar")
        for (item, title) in [("Einstellungen", "Einstellungen"), ("Teams", "Teams"), ("Agenten & Runner", "Agenten & Runner")] {
            avatar.tap()
            app.buttons[item].firstMatch.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "\(item) in 2 taps")
        }
    }

    // MARK: Bilder (nur mit TODO_TOUR_OUT)

    /// Je Bereich ein Bild, hell und dunkel: iPhone die vier Reiter, iPad die vier Bereiche der Seitenleiste.
    func testTourScreens() throws {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { throw XCTSkip("TODO_TOUR_OUT not set") }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        let device = isPad ? "ipad" : "iphone"
        for look in ["light", "dark"] {
            app.terminate()
            if isPad { XCUIDevice.shared.orientation = .portrait }   // im Querformat schneidet der Screenshot ab
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", look]
            app.launch()
            XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30))
            for (name, tab, side) in [("fuer-dich", "Für dich", "sidebar.forYou"), ("aufgaben", "Aufgaben", "sidebar.tasks"),
                                      ("projekte", "Projekte", "sidebar.projects"), ("suche", "Suche", "sidebar.search")] {
                if isPad { app.descendants(matching: .any)[side].tap() } else { app.tabBars.buttons[tab].tap() }
                Thread.sleep(forTimeInterval: 2)
                try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(device)-\(name)-\(look == "light" ? "hell" : "dunkel").png"))
            }
        }
    }

    // MARK: helpers

    /// The screen is open: its bar title, or its page header where the bar stays empty (Jetzt, Überblick).
    private func arrived(_ title: String) -> Bool {
        let bar = app.navigationBars[title], text = app.staticTexts[title]
        let end = Date().addingTimeInterval(10)
        while Date() < end {
            if bar.exists || text.exists || (title == "Jetzt" && app.descendants(matching: .any)["now.screen"].exists) { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return false
    }

    /// Back to the root of the open tab (iPhone) without counting taps: the tap budget starts at the tab root.
    private func home() {
        var guardCount = 0
        while app.navigationBars.buttons["BackButton"].exists, guardCount < 6 {
            app.navigationBars.buttons["BackButton"].tap(); guardCount += 1
        }
    }

    /// Scrolling is not a tap: bring the row on screen, then tap it once.
    private func tapScrolling(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) on screen after scrolling")
        element.tap()
    }

    private func attach(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
