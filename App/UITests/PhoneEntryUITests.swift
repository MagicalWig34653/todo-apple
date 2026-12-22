import XCTest

/// Card 18ADA170 ("Erstmal ist die Funktion komplett versteckt"): the entry "Mit dem Brain sprechen" is fixed above the
/// tabs and on every open question; without the right, with the monthly limit reached or with the Mac offline it says why
/// instead of disappearing. Real views on the debug test double (`TODO_DEBUG_PHONE_PREVIEW=entry*`, no server, no microphone).
/// Light or dark comes from the simulator (`simctl ui <id> appearance`); run once per appearance.
final class PhoneEntryUITests: XCTestCase {
    private func launch(_ scene: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_PHONE_PREVIEW"] = scene
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testEntryIsFixedAboveTheTabsAndSaysThatTheMacIsOffline() {
        let app = launch("entry")
        let entry = app.buttons["phone.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        // The server-less debug host reports that the server is unreachable; that alert would cover the key.
        let dismiss = app.alerts.buttons["OK"]
        if dismiss.waitForExistence(timeout: 5) { dismiss.tap() }
        XCTAssertTrue(entry.isHittable)
        XCTAssertEqual(entry.label, "Mit dem Brain sprechen")
        XCTAssertLessThan(entry.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "above the tab bar")
        let note = any(app, "phone.entry.note")
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertTrue(note.label.contains("Mac offline"), note.label)
        shot(app, "01-leiste-mac-offline")
        // Still there after switching the tab.
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 5))
    }

    func testTheEntryOpensTheConsentAndThenTheConversation() {
        let app = launch("entry-online")
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 30))
        XCTAssertFalse(any(app, "phone.entry.note").exists, "Mac online and room left: no line under the button")
        shot(app, "02-leiste-bereit")
        app.buttons["phone.entry"].tap()
        XCTAssertTrue(app.buttons["phone.consent.accept"].waitForExistence(timeout: 5))
        shot(app, "03-einwilligung")
        app.buttons["phone.consent.accept"].tap()
        XCTAssertTrue(app.buttons["phone.option.A"].waitForExistence(timeout: 10), "the conversation screen opens")
        XCTAssertTrue(app.staticTexts["Frage · 1 von 3"].exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 von 3'")).count > 0)
        shot(app, "04-gespraech")
    }

    func testOpenQuestionTalksAboutExactlyThisQuestion() {
        let app = launch("entry-question")
        let talk = app.buttons["phone.entry.question"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        XCTAssertEqual(talk.label, "Mit dem Brain über diese Frage sprechen")
        let question = "Sollen wir die alten Sync-Pfade jetzt entfernen?"
        XCTAssertTrue(app.staticTexts[question].exists, "the card shows the question")
        shot(app, "05-frage-mit-knopf")
        talk.tap()
        XCTAssertTrue(app.buttons["phone.consent.accept"].waitForExistence(timeout: 5))
        app.buttons["phone.consent.accept"].tap()
        XCTAssertTrue(app.buttons["phone.option.A"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 von 1'")).count > 0, "an agenda of this one question")
        XCTAssertTrue(app.staticTexts[question].exists, "the conversation is about the tapped question")
        shot(app, "06-gespraech-zur-frage")
    }

    func testWithoutTheRightTheEntryExplainsInsteadOfHiding() {
        let app = launch("entry-notallowed")
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 30))
        let note = any(app, "phone.entry.note")
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertTrue(note.label.contains("Nicht freigeschaltet"), note.label)
        shot(app, "07-ohne-freigabe-leiste")
        app.buttons["phone.entry"].tap()
        let text = any(app, "phone.entry.explain")
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertTrue(text.label.contains("Lino kann Gespräche für dich freischalten"), text.label)
        shot(app, "08-ohne-freigabe-erklaerung")
        XCTAssertTrue(app.buttons["phone.entry.write"].exists)
        XCTAssertFalse(app.buttons["phone.consent.accept"].exists, "no call is started")
    }

    func testLimitReachedIsTextOnlyWithTheAmountAndWhoRaisesIt() {
        let app = launch("entry-limitreached")
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 30))
        XCTAssertTrue(any(app, "phone.entry.note").waitForExistence(timeout: 5))
        XCTAssertTrue(any(app, "phone.entry.note").label.contains("Monatsgrenze erreicht"))
        app.buttons["phone.entry"].tap()
        let text = any(app, "phone.entry.explain")
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertTrue(text.label.contains("5 € von 5 €") && text.label.contains("Kim"), text.label)
        shot(app, "09-deckel-erreicht")
    }

    func testNoRouteSaysThatTheServerIsNotSetUp() {
        let app = launch("entry-noroute")
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 30))
        app.buttons["phone.entry"].tap()
        XCTAssertTrue(any(app, "phone.entry.explain").waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "phone.entry.explain").label, "Auf dem Server fehlt der Zugang zu OpenAI. Lino kann das einrichten. Bis dahin kannst du schreiben.",
                       "one cause, not a second guess about the monthly limit")
        shot(app, "10-nicht-eingerichtet")
    }

    func testLimitOfZeroSaysThatNothingIsFreeInsteadOfZeroOfZero() {
        let app = launch("entry-limitzero")
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 30))
        app.buttons["phone.entry"].tap()
        let text = any(app, "phone.entry.explain")
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertTrue(text.label.contains("steht auf 0 €"), text.label)
        XCTAssertFalse(text.label.contains("0 € von 0 €"), text.label)
        shot(app, "11-grenze-null")
    }
}
