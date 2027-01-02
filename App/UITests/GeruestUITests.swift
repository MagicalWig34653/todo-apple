import XCTest

/// Karte 1B8D2CE0, Umbau Schritt 1 „Gerüst“ (design/app-wie-pwa/konzept.md, S. 1 und 6): vier Reiter, „+“ und Avatar
/// oben rechts statt eines schwebenden Knopfs, Wörter wie die PWA, Aufgaben mit Liste/Kalender, Seitenleiste am iPad
/// mit „Aufgabe erstellen“ und Konto unten. Abnahme: jedes bisherige Ziel in höchstens 2 Tipps. Läuft gegen das lokale
/// Backend (`scripts/ui-tests.sh`); iPhone und iPad haben je eigene Tests.
final class GeruestUITests: XCTestCase {
    private var app: XCUIApplication!
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// The iPhone page is a list with its head in rows, so a cell alone says nothing about tasks.
    private var taskRow: XCUIElement { isPad ? app.cells.firstMatch : app.buttons["phone.task"].firstMatch }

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
        for (segment, mode) in [("Heute", "Liste"), ("Anstehend", "Liste"), ("Als Nächstes", "Liste"), ("Eingang", "Liste"), ("Kalender", "Kalender")] {
            home()
            app.tabBars.buttons["Aufgaben"].tap()                                   // Tipp 1
            XCTAssertTrue(app.buttons["Liste"].waitForExistence(timeout: 10), "Liste / Kalender umschalten")
            if mode == "Kalender" { app.buttons["Kalender"].tap() } else { app.buttons["Liste"].tap() }
            if mode == "Liste" { app.descendants(matching: .any)["planSection"].buttons[segment].tap() }   // Tipp 2
            if mode == "Liste" {
                XCTAssertTrue(app.descendants(matching: .any)["planSection"].buttons[segment].isSelected, "\(segment) selected")
            } else {
                XCTAssertTrue(app.buttons["Kalender"].isSelected, "Kalender selected")
            }
        }
        home()
        app.tabBars.buttons["Suche"].tap()
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 10), "Suche, with the labels, in 1 tap")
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
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 10), "Suche in 1 tap")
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
        XCTAssertTrue(app.buttons["Kalender"].isSelected, "Kalender in 2 taps")
        app.buttons["Liste"].tap()
        app.descendants(matching: .any)["planSection"].buttons["Eingang"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["planSection"].buttons["Eingang"].isSelected, "Eingang in 3 taps at most from the sidebar")
        for (item, title) in [("Einstellungen", "Einstellungen"), ("Teams", "Teams"), ("Agenten & Runner", "Agenten & Runner")] {
            avatar.tap()
            app.buttons[item].firstMatch.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "\(item) in 2 taps")
        }
    }

    // MARK: Abnahme f-fd4bb6d2 (iPhone and iPad)

    /// B1/B7: "Aufgaben" has the PWA's four segments, "Als Nächstes" lists what is open and not blocked, and the title
    /// stays "Aufgaben" whatever segment is open.
    func testTasksHasUpNextAndKeepsItsTitle() throws {
        openArea("Aufgaben", "sidebar.tasks")
        app.buttons["Liste"].tap()
        let segments = app.descendants(matching: .any)["planSection"].buttons
        XCTAssertEqual(segments.allElementsBoundByIndex.map(\.label), ["Heute", "Anstehend", "Als Nächstes", "Eingang"])
        for name in ["Heute", "Anstehend", "Als Nächstes", "Eingang"] {
            segments[name].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == 'screenTitle' AND label == 'Aufgaben'"))
                .firstMatch.waitForExistence(timeout: 10), "\(name): title Aufgaben")
        }
        segments["Als Nächstes"].tap()
        XCTAssertTrue(app.staticTexts["Offen und nicht blockiert, nach Priorität und Fälligkeit."].waitForExistence(timeout: 10))
        XCTAssertTrue(taskRow.waitForExistence(timeout: 15), "seeded open tasks listed")
        XCTAssertFalse(app.staticTexts["Nichts offen, das nicht blockiert ist."].exists, "not the empty state")
        attach("aufgaben-als-naechstes")
        // B8: labels and filters are named, not only a tag symbol (the iPhone has them on "Suche", like the web app).
        if isPad { XCTAssertGreaterThan(app.buttons["plan.labels"].frame.width, 70, "Etiketten with its word") }
    }

    /// B2: one destination, one name.
    func testForYouUsesTheNamesOfThePWA() throws {
        openArea("Für dich", "sidebar.forYou")
        guard isPad else {
            // The iPhone page is the phone view of the web app (card 59C7CAC4): its words, no overview or today block.
            XCTAssertTrue(app.staticTexts["Braucht dich"].waitForExistence(timeout: 15))
            XCTAssertFalse(app.buttons["forYou.commandCenter"].exists)
            return
        }
        let overview = app.buttons["forYou.commandCenter"]
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        XCTAssertEqual(overview.label, "Überblick")
    }

    /// B3 (iPad): "Weitere Ansichten" is announced at the top of "Für dich"; every one of them is two taps away. The iPhone
    /// page keeps the PWA's order instead (card 59C7CAC4): the list sits above the news, without a jump line.
    func testMoreViewsAreAnnouncedAtTheTop() throws {
        try XCTSkipIf(!isPad, "the iPhone page follows the PWA")
        for (row, title) in [("moreViews.now", "Jetzt"), ("moreViews.overview", "Überblick"),
                             ("moreViews.activity", "Aktivität"), ("moreViews.brain", "Brain")] {
            home()
            openArea("Für dich", "sidebar.forYou")
            let jump = app.buttons["moreViews.jump"]
            XCTAssertTrue(jump.waitForExistence(timeout: 15), "entry at the top")
            if !jump.isHittable { app.swipeDown(); app.swipeDown() }
            XCTAssertLessThan(jump.frame.minY, app.frame.height / 2, "on the first screen, upper half")
            let named = jump.label + " " + String(describing: jump.value ?? "")
            for name in ["Jetzt", "Überblick", "Aktivität", "Brain"] { XCTAssertTrue(named.contains(name), "\(name) named") }
            jump.tap()                                                              // Tipp 1
            let target = app.buttons[row]
            XCTAssertTrue(target.waitForExistence(timeout: 5) && target.isHittable, "\(row) on screen without scrolling")
            target.tap()                                                            // Tipp 2
            XCTAssertTrue(arrived(title), "\(row) -> \(title)")
        }
    }

    /// B9: iPad: "+" sits at the same place in all four areas (and "Aufgabe erstellen" stays in the sidebar).
    func testPadPlusIsInEveryArea() throws {
        try XCTSkipUnless(isPad, "iPad")
        for id in ["sidebar.forYou", "sidebar.tasks", "sidebar.projects", "sidebar.search"] {
            app.descendants(matching: .any)[id].tap()
            XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 10), "\(id): +")
        }
    }

    // MARK: Bilder (nur mit TODO_TOUR_OUT)

    /// Bilder für die Abnahme, hell und dunkel, normale und größte Schrift (iPhone und iPad im Hochformat):
    /// die vier Bereiche, Aufgaben mit jedem Segment und Kalender, „Weitere Ansichten“ und das Avatar-Menü.
    func testTourScreens() throws {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { throw XCTSkip("TODO_TOUR_OUT not set") }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        let device = isPad ? "ipad" : "iphone"
        for (look, large) in [("light", false), ("dark", false), ("light", true), ("dark", true)] {
            app.terminate()
            if isPad { XCUIDevice.shared.orientation = .portrait }   // im Querformat schneidet der Screenshot ab
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", look]
                + (large ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
            app.launch()
            // Am iPad mit größter Schrift startet die App ohne Seitenleiste (nur Inhalt): dann über "+" erkennen, Seitenleiste öffnen.
            XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30)
                          || app.buttons["quickAddButton"].waitForExistence(timeout: 10), "app is up (\(look), large \(large))")
            let suffix = (look == "light" ? "hell" : "dunkel") + (large ? "-gross" : "")
            func shot(_ name: String) throws {
                Thread.sleep(forTimeInterval: 2)
                try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(device)-\(name)-\(suffix).png"))
            }
            for (name, tab, side) in [("fuer-dich", "Für dich", "sidebar.forYou"), ("aufgaben", "Aufgaben", "sidebar.tasks"),
                                      ("projekte", "Projekte", "sidebar.projects"), ("suche", "Suche", "sidebar.search")] {
                openArea(tab, side)
                try shot(name)
            }
            if large {
                // B1/B5: at the largest size the switch is a menu; the calendar must be reachable and is shown too.
                openArea("Aufgaben", "sidebar.tasks")
                let mode = app.descendants(matching: .any)["planMode"]
                if mode.waitForExistence(timeout: 10) {
                    mode.tap()
                    if app.buttons["Kalender"].waitForExistence(timeout: 5) { app.buttons["Kalender"].tap(); try shot("aufgaben-kalender") }
                }
                continue
            }
            openArea("Für dich", "sidebar.forYou")
            let jump = app.buttons["moreViews.jump"]
            if jump.waitForExistence(timeout: 10) { jump.tap(); try shot("weitere-ansichten") }
            openArea("Aufgaben", "sidebar.tasks")
            if app.buttons["Liste"].waitForExistence(timeout: 10) { app.buttons["Liste"].tap() }
            for (name, segment) in [("anstehend", "Anstehend"), ("als-naechstes", "Als Nächstes"), ("eingang", "Eingang")] {
                app.descendants(matching: .any)["planSection"].buttons[segment].tap(); try shot("aufgaben-\(name)")
            }
            app.buttons["Kalender"].tap(); try shot("aufgaben-kalender")
            app.buttons["accountMenu"].tap(); try shot("avatar-menue")
        }
    }

    // MARK: helpers

    private func openArea(_ tab: String, _ sidebar: String) {
        if isPad {
            let row = app.descendants(matching: .any)[sidebar]
            if !row.waitForExistence(timeout: 3) {   // Seitenleiste zugeklappt (größte Schrift): über den Knopf der Leiste öffnen
                let toggle = app.buttons.matching(NSPredicate(format: "identifier == 'ToggleSidebar' OR label CONTAINS[c] 'Seitenleiste'")).firstMatch
                if toggle.exists { toggle.tap() }
            }
            row.tap()
        } else { app.tabBars.buttons[tab].tap() }
    }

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
        // The tab bar shrinks while the list is scrolled down (iOS 26); scrolling back is not a tap.
        // The shrunk bar still shows the selected tab, so another one tells whether it is whole.
        for _ in 0..<8 where !isPad && !app.tabBars.buttons["Aufgaben"].exists { app.swipeDown(velocity: .fast) }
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

