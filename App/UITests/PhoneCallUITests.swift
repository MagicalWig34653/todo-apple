import XCTest

/// The call from the #brain screen in the real app, driven by the real `PhoneCall` against the debug test double
/// (`TODO_DEBUG_PHONE_PREVIEW`, no server, no microphone). The server part is card 47829A7A.
/// Light or dark comes from the simulator (`simctl ui <id> appearance`); run once per appearance.
final class PhoneCallUITests: XCTestCase {
    private func launch(_ scene: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_PHONE_PREVIEW"] = scene
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 1) // let sheets and alerts settle
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func call(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["brain.call"].waitForExistence(timeout: 30))
        app.buttons["brain.call"].tap()
        XCTAssertTrue(app.buttons["phone.consent.accept"].waitForExistence(timeout: 5))
        app.buttons["phone.consent.accept"].tap()
    }

    /// R3-1: two phone handsets side by side, one without text. Both header buttons carry their own text and symbol.
    func testHeaderButtonsAreTold() {
        let app = launch("run")
        let talk = app.buttons["brain.call"], list = app.buttons["calls.open"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        XCTAssertTrue(list.exists)
        XCTAssertTrue(talk.staticTexts["Gespräch"].exists, "talk button shows its words")
        XCTAssertTrue(list.staticTexts["Anrufe"].exists, "list button shows its word, not a bare handset")
        XCTAssertFalse(list.images["phone"].exists, "the list must not use the same handset as the talk button")
        XCTAssertFalse(list.images["phone.fill"].exists)
        XCTAssertLessThan(talk.frame.maxX, list.frame.minX + 1, "no overlap")
    }

    func testAnswerSaveAndHangUp() {
        let app = launch("run")
        XCTAssertTrue(app.buttons["brain.call"].waitForExistence(timeout: 30))
        shot(app, "01-brain")
        app.buttons["brain.call"].tap()
        XCTAssertTrue(app.buttons["phone.consent.accept"].waitForExistence(timeout: 5))
        shot(app, "02-einwilligung")
        app.buttons["phone.consent.accept"].tap()
        XCTAssertTrue(app.buttons["phone.option.A"].waitForExistence(timeout: 10))
        shot(app, "03-frage")
        app.buttons["phone.option.A"].tap()
        XCTAssertTrue(app.buttons["phone.yes"].waitForExistence(timeout: 5))
        shot(app, "04-rueckfrage")
        app.buttons["phone.yes"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["phone.saved"].waitForExistence(timeout: 5))
        shot(app, "05-gespeichert")
        app.buttons["Stumm schalten"].tap()
        shot(app, "06-stumm")
        app.buttons["Tastatur. Antwort tippen, das Gespräch läuft weiter."].tap()
        // A fresh simulator shows the system's keyboard introduction once.
        for title in ["Continue", "Fortfahren"] where app.buttons[title].exists { app.buttons[title].tap() }
        shot(app, "07-tastatur")
        app.buttons["Gespräch beenden"].tap()
        XCTAssertTrue(app.buttons["phone.done"].waitForExistence(timeout: 10))
        shot(app, "08-zusammenfassung")
    }

    func testCallStates() {
        for (scene, name) in [("connecting", "10-verbinden"), ("speaking", "11-spricht"), ("waiting", "12-moment"),
                              ("warning", "13-warnung"), ("kubus", "14-kubus"), ("limit", "15-grenze")] {
            let app = launch(scene)
            call(app)
            let wanted = scene == "limit" ? app.buttons["phone.done"] : scene == "connecting" ? app.staticTexts["phone.status"] : app.buttons["phone.option.A"]
            XCTAssertTrue(wanted.waitForExistence(timeout: 10))
            shot(app, name)
            if scene == "limit" {
                app.buttons["phone.done"].tap()
                XCTAssertTrue(app.descendants(matching: .any)["brain.phoneLimit"].waitForExistence(timeout: 5))
                shot(app, "16-grenze-brain")
            }
            app.terminate()
        }
    }

    func testLimitIsShownBeforeAnyCall() {
        let app = launch("limit-before")
        XCTAssertTrue(app.descendants(matching: .any)["brain.phoneLimit"].waitForExistence(timeout: 30))
        shot(app, "20-grenze-vorab")
    }

    /// Concept Z2 (card 691C652C): after connecting the call only listens; the open questions are one tap away.
    func testAfterConnectingTheCallListens() {
        let app = launch("listening")
        call(app)
        XCTAssertTrue(app.buttons["phone.agenda.start"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["phone.option.A"].exists, "no question unasked")
        shot(app, "24-zuhoeren")
    }

    /// Free question: the heard sentence and the answer, also for an order, a refusal and a miss.
    /// Light and dark come from the simulator (`simctl ui … appearance`).
    func testFreeAnswerIsShown() {
        for (scene, name) in [("answer", "21-antwort"), ("order", "25-auftrag"), ("blocked", "26-abgelehnt"), ("notfound", "27-nichts-gefunden")] {
            let app = launch(scene)
            call(app)
            XCTAssertTrue(app.staticTexts["phone.answer.text"].waitForExistence(timeout: 10), scene)
            XCTAssertTrue(app.staticTexts["phone.asked"].exists, scene)
            shot(app, name)
            app.terminate()
        }
    }

    func testTheAnswerTakesTheEntrysPlaceUntilTheWayBack() {
        let app = launch("answerback")
        call(app)
        XCTAssertTrue(app.buttons["phone.answer.back"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["phone.option.A"].exists)
        shot(app, "28-antwort-statt-frage")
        app.buttons["phone.answer.back"].tap()
        XCTAssertTrue(app.buttons["phone.option.A"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["phone.answer.text"].exists)
    }

    func testStartFailures() {
        for (scene, name) in [("notallowed", "17-ohne-recht"), ("unreachable", "18-keine-verbindung"), ("failure", "19-server-alt")] {
            let app = launch(scene)
            call(app)
            XCTAssertTrue(app.buttons["phone.write"].waitForExistence(timeout: 10))
            XCTAssertEqual(app.buttons["phone.retry"].exists, scene == "unreachable")
            shot(app, name)
            app.terminate()
        }
    }

    /// Karte AB95EE20: each reason has its own title; every failure screen offers the same two ways (retry where it can help, write).
    func testNewStartFailureSheets() {
        for (scene, name, title, retry) in [("refused", "20-start-abgelehnt", "Gespräch nicht gestartet", true),
                                            ("streamblocked", "21-stimme-kommt-nicht-durch", "Stimme kommt nicht durch", true),
                                            ("signedout", "22-nicht-angemeldet", "Nicht mehr angemeldet", false),
                                            ("provider", "23-sprachdienst", "Sprachdienst nicht erreichbar", true)] {
            let app = launch(scene)
            call(app)
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 40), "\(scene): title")
            XCTAssertEqual(app.buttons["phone.retry"].exists, retry, scene)
            // Signed out nothing can be written, so that sheet only closes.
            XCTAssertEqual(app.buttons["phone.write"].exists, scene != "signedout", "\(scene): write")
            XCTAssertEqual(app.buttons["phone.done"].exists, scene == "signedout", "\(scene): done")
            shot(app, name)
            app.terminate()
        }
    }
}
