import XCTest

/// Filtering the project tab "Überblick" (docs/UEBERBLICK-FILTER.md) against a real local backend. The test builds its own large
/// project over REST, goes through the loopback proxy of `scripts/ui-tests.sh` and checks there that changing filters loads nothing.
/// With `TODO_TOUR_OUT=<dir>` it writes PNGs; `TODO_TOUR_LOOK=light|dark` chooses the appearance.
@MainActor
final class OverviewFilterUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var proxy = ""
    private var token = ""
    private let stamp = Int.random(in: 10000...99999)   // all test instances are created at once: time would repeat names

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN / TODO_UITEST_DELAY_PROXY not set")
        }
        self.server = server; self.token = token; self.proxy = proxy
    }

    private var look: String { ProcessInfo.processInfo.environment["TODO_TOUR_LOOK"] ?? "light" }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    // MARK: Server

    @discardableResult
    private func call(_ method: String, _ url: String, body: [String: Any]? = nil) async throws -> Any? {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body { r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(method) \(url) -> \(code): \(String(data: data, encoding: .utf8) ?? "")")
        return try? JSONSerialization.jsonObject(with: data)
    }

    private func id(_ method: String, _ path: String, _ body: [String: Any]) async throws -> String {
        let answer = try await call(method, server + path, body: body) as? [String: Any]
        return try XCTUnwrap(answer?["id"] as? String, "id of \(path)")
    }

    private struct Seeded { let project: String, label: String, milestone: String, login: String, export: String; var filler = "", id = "" }

    /// A project with `cards` cards: one that every filter dimension finds, one that none of them finds, and the others.
    private func seed(cards: Int = 160) async throws -> Seeded {
        var s = Seeded(project: "Filterprojekt \(stamp)", label: "dringend-\(stamp)", milestone: "Beta \(stamp)",
                       login: "Login-Formular bauen", export: "Export prüfen")
        let me = try await call("GET", server + "/v1/me") as? [String: Any]
        let userID = try XCTUnwrap(me?["id"] as? String)
        let project = try await id("POST", "/v1/projects", ["name": s.project])
        s.id = project
        try await call("PATCH", server + "/v1/me/project-prefs/\(project)", body: ["revision": 0, "mode": "management"])
        let login = try await id("POST", "/v1/tasks", ["projectID": project, "title": s.login])
        _ = try await id("POST", "/v1/tasks", ["projectID": project, "title": s.export])
        for i in 1...max(1, cards - 2) { s.filler = try await id("POST", "/v1/tasks", ["projectID": project, "title": "Füllkarte \(i)"]) }
        try await call("PUT", server + "/v1/tasks/\(login)/assignee", body: ["assigneeID": userID])
        let label = try await id("POST", "/v1/labels", ["name": s.label])
        try await call("PUT", server + "/v1/tasks/\(login)/labels/\(label)")
        let yesterday = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-86_400))
        try await call("PUT", server + "/v1/planning/tasks/\(login)", body: ["priority": 1, "dueAt": yesterday, "reminders": [String]()])
        let milestone = try await id("POST", "/v1/planning/milestones", ["projectID": project, "title": s.milestone])
        try await call("PUT", server + "/v1/planning/milestones/\(milestone)/tasks/\(login)")
        return s
    }

    // MARK: App

    private func element(_ identifier: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: identifier).firstMatch }
    private func card(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// iPhone: the menus start folded behind "Filter"; the tests that use them open the bar first.
    private func expandFilters() {
        let toggle = element("ofilter.toggle")
        guard toggle.exists, !element("ofilter.who").isHittable else { return }
        toggle.tap()
        XCTAssertTrue(element("ofilter.who").waitForExistence(timeout: 5), "menus after unfolding")
    }

    private func openOverview(_ project: String, expand: Bool = true) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_FIRST_LOAD"] = "1"  // loading and failure of a list not shown before
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects"
        app.launchEnvironment["TODO_DEBUG_CC_MODE"] = "list"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dark" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let named = NSPredicate(format: "label == %@", project)
        let row = isPad ? app.staticTexts.matching(named).firstMatch : app.buttons.matching(named).firstMatch
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        if !row.waitForExistence(timeout: 30) { app.terminate(); app.launch() }
        for _ in 0..<8 where !row.waitForExistence(timeout: 3) { app.swipeUp() }   // the list is lazy; earlier tests left projects
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the new project is listed")
        for _ in 0..<5 where !(row.exists && row.frame.maxY < app.frame.height - 100) { app.swipeUp() }
        row.tap()
        openOverviewFromProjectPage("project page with the way to Überblick")
        XCTAssertTrue(element("ofilter.search").waitForExistence(timeout: 30), "filter bar in the overview")
        if expand { expandFilters() }
    }

    /// On the iPhone "Überblick" sits in the "…" menu of the project head, like in the web app; iPad keeps the tab.
    private func openOverviewFromProjectPage(_ message: String) {
        if !isPad {
            let more = app.buttons["project.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 20), message)
            more.tap()
        }
        // A menu entry carries no accessibility identifier, only its visible name (the tests run in German).
        let tab = app.buttons[isPad ? "project.agents" : "Überblick"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 20), message)
        tab.tap()
    }

    private func choose(_ chip: String, _ option: String) {
        let button = element("ofilter.\(chip)")
        XCTAssertTrue(button.waitForExistence(timeout: 5), "chip \(chip)")
        if !button.isHittable { element("ofilter.chips").swipeLeft() }
        if !button.isHittable { element("ofilter.chips").swipeRight() }
        button.tap()
        let item = app.buttons[option].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "option \(option) of \(chip)")
        item.tap()
    }

    private func count(_ expected: String, _ message: String) {
        let value = element("ofilter.count")
        let ok = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expected), object: value)
        XCTAssertEqual(XCTWaiter().wait(for: [ok], timeout: 10), .completed, "\(message): \(value.exists ? value.label : "no count")")
    }

    private func shot(_ name: String) {
        let picture = XCUIScreen.main.screenshot()
        let full = "ueberblick-\(isPad ? "ipad" : "iphone")-\(look == "dark" ? "dunkel" : "hell")-\(name)"
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = full; attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? picture.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent(full + ".png"))
    }

    // MARK: Tests

    func testFilterCombineResetAndSaveOnALargeProject() async throws {
        let s = try await seed()
        openOverview(s.project)
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 20), "cards of the project")
        shot("1-ohne-filter")
        try await call("POST", proxy + "/__control", body: [:])   // from here on every overview load is logged

        let search = element("ofilter.search")
        search.tap()
        search.typeText("login")
        count("1 Treffer", "text")
        XCTAssertTrue(card(s.login).exists)
        XCTAssertFalse(card(s.export).exists)
        element("ofilter.reset").tap()   // while the keyboard is still open
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "reset closes the keyboard")
        XCTAssertTrue(element("ofilter.count").waitForNonExistence(timeout: 5), "no count without a filter")

        choose("who", "Mir"); count("1 Treffer", "mine")
        choose("status", "Offen"); count("1 Treffer", "mine and open")
        choose("label", s.label); count("1 Treffer", "with label")
        choose("milestone", s.milestone); count("1 Treffer", "with milestone")
        choose("due", "Überfällig"); count("1 Treffer", "all dimensions")
        XCTAssertTrue(card(s.login).exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "no keyboard after search, reset and menu choices")
        shot("2-kombiniert")
        choose("due", "Ohne Frist")
        XCTAssertTrue(element("ofilter.empty").waitForExistence(timeout: 5), "understandable empty state")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "no keyboard over the empty state")
        let resets = app.buttons.matching(NSPredicate(format: "label == %@", "Alle zurücksetzen")).allElementsBoundByIndex
        XCTAssertEqual(resets.count, 2, "reset in the bar and in the empty state")
        XCTAssertTrue(resets.allSatisfy(\.isHittable), "both are reachable")
        shot("3-leer")
        app.buttons["Alle zurücksetzen"].firstMatch.tap()
        XCTAssertTrue(element("ofilter.empty").waitForNonExistence(timeout: 5), "the empty state goes away with the reset")
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 5), "the cards are back")
        choose("who", "Niemandem"); count("159 Treffer", "nobody")

        let log = try await call("GET", proxy + "/__log") as? [[String: Any]] ?? []
        XCTAssertEqual(log.filter { $0["rule"] as? String == "command-center" }.count, 0, "changing filters loads nothing")

        // Saved filters live on the server (shared with the PWA).
        element("ofilter.reset").tap()
        search.tap()
        search.typeText("Export\n")
        count("1 Treffer", "text again")
        let name = "Nur Export \(stamp)"
        choose("saved", "Aktuellen Filter speichern …")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "name prompt")
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText(name)
        alert.buttons["Sichern"].tap()
        element("ofilter.reset").tap()
        choose("saved", name)
        count("1 Treffer", "saved filter applied")
        XCTAssertTrue(card(s.export).exists)
        shot("4-gespeichert")
        choose("saved", "Löschen")
        app.buttons["„\(name)“ löschen"].firstMatch.tap()
        var left = true
        for _ in 0..<20 where left {
            try await Task.sleep(for: .milliseconds(250))
            let items = (try await call("GET", server + "/v1/filters") as? [String: Any])?["items"] as? [[String: Any]] ?? []
            left = items.contains { $0["name"] as? String == name }
        }
        XCTAssertFalse(left, "deleted on the server")
    }

    /// Phone: the five menus are folded behind one "Filter" button that shows how many are set (card 5B836055, Abnahme-Befund 5).
    func testPhoneFiltersFoldAndShowHowManyAreSet() async throws {
        guard !isPad else { throw XCTSkip("iPhone only: iPad has room for the menus") }
        let s = try await seed(cards: 6)
        openOverview(s.project, expand: false)
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 20), "cards of the project")
        let toggle = element("ofilter.toggle")
        XCTAssertTrue(toggle.exists, "Filter button on the phone")
        XCTAssertFalse(element("ofilter.who").isHittable, "menus folded at the start")
        shot("5-eingeklappt")
        toggle.tap()
        XCTAssertTrue(element("ofilter.who").waitForExistence(timeout: 5), "menus after unfolding")
        choose("status", "Offen")
        choose("who", "Mir")
        choose("label", s.label)
        choose("milestone", s.milestone)
        choose("due", "Überfällig")
        for chip in ["who", "status", "label", "milestone", "due"] {
            let e = element("ofilter.\(chip)")
            XCTAssertTrue(e.isHittable && e.frame.minX >= 0 && e.frame.maxX <= app.frame.width, "set menu \(chip) is fully in view")
        }
        shot("7-aufgeklappt-gesetzt")
        toggle.tap()
        XCTAssertTrue(element("ofilter.who").waitForNonExistence(timeout: 5), "folded again")
        XCTAssertTrue(toggle.value as? String == "5 gesetzt", "five menus set: \(String(describing: toggle.value))")
        XCTAssertTrue(element("ofilter.saved").isHittable, "Gespeichert stays reachable while folded")
        count("1 Treffer", "filters stay while folded")
        shot("6-eingeklappt-gesetzt")
        XCTAssertTrue(element("ofilter.reset").isHittable, "reset reachable while folded")
        element("ofilter.reset").tap()
        XCTAssertTrue(toggle.value as? String == "keiner gesetzt", "reset clears the number: \(String(describing: toggle.value))")
        shot("8-eingeklappt-gespeichert")
    }

    /// A saved filter can name a label or milestone that is gone: the bar says so and offers to drop it (like the PWA).
    func testDeletedMilestoneIsNamedAndCanBeRemoved() async throws {
        let s = try await seed(cards: 4)
        openOverview(s.project)
        choose("milestone", s.milestone); count("1 Treffer", "with milestone")
        let list = (try await call("GET", server + "/v1/planning/milestones?projectID=\(s.id)") as? [[String: Any]]) ?? []
        let ms = try XCTUnwrap(((list.first?["milestone"] as? [String: Any])?["id"] as? String), "milestone id")
        try await call("DELETE", server + "/v1/planning/milestones/\(ms)")
        reopenOverview()
        XCTAssertTrue(element("ofilter.missing").waitForExistence(timeout: 20), "note about the missing milestone")
        XCTAssertTrue(app.staticTexts["Den gewählten Meilenstein gibt es nicht mehr."].exists)
        shot("9-meilenstein-weg")
        app.buttons["Filter entfernen"].firstMatch.tap()
        XCTAssertTrue(element("ofilter.missing").waitForNonExistence(timeout: 5), "note gone after removing")
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 5), "cards are back")
    }

    // MARK: State displays: before, during, gone again

    private static let loadingText = "Meilensteine werden geladen …"
    private static let failedText = "Meilensteine konnten nicht geladen werden"

    private func text(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func rules(_ rules: [String: Any]) async throws { try await call("POST", proxy + "/__control", body: rules) }

    /// A fresh overview of the same project: the filter stays (it lives in the app), the milestones load again.
    private func reopenOverview() {
        // iPhone: back to the project page. iPad: the overview has no back button, its project line leads there.
        if isPad { element("cc.scope.project").tap() } else { app.navigationBars.buttons.element(boundBy: 0).tap() }
        openOverviewFromProjectPage("back on the project page")
        XCTAssertTrue(element("ofilter.search").waitForExistence(timeout: 20), "filter bar again")
        expandFilters()
    }

    private func milestoneMenu(_ expected: String?, shot name: String) {
        let chip = element("ofilter.milestone")
        if !chip.isHittable { element("ofilter.chips").swipeLeft() }
        chip.tap()
        XCTAssertTrue(app.buttons["Alle"].firstMatch.waitForExistence(timeout: 5), "menu open")
        for message in [Self.loadingText, Self.failedText] {
            XCTAssertEqual(app.buttons[message].exists || app.collectionViews.staticTexts[message].exists, message == expected,
                           "menu \(name): \(message)")
        }
        shot(name)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()   // the page title, outside the menu
        XCTAssertTrue(app.buttons["Alle"].firstMatch.waitForNonExistence(timeout: 5), "menu closed")
    }

    func testMilestoneLoadingAndFailureAppearAndGoAway() async throws {
        let s = try await seed(cards: 3)
        try await rules([:])
        openOverview(s.project)
        XCTAssertTrue(card(s.export).waitForExistence(timeout: 20), "cards of the project")
        shot("ms-0-ohne-filter")
        milestoneMenu(nil, shot: "ms-menu-0-ohne-filter")
        choose("milestone", s.milestone)
        count("1 Treffer", "milestone")
        milestoneMenu(nil, shot: "ms-menu-1-vorher")
        shot("ms-1-vorher")

        // Loading: spinner instead of "Keine Karte passt", no "0 Treffer"; then the cards.
        try await rules(["milestones": ["hold": true]])
        reopenOverview()
        XCTAssertTrue(text(Self.loadingText).waitForExistence(timeout: 10), "says that the milestones are loading")
        XCTAssertFalse(element("ofilter.empty").exists, "no empty state while loading")
        XCTAssertFalse(element("ofilter.count").exists, "no count while loading")
        shot("ms-2-laden")
        milestoneMenu(Self.loadingText, shot: "ms-menu-2-laden")
        try await rules([:])
        XCTAssertTrue(text(Self.loadingText).waitForNonExistence(timeout: 10), "loading display goes away")
        count("1 Treffer", "after loading")
        XCTAssertTrue(card(s.login).exists)
        shot("ms-3-geladen")
        milestoneMenu(nil, shot: "ms-menu-3-geladen")

        // Loading that ends in a failure: spinner goes away, the failure is named; retry brings the cards back.
        try await rules(["milestones": ["hold": true]])
        reopenOverview()
        XCTAssertTrue(text(Self.loadingText).waitForExistence(timeout: 10))
        try await rules(["milestones": ["status": 500]])
        XCTAssertTrue(element("ofilter.failed").waitForExistence(timeout: 15), "failure state")
        XCTAssertTrue(text(Self.loadingText).waitForNonExistence(timeout: 5), "loading display goes away on failure too")
        XCTAssertTrue(text(Self.failedText).exists)
        XCTAssertFalse(element("ofilter.empty").exists, "a failure is not \"Keine Karte passt\"")
        XCTAssertFalse(element("ofilter.count").exists, "no count after a failure")
        shot("ms-4-fehler")
        milestoneMenu(Self.failedText, shot: "ms-menu-4-fehler")
        try await rules([:])
        app.buttons["Erneut versuchen"].firstMatch.tap()
        XCTAssertTrue(element("ofilter.failed").waitForNonExistence(timeout: 10), "failure goes away after the retry")
        XCTAssertTrue(text(Self.failedText).waitForNonExistence(timeout: 5))
        count("1 Treffer", "after the retry")
        shot("ms-5-erholt")
        milestoneMenu(nil, shot: "ms-menu-5-erholt")

        // The reset also leaves the failure state.
        try await rules(["milestones": ["status": 500]])
        reopenOverview()
        XCTAssertTrue(element("ofilter.failed").waitForExistence(timeout: 15))
        element("ofilter.reset").tap()
        XCTAssertTrue(element("ofilter.failed").waitForNonExistence(timeout: 5), "gone without a filter")
        XCTAssertTrue(card(s.export).waitForExistence(timeout: 5))
        XCTAssertFalse(text(Self.failedText).exists)
        shot("ms-6-zurueckgesetzt")
        milestoneMenu(Self.failedText, shot: "ms-menu-6-zurueckgesetzt")   // still not loaded: the menu keeps saying so
        try await rules([:])
        reopenOverview()
        XCTAssertTrue(card(s.export).waitForExistence(timeout: 10))
        milestoneMenu(nil, shot: "ms-menu-7-wieder-da")
    }

    /// A saved filter keeps who, milestone and due date, in both directions between the app and the web app.
    func testSavedFilterKeepsWhoMilestoneAndDue() async throws {
        let s = try await seed(cards: 3)
        openOverview(s.project)
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 20), "cards of the project")
        choose("who", "Mir"); choose("milestone", s.milestone); choose("due", "Überfällig")
        count("1 Treffer", "three menus")
        let name = "Meine Beta \(stamp)"
        choose("saved", "Aktuellen Filter speichern …")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "name prompt")
        XCTAssertTrue(alert.staticTexts["Der Filter steht auf allen deinen Geräten bereit."].exists)
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText(name)
        shot("5-speichern")
        alert.buttons["Sichern"].tap()

        var criteria: [String: Any] = [:]
        for _ in 0..<20 where criteria.isEmpty {
            try await Task.sleep(for: .milliseconds(250))
            let items = (try await call("GET", server + "/v1/filters") as? [String: Any])?["items"] as? [[String: Any]] ?? []
            criteria = items.first { $0["name"] as? String == name }?["criteria"] as? [String: Any] ?? [:]
        }
        XCTAssertEqual(criteria["assignee"] as? String, "me")
        XCTAssertNotNil(criteria["milestoneID"])
        XCTAssertEqual(criteria["due"] as? String, "overdue")

        element("ofilter.reset").tap()
        choose("saved", name)
        count("1 Treffer", "saved filter applied")
        XCTAssertEqual(element("ofilter.who").value as? String, "Mir")
        XCTAssertEqual(element("ofilter.milestone").value as? String, s.milestone)
        XCTAssertEqual(element("ofilter.due").value as? String, "Überfällig")
        shot("6-wieder-angewendet")

        // As the web app saves it: cards of nobody without a due date.
        let web = "Aus der Web-App \(stamp)"
        try await call("POST", server + "/v1/filters", body: ["name": web, "criteria": ["assignee": "none", "due": "none", "projectID": s.id]])
        reopenOverview()
        expandFilters()
        choose("saved", web)
        count("2 Treffer", "filter of the web app")
        XCTAssertTrue(card(s.export).waitForExistence(timeout: 5))
        XCTAssertFalse(card(s.login).exists)
        XCTAssertEqual(element("ofilter.who").value as? String, "Niemandem")
        XCTAssertEqual(element("ofilter.due").value as? String, "Ohne Frist")
        shot("7-aus-der-web-app")
    }

    /// Opens the menu of a chip, checks which of `lines` it shows (exactly `expected`), takes the picture and closes it
    /// again, or taps `then` in it.
    private func menu(_ chip: String, opened: String, lines: [String], shows expected: [String], shot name: String, then: String? = nil) {
        let button = element("ofilter.\(chip)")
        XCTAssertTrue(button.waitForExistence(timeout: 10), "chip \(chip)")
        for _ in 0..<2 where !button.isHittable { element("ofilter.chips").swipeLeft() }
        button.tap()
        XCTAssertTrue(app.buttons[opened].firstMatch.waitForExistence(timeout: 5), "menu \(chip) open")
        for line in lines {
            XCTAssertEqual(app.buttons[line].exists || app.collectionViews.staticTexts[line].exists, expected.contains(line),
                           "menu \(name): \(line)")
        }
        shot(name)
        if let then { app.buttons[then].firstMatch.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap() }   // the page title, outside the menu
        XCTAssertTrue(app.buttons[opened].firstMatch.waitForNonExistence(timeout: 5), "menu \(chip) closed")
    }

    func testSavedFiltersMenuSaysLoadingAndFailureAndReloads() async throws {
        let s = try await seed(cards: 3)
        let name = "Nur Offenes \(stamp)"
        let none = "Noch keine gespeicherten Filter", loading = "Gespeicherte Filter werden geladen …"
        let failed = "Gespeicherte Filter konnten nicht geladen werden", retry = "Erneut versuchen"
        func saved(_ expected: [String], _ picture: String, then: String? = nil) {
            menu("saved", opened: "Aktuellen Filter speichern …", lines: [none, loading, failed, retry, name], shows: expected,
                 shot: "gespeichert-\(picture)", then: then)
        }
        try await rules([:])
        openOverview(s.project)
        XCTAssertTrue(card(s.export).waitForExistence(timeout: 20), "cards of the project")
        saved([none], "0-wirklich-leer")   // loaded and empty: only now there are none
        try await call("POST", server + "/v1/filters", body: ["name": name, "criteria": ["status": "open", "projectID": s.id]])

        // Loading: before (overview opening), while (held), after (the saved filter).
        try await rules(["filters": ["hold": true]])
        reopenOverview()
        shot("gespeichert-laden-1-vorher")
        saved([loading], "laden-2-waehrend")
        try await rules([:])
        try await Task.sleep(for: .seconds(1))
        saved([name], "laden-3-nachher")

        // Failure: before (loading), while (message with retry), after "Erneut versuchen" (message gone).
        try await rules(["filters": ["hold": true]])
        reopenOverview()
        saved([loading], "fehler-1-vorher")
        try await rules(["filters": ["status": 500]])
        try await Task.sleep(for: .seconds(1))
        saved([failed, retry], "fehler-2-waehrend")
        try await rules([:])
        saved([failed, retry], "fehler-2b-erneut-tippen", then: retry)
        try await Task.sleep(for: .seconds(1))
        saved([name], "fehler-3-nachher")
    }

    func testPeopleInTheAssigneeMenuSayLoadingAndFailureAndReload() async throws {
        let s = try await seed(cards: 3)
        let person = "Alex Beispiel", loading = "Personen werden geladen …", failed = "Personen konnten nicht geladen werden"
        let retry = "Erneut versuchen"
        // The local server knows only this account, so the proxy answers with a second person.
        let people: [String: Any] = ["body": [["userID": UUID().uuidString, "displayName": person, "assignableTo": ["task"], "isMe": false] as [String: Any]]]
        func who(_ expected: [String], _ picture: String, then: String? = nil) {
            menu("who", opened: "Niemandem", lines: [loading, failed, retry, person], shows: expected, shot: "personen-\(picture)", then: then)
        }
        try await rules(["assignees": ["hold": true]])
        openOverview(s.project)
        shot("personen-laden-1-vorher")
        who([loading], "laden-2-waehrend")
        try await rules(["assignees": people])
        try await Task.sleep(for: .seconds(1))
        who([person], "laden-3-nachher")

        try await rules(["assignees": ["hold": true]])
        openOverview(s.project)   // a fresh start: the app keeps the people for a minute
        who([loading], "fehler-1-vorher")
        try await rules(["assignees": ["status": 500]])
        try await Task.sleep(for: .seconds(1))
        who([failed, retry], "fehler-2-waehrend")
        try await rules(["assignees": people])
        who([failed, retry], "fehler-2b-erneut-tippen", then: retry)
        try await Task.sleep(for: .seconds(1))
        who([person], "fehler-3-nachher")
    }

    func testEmptyStateStaysAboveTheKeyboardWhileTyping() async throws {
        let s = try await seed(cards: 3)
        openOverview(s.project)
        XCTAssertTrue(card(s.login).waitForExistence(timeout: 20), "cards of the project")
        let search = element("ofilter.search")
        search.tap()
        search.typeText("gibtesnicht")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "keyboard while typing")
        XCTAssertTrue(element("ofilter.empty").waitForExistence(timeout: 5))
        let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Ändere einen Filter")).firstMatch
        for part in [app.staticTexts["Keine Karte passt"].firstMatch, message, element("ofilter.reset")] {
            XCTAssertTrue(part.exists)
            XCTAssertLessThanOrEqual(part.frame.maxY, keyboard.frame.minY, "not covered by the keyboard: \(part.label)")
        }
        shot("tastatur-leer")
        element("ofilter.reset").tap()
        XCTAssertTrue(element("ofilter.empty").waitForNonExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "reset closes the keyboard")
    }

    func testHintAboutUnsearchedCardsAppearsAndGoesAway() async throws {
        let s = try await seed(cards: 201)
        openOverview(s.project)
        XCTAssertTrue(card("Füllkarte").waitForExistence(timeout: 30), "cards of the project")
        XCTAssertFalse(element("ofilter.incomplete").exists, "no hint without a filter")
        shot("200-1-vorher")
        choose("status", "Offen")
        XCTAssertTrue(element("ofilter.incomplete").waitForExistence(timeout: 5), "says that not everything is searched")
        count("200 Treffer", "only the loaded cards")
        shot("200-2-hinweis")
        element("ofilter.reset").tap()
        XCTAssertTrue(element("ofilter.incomplete").waitForNonExistence(timeout: 5), "hint goes away with the filter")
        shot("200-3-zurueckgesetzt")

        // The project shrinks to what the server hands out: the filter stays, the hint goes.
        choose("status", "Offen")
        XCTAssertTrue(element("ofilter.incomplete").waitForExistence(timeout: 5))
        try await call("DELETE", server + "/v1/tasks/\(s.filler)")
        reopenOverview()
        count("200 Treffer", "all cards are searched now")
        XCTAssertTrue(element("ofilter.incomplete").waitForNonExistence(timeout: 10), "hint goes away when everything is loaded")
        shot("200-4-alles-geladen")
    }
}
