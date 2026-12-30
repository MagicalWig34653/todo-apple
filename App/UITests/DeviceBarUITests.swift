import XCTest

/// Card 622FE789: the system tab bar with the day meter and the talk key above it (`tabViewBottomAccessory` from iOS 26).
/// Real views on the debug test double (`TODO_DEBUG_PHONE_PREVIEW=entry-online`, no server, no microphone).
final class DeviceBarUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_PHONE_PREVIEW"] = "entry-online"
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

    func testBarHasFourPlacesTheDayMeterAndTheTalkKey() {
        let app = launch()
        let talk = app.buttons["phone.entry"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        for name in ["Übersicht", "Für dich", "Aufgaben", "Projekte", "Suche"] {
            XCTAssertTrue(app.buttons[name].firstMatch.exists, name)
        }
        XCTAssertTrue(app.descendants(matching: .any)["day.meter"].firstMatch.exists, "today's progress sits above the bar")
        XCTAssertEqual(talk.label, "Mit dem Brain sprechen")
        XCTAssertGreaterThanOrEqual(talk.frame.width, 44)
        XCTAssertGreaterThanOrEqual(talk.frame.height, 44)
        XCTAssertLessThan(talk.frame.maxY, app.buttons["Projekte"].firstMatch.frame.minY + 1, "above the tabs")
        shot(app, "bar")
    }

    func testTapOpensTheConversationAndHoldRecordsAVoiceMessage() {
        let app = launch()
        let talk = app.buttons["phone.entry"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        talk.press(forDuration: 1.5)
        // No consent yet: holding the key asks for it, the same sheet as in #brain.
        let decline = app.buttons["voice.consent.decline"]
        XCTAssertTrue(decline.waitForExistence(timeout: 5), "holding records a voice message")
        shot(app, "hold-consent")
        decline.tap()
        XCTAssertTrue(talk.waitForExistence(timeout: 5))
        talk.tap()
        XCTAssertTrue(app.buttons["phone.consent.accept"].waitForExistence(timeout: 5), "a tap opens the conversation")
    }
}
