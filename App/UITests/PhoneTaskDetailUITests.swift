import UIKit
import XCTest

/// Card 5A6D2F68: on the iPhone a task looks and reads like the card of the web app's phone view.
/// Runs through `scripts/ui-tests.sh` with `TODO_UITEST_TASK_DETAIL=1` (cards of `scripts/seed-task-detail.py`).
/// Pictures go to `TODO_TOUR_OUT`.
@MainActor
final class PhoneTaskDetailUITests: XCTestCase {
    private var app: XCUIApplication!
    private var cards: [String: String] = [:]

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let json = env["TODO_UITEST_CARDS"] else {
            throw XCTSkip("needs TODO_UITEST_TASK_DETAIL=1 (scripts/ui-tests.sh)")
        }
        cards = try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    private var title: XCUIElement { app.descendants(matching: .any)["task.title"].firstMatch }

    /// Opens a card by tapping it, the way a person does.
    private func open(_ name: String) {
        app.launch()
        let search = app.tabBars.buttons["Suche"]
        XCTAssertTrue(search.waitForExistence(timeout: 30), "signed in")
        search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText(name + "\n")
        // The hit is a row button or a plain text, never the field that was just typed into.
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %d OR elementType == %d) AND label CONTAINS %@",
            XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue, name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "search result")
        row.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the card")
    }

    private func shoot(_ name: String) {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
    }

    /// One picture per screen, down to `count` screens or until scrolling changes nothing below the status bar.
    private func pages(_ name: String, _ count: Int) async throws {
        var last: Data?
        for page in 1...count {
            let screen = XCUIScreen.main.screenshot().image
            let below = screen.cgImage?.cropping(to: CGRect(x: 0, y: 200, width: screen.cgImage?.width ?? 0, height: (screen.cgImage?.height ?? 200) - 260))
            let content = below.flatMap { UIImage(cgImage: $0).pngData() }
            if content != nil, content == last { return }
            last = content
            shoot("\(name)-\(page)")
            app.swipeUp(velocity: .slow)
            try await Task.sleep(for: .seconds(1))
        }
    }

    /// Scrolls until the element can be tapped, first further down the page, then back up.
    private func scroll(to element: XCUIElement) {
        for _ in 0..<12 where !element.isHittable { app.swipeUp() }
        for _ in 0..<24 where !element.isHittable { app.swipeDown() }
    }

    private func turns(_ element: XCUIElement, _ value: String) -> Bool {
        let change = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter.wait(for: [change], timeout: 15) == .completed
    }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        let (_, response) = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(look)")))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
    }

    func testTappingATaskShowsTheCardOfTheWebApp() async throws {
        try await appearance("light")
        open("Einladungen")
        try await Task.sleep(for: .seconds(3))
        XCTAssertTrue(app.buttons["task.id"].exists, "card id under the title")
        XCTAssertTrue(app.buttons["A5"].exists, "the waiting question is answered right there")
        XCTAssertTrue(app.buttons["card.moreFields"].exists, "further fields wait behind one key")
        XCTAssertFalse(app.descendants(matching: .any)["task.repeat.menu"].exists, "repeat only behind \"Weitere Felder\"")
        XCTAssertTrue(app.buttons["question.withdraw"].exists, "a waiting question can be withdrawn")
        XCTAssertTrue(app.descendants(matching: .any)["task.gallery"].firstMatch.exists, "the pictures, large, like the web app")
        XCTAssertTrue(app.staticTexts["Jemand"].exists, "who reported the latest note")
        // What VoiceOver would not be able to name is listed in the log.
        try app.performAccessibilityAudit(for: .sufficientElementDescription) { issue in
            print("AUDIT \(issue.compactDescription): \(issue.element?.debugDescription.prefix(200) ?? "?")")
            return true
        }
        app.buttons["Mehr"].firstMatch.tap()
        try await Task.sleep(for: .seconds(1))
        shoot("app-light-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        try await Task.sleep(for: .seconds(1))
        try await pages("app-light-rich", 5)
        for _ in 0..<8 where !app.buttons["card.moreFields"].isHittable { app.swipeDown() }
        app.buttons["card.moreFields"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["task.repeat.menu"].waitForExistence(timeout: 10))
        try await pages("app-light-rich-more", 3)
        let history = app.buttons["Verlauf"]
        for _ in 0..<8 where !history.isHittable { app.swipeDown() }
        history.tap()
        XCTAssertTrue(history.isSelected)
        let raw = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "(task|question|review|progress|criterion|agent|comment)\\.[a-z_]+"))
        XCTAssertEqual(raw.count, 0, "the history says what happened in words")
        for heading in ["Fragen und Antworten", "Offen, noch keine Antwort.", "Ereignisse der Karte"] {
            XCTAssertTrue(app.staticTexts[heading].exists, heading)
        }
        try await pages("app-light-rich-history", 2)
    }

    /// Project and status are there once each, and that one place also changes them.
    func testProjectAndStatusAppearOnce() async throws {
        try await appearance("light")
        open("Einladungen")
        let status = app.buttons["task.statusPill"]
        XCTAssertTrue(status.waitForExistence(timeout: 10), "status is chosen under the title")
        XCTAssertTrue(app.buttons["card.project"].exists, "the project is chosen at the top")
        scroll(to: app.buttons["card.moreFields"])
        app.buttons["card.moreFields"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["task.repeat.menu"].waitForExistence(timeout: 10))
        for heading in ["Projekt", "Status", "Details"] {
            XCTAssertFalse(app.scrollViews.staticTexts[heading].exists, "no second \(heading)")
        }
        scroll(to: status)
        status.tap()
        app.buttons["In Arbeit"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'task.statusPill' AND (label CONTAINS 'In Arbeit' OR value CONTAINS 'In Arbeit')")).firstMatch.waitForExistence(timeout: 10))
        status.tap()
        app.buttons["Offen"].firstMatch.tap()
        let back = NSPredicate(format: "identifier == 'task.statusPill' AND (label CONTAINS 'Offen' OR value CONTAINS 'Offen')")
        XCTAssertTrue(app.buttons.matching(back).firstMatch.waitForExistence(timeout: 10), "open again")
    }

    /// The web app's "Zum geplanten Start automatisch beginnen": allowed and taken back on the card.
    func testAutomaticStartIsAllowedAndTakenBack() async throws {
        try await appearance("light")
        open("Einladungen")
        scroll(to: app.buttons["card.moreFields"])
        app.buttons["card.moreFields"].tap()
        let toggle = app.switches["card.autostart"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "the switch behind \"Weitere Felder\"")
        scroll(to: toggle)
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertTrue(toggle.isEnabled, "planned start and bound folder")
        shoot("app-autostart-off")
        // The switch itself sits at the trailing edge of the row.
        let knob = toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        knob.tap()
        XCTAssertTrue(turns(toggle, "1"), "allowed")
        shoot("app-autostart-on")
        XCTAssertTrue(app.staticTexts["task.planned"].exists, "the planned start the switch belongs to")
        // Read again from the server: it was stored, not only shown.
        app.terminate()
        open("Einladungen")
        scroll(to: app.buttons["card.moreFields"])
        app.buttons["card.moreFields"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        scroll(to: toggle)
        XCTAssertTrue(turns(toggle, "1"), "still allowed")
        knob.tap()
        XCTAssertTrue(turns(toggle, "0"), "taken back")
        // Without a planned start there is nothing to start: the line goes and the switch says why.
        let remove = app.buttons["task.planned.remove"]
        for _ in 0..<8 where !remove.isHittable { app.swipeDown() }
        remove.tap()
        XCTAssertTrue(app.staticTexts["task.planned"].waitForNonExistence(timeout: 10))
        scroll(to: toggle)
        XCTAssertFalse(toggle.isEnabled)
        XCTAssertTrue(app.staticTexts["Zuerst einen Start mit Uhrzeit planen."].exists)
    }

    /// VoiceOver names every control, says which subtask a check key belongs to, and the card is there quickly.
    func testVoiceOverNamesAndSpeed() async throws {
        try await appearance("light")
        let started = Date()
        open("Einladungen")
        XCTAssertTrue(app.buttons["card.moreFields"].waitForExistence(timeout: 20))
        print("SPEED launch to card \(Date().timeIntervalSince(started))")
        try await Task.sleep(for: .seconds(2))
        func audit() throws {
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait]) { issue in
                print("AUDIT \(issue.compactDescription): \(issue.element?.debugDescription.prefix(300) ?? "?")")
                return issue.element == nil
            }
        }
        try audit()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Fortschritt'")).firstMatch.exists, "progress has a name")
        let sub = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Entwurf an die Druckerei' AND label CONTAINS 'erledigt'")).firstMatch
        for _ in 0..<8 where !sub.exists { app.swipeUp() }
        XCTAssertTrue(sub.exists, "the check key names its subtask")
        try audit()
        // From the list to the card again, without the app start: this is what a person waits for.
        app.buttons["Fertig"].firstMatch.tap()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %d OR elementType == %d) AND label CONTAINS %@",
            XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue, "Einladungen")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let tapped = Date()
        row.tap()
        XCTAssertTrue(app.buttons["card.moreFields"].waitForExistence(timeout: 10))
        let seconds = Date().timeIntervalSince(tapped)
        print("SPEED tap to card \(seconds)")
        XCTAssertLessThan(seconds, 5)
    }

    func testDarkAndLargestText() async throws {
        try await appearance("dark")
        open("Einladungen")
        try await Task.sleep(for: .seconds(3))
        try await pages("app-dark-rich", 5)
        app.terminate()
        open("Getränke")
        try await Task.sleep(for: .seconds(3))
        try await pages("app-dark-review", 3)
        app.terminate()
        open("Zelt")
        try await Task.sleep(for: .seconds(2))
        try await pages("app-dark-bare", 2)
        app.terminate()
        open("Einladungen")
        app.buttons["card.moreFields"].tap()
        try await pages("app-dark-rich-more", 3)
        let history = app.buttons["Verlauf"]
        for _ in 0..<8 where !history.isHittable { app.swipeDown() }
        history.tap()
        try await pages("app-dark-rich-history", 2)
        app.terminate()
        try await appearance("light")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        open("Einladungen")
        try await Task.sleep(for: .seconds(3))
        let width = app.windows.firstMatch.frame.width
        for page in 1...12 {
            for button in app.buttons.allElementsBoundByIndex where button.exists && button.isHittable {
                XCTAssertLessThanOrEqual(button.frame.maxX, width + 1, "\(button.label) off the screen")
            }
            shoot("app-large-rich-\(page)")
            app.swipeUp()
            try await Task.sleep(for: .seconds(1))
        }
        scroll(to: app.buttons["card.moreFields"])
        app.buttons["card.moreFields"].tap()
        try await Task.sleep(for: .seconds(2))
        try await pages("app-large-rich-more", 14)
        scroll(to: app.buttons["Verlauf"])
        app.buttons["Verlauf"].tap()
        try await pages("app-large-rich-history", 6)
        app.terminate()
        open("Getränke")
        try await Task.sleep(for: .seconds(3))
        try await pages("app-large-review", 8)
        app.terminate()
        open("Zelt")
        try await Task.sleep(for: .seconds(2))
        try await pages("app-large-bare", 6)
    }

    /// At the largest text size the two add keys of "Anhänge" go below each other instead of breaking words letter by letter.
    func testLargestTextKeepsTheAttachmentsReadable() async throws {
        try await appearance("light")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        open("Einladungen")
        // "Details": the status key goes below its label instead of breaking "Offen" letter by letter.
        let status = app.buttons["task.statusPill"]
        XCTAssertTrue(status.waitForExistence(timeout: 10), "the status key under the title")
        XCTAssertLessThanOrEqual(status.frame.maxX, app.windows.firstMatch.frame.width + 1)
        // The paper clips of the chats carry the same words.
        func key(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label == %@ AND NOT identifier BEGINSWITH 'chat.'", label)).firstMatch
        }
        let photo = key("Foto hinzufügen"), file = key("Datei hinzufügen")
        // The section is lazy: its keys exist only once it is near the screen.
        for _ in 0..<24 where !(file.exists && photo.exists) { app.swipeUp() }
        XCTAssertTrue(photo.exists && file.exists, "both add keys")
        XCTAssertGreaterThanOrEqual(file.frame.minY, photo.frame.maxY - 1, "one below the other")
    }

    /// Loading, a failing server and no connection, forced by the test proxy (scripts/selection-proxy.py).
    func testLoadingErrorAndOffline() async throws {
        let env = ProcessInfo.processInfo.environment
        let proxy = try XCTUnwrap(env["TODO_UITEST_DELAY_PROXY"], "run through scripts/ui-tests.sh")
        func rules(_ json: String) async throws {
            var request = URLRequest(url: try XCTUnwrap(URL(string: "\(proxy)/__control")))
            request.httpMethod = "POST"
            request.httpBody = Data(json.utf8)
            _ = try await URLSession.shared.data(for: request)
        }
        try await appearance("light")
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        for (name, card, rule) in [("loading", "Einladungen", #"{"all": {"delay": 15}}"#),
                                   ("error", "Getränke", #"{"all": {"status": 500, "body": {}}}"#),
                                   ("offline", "Zelt", #"{"all": {"drop": true}}"#)] {
            try await rules("{}")
            app.launch()
            app.tabBars.buttons["Suche"].tap()
            let field = app.searchFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 15))
            field.tap()
            field.typeText(card + "\n")
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %d OR elementType == %d) AND label CONTAINS %@",
                XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue, card)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 20), "search result")
            try await rules(rule)
            row.tap()
            try await Task.sleep(for: .seconds(4))
            shoot("app-light-state-\(name)-1")
            app.swipeUp()
            try await Task.sleep(for: .seconds(1))
            shoot("app-light-state-\(name)-2")
            app.terminate()
        }
        try await rules("{}")
    }

    /// What waits for a decision is there as soon as the card's context is, and stays while the rest is still loading.
    func testReviewIsThereWhileTheRestLoads() async throws {
        let proxy = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"], "run through scripts/ui-tests.sh")
        func rules(_ json: String) async throws {
            var request = URLRequest(url: try XCTUnwrap(URL(string: "\(proxy)/__control")))
            request.httpMethod = "POST"
            request.httpBody = Data(json.utf8)
            _ = try await URLSession.shared.data(for: request)
        }
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        try await rules(#"{"task-planning": {"delay": 40}}"#)
        open("Getränke")
        let accept = app.buttons["review.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 15), "the review is there before the planning has arrived")
        XCTAssertFalse(app.buttons["card.moreFields"].exists, "nothing to edit before the fields have arrived")
        XCTAssertTrue(app.buttons["card.moreFields"].waitForExistence(timeout: 60), "the rest follows")
        XCTAssertTrue(accept.exists, "and the review stays")
        try await rules("{}")
    }

    func testBareAndReviewCardInLight() async throws {
        try await appearance("light")
        open("Zelt")
        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(app.buttons["Freigeben"].exists)
        try await pages("app-light-bare", 2)
        app.terminate()
        open("Getränke")
        try await Task.sleep(for: .seconds(3))
        try await pages("app-light-review", 3)
    }
}