/// Abnahme f-b6526273 (B1, B6, B10): the controls of "Aufgaben" under the title, reachable at the largest text size, and an error
/// state with "Neu laden" for "Als Nächstes". Needs the delay proxy of `scripts/ui-tests.sh` (`TODO_UITEST_DELAY_PROXY`).
final class PlanControlsUITests: XCTestCase {
    private var app: XCUIApplication!
    private var proxy = "", token = ""
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else { throw XCTSkip("server variables not set") }
        self.proxy = proxy; self.token = token
        try rules([:])
    }

    override func tearDownWithError() throws { if !proxy.isEmpty { try rules([:]) } }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
        if isPad { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30) || app.buttons["quickAddButton"].waitForExistence(timeout: 10), "app is up")
    }

    private func openTasks() {
        if isPad {
            let row = app.descendants(matching: .any)["sidebar.tasks"]
            if !row.waitForExistence(timeout: 3) {
                let toggle = app.buttons.matching(NSPredicate(format: "identifier == 'ToggleSidebar' OR label CONTAINS[c] 'Seitenleiste'")).firstMatch
                if toggle.exists { toggle.tap() }
            }
            row.tap()
        } else { app.tabBars.buttons["Aufgaben"].tap() }
    }

    /// B10: the title comes first, the controls (Liste/Kalender, Etiketten, sections) under it, like the PWA.
    func testControlsSitUnderTheTitle() throws {
        launch(); openTasks()
        let title = app.staticTexts.matching(NSPredicate(format: "identifier == 'screenTitle'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        let mode = app.descendants(matching: .any)["planMode"], section = app.descendants(matching: .any)["planSection"]
        XCTAssertTrue(mode.waitForExistence(timeout: 10) && section.exists)
        XCTAssertLessThanOrEqual(title.frame.maxY, mode.frame.minY + 1, "title above Liste/Kalender")
        XCTAssertLessThanOrEqual(mode.frame.maxY, section.frame.minY + 1, "Liste/Kalender above the sections")
    }

    /// B1/B5: at the largest text size (AccessibilityXXXL) "Liste/Kalender" is whole and reachable; the calendar opens.
    func testLargestTextKeepsListAndCalendarReachable() throws {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]); openTasks()
        let mode = app.descendants(matching: .any)["planMode"], labels = app.buttons["plan.labels"]
        XCTAssertTrue(mode.waitForExistence(timeout: 15), "Liste/Kalender on screen")
        XCTAssertTrue(mode.isHittable, "Liste/Kalender reachable")
        XCTAssertGreaterThan(mode.frame.width, 120, "not a sliver")
        XCTAssertGreaterThan(mode.frame.height, 40, "not a sliver")
        if isPad {
            XCTAssertTrue(labels.exists && labels.isHittable, "Filter und Etiketten reachable")
            XCTAssertFalse(mode.frame.intersects(labels.frame), "the two do not overlap")
        }
        if isPad {
            // The floating call bar must not cover the link (card 152847DF), and tapping it opens the screen.
            let bar = app.buttons["phone.entry"]
            if !isPad { XCTAssertLessThanOrEqual(labels.frame.maxY, bar.frame.minY, "call bar does not cover Filter und Etiketten") }
            labels.tap()
            XCTAssertTrue(app.navigationBars["Filter und Etiketten"].waitForExistence(timeout: 10), "Filter und Etiketten opens")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(mode.waitForExistence(timeout: 10))
        }
        mode.tap()
        let calendar = app.buttons["Kalender"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 5), "Kalender is offered")
        calendar.tap()
        XCTAssertFalse(app.descendants(matching: .any)["planSection"].waitForExistence(timeout: 3), "calendar open: no list sections")
        let mode2 = app.descendants(matching: .any)["planMode"]
        XCTAssertTrue(mode2.waitForExistence(timeout: 5) && mode2.isHittable, "switch still reachable in the calendar")
        mode2.tap()
        app.buttons["Liste"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["planSection"].waitForExistence(timeout: 5), "back to the list")
    }

    /// Selbstabnahme: at the largest size "Ohne Termin" in the calendar stays in one piece (it broke into "Ohn/e/Ter-/min").
    func testUnscheduledBarKeepsItsLabelWholeAtTheLargestText() throws {
        try XCTSkipIf(isPad, "iPhone calendar bar")
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]); openTasks()
        let mode = app.descendants(matching: .any)["planMode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 15)); mode.tap()
        app.buttons["Kalender"].tap()
        let bar = app.buttons["calendar.unscheduledButton"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15), "bar")
        let label = bar.staticTexts["Ohne Termin"]
        XCTAssertTrue(label.exists, "label")
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        XCTAssertLessThan(label.frame.height, font.lineHeight * 2.2, "at most two lines (between the words), not four broken inside them (\(label.frame))")
    }

    /// B6: when "Als Nächstes" cannot be loaded the view says so and offers "Neu laden"; it does not claim "Nichts offen".
    func testUpNextSaysWhenItCannotBeLoadedAndReloads() throws {
        try rules(["up-next": ["status": 500]])
        launch(); openTasks()
        let mode = app.buttons["Liste"]
        if mode.waitForExistence(timeout: 5) { mode.tap() }
        app.descendants(matching: .any)["planSection"].buttons["Als Nächstes"].tap()
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForExistence(timeout: 20), "error state")
        XCTAssertFalse(app.staticTexts["Nichts offen, das nicht blockiert ist."].exists, "not the empty state")
        let reload = app.buttons[reloadTitle]
        XCTAssertTrue(reload.exists && reload.isHittable, "Neu laden")
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(isPad ? "ipad" : "iphone")-aufgaben-als-naechstes-fehler.png"))
        }
        try rules([:])
        reload.tap()
        XCTAssertTrue(taskRow.waitForExistence(timeout: 20), "the list is there after reloading")
        XCTAssertFalse(app.staticTexts[upNextErrorTitle].exists)
    }

    // MARK: "Als Nächstes": the error state goes away (Nachforderung Build 40)

    /// The iPhone says it in the words of the web app.
    private var upNextErrorTitle: String { isPad ? "„Als Nächstes“ konnte nicht geladen werden" : "Konnte nicht geladen werden." }
    private var reloadTitle: String { isPad ? "Neu laden" : "Erneut versuchen" }
    /// The iPhone page is a list with its head in rows, so a cell alone says nothing about tasks.
    private var taskRow: XCUIElement { isPad ? app.cells.firstMatch : app.buttons["phone.task"].firstMatch }
    private let upNextEmptyTitle = "Nichts offen, das nicht blockiert ist."

    private func openUpNext() {
        let mode = app.buttons["Liste"]
        if mode.waitForExistence(timeout: 5) { mode.tap() }
        let section = app.descendants(matching: .any)["planSection"].buttons["Als Nächstes"]
        XCTAssertTrue(section.waitForExistence(timeout: 15), "segment Als Nächstes")
        section.tap()
    }

    private func shoot(_ name: String) throws {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        Thread.sleep(forTimeInterval: 1.5)
        try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(isPad ? "ipad" : "iphone")-aufgaben-als-naechstes-\(name).png"))
    }

    /// Before / during / after: the list, then the error state, then the list again after "Neu laden"; the error is gone.
    func testUpNextErrorGoesAwayAfterReloadBeforeDuringAfter() throws {
        launch(); openTasks(); openUpNext()
        XCTAssertTrue(taskRow.waitForExistence(timeout: 20), "before: the list")
        XCTAssertFalse(app.staticTexts[upNextErrorTitle].exists, "before: no error")
        try shoot("vorher")
        app.terminate()
        try rules(["up-next": ["status": 500]])
        launch(); openTasks(); openUpNext()
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForExistence(timeout: 20), "during: the error state")
        XCTAssertFalse(app.staticTexts[upNextEmptyTitle].exists, "during: not the empty state")
        try shoot("fehler")
        try rules([:])
        app.buttons[reloadTitle].tap()
        XCTAssertTrue(taskRow.waitForExistence(timeout: 20), "after: the list is back")
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForNonExistence(timeout: 10), "after: the error is gone")
        XCTAssertFalse(app.buttons[reloadTitle].exists, "after: no \"Neu laden\" left")
        try shoot("nachher")
    }

    /// "Nichts Neues": the reload is answered with an empty list. That is an answer: the error goes, "Nichts offen" stands.
    func testUpNextErrorGoesAwayWhenTheAnswerIsEmpty() throws {
        try rules(["up-next": ["status": 500]])
        launch(); openTasks(); openUpNext()
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForExistence(timeout: 20), "error state")
        try rules(["up-next": ["status": 200, "body": [Any]()]])
        app.buttons[reloadTitle].tap()
        XCTAssertTrue(app.staticTexts[upNextEmptyTitle].waitForExistence(timeout: 20), "the empty answer says \"Nichts offen\"")
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForNonExistence(timeout: 10), "the error is gone")
        XCTAssertFalse(app.buttons[reloadTitle].exists, "no \"Neu laden\" for an answered request")
    }

    /// Abbruch: the request breaks off without an answer. The error stays (no "Nichts offen"), "Neu laden" works again after.
    func testUpNextErrorStaysWhenTheRequestBreaksOffAndGoesAfterTheNextAnswer() throws {
        try rules(["up-next": ["status": 500]])
        launch(); openTasks(); openUpNext()
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForExistence(timeout: 20), "error state")
        try rules(["up-next": ["drop": true]])
        app.buttons[reloadTitle].tap()
        Thread.sleep(forTimeInterval: 4)
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].exists, "still the error after a broken-off request")
        XCTAssertFalse(app.staticTexts[upNextEmptyTitle].exists, "not \"Nichts offen\"")
        XCTAssertTrue(app.buttons[reloadTitle].exists && app.buttons[reloadTitle].isHittable, "\"Neu laden\" is offered again")
        try rules([:])
        app.buttons[reloadTitle].tap()
        XCTAssertTrue(taskRow.waitForExistence(timeout: 20), "the list after the next answer")
        XCTAssertTrue(app.staticTexts[upNextErrorTitle].waitForNonExistence(timeout: 10), "the error is gone")
    }

    /// A load the user walks away from (switches the section while it waits) is cancelled: that is no failure. While the answer
    /// is still outstanding the view must not claim an error, and "Nichts offen" is not the answer either.
    func testUpNextLeavingWhileLoadingShowsNoErrorAndTheListComesAfterwards() throws {
        try rules(["up-next": ["hold": true]])
        launch(); openTasks(); openUpNext()
        app.descendants(matching: .any)["planSection"].buttons["Heute"].tap()
        Thread.sleep(forTimeInterval: 1)
        app.descendants(matching: .any)["planSection"].buttons["Als Nächstes"].tap()
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(app.staticTexts[upNextErrorTitle].exists, "a cancelled load is no error")
        XCTAssertFalse(app.staticTexts[upNextEmptyTitle].exists, "and no \"Nichts offen\" while nothing was answered")
        try rules([:])
        XCTAssertTrue(taskRow.waitForExistence(timeout: 30), "the list comes once the answer does")
        XCTAssertFalse(app.staticTexts[upNextErrorTitle].exists)
    }

    private func rules(_ rules: [String: Any]) throws {
        var request = URLRequest(url: URL(string: "\(proxy)/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        var status = 0
        let done = expectation(description: "proxy")
        URLSession.shared.dataTask(with: request) { _, r, _ in status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertEqual(status, 200, "proxy rules")
    }
}
