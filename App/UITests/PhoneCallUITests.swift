import XCTest

/// The call screen in the real app, driven by the real `PhoneCall` against the debug test double
/// (`TODO_DEBUG_PHONE_PREVIEW`, no server, no microphone). The server part is card 47829A7A.
final class PhoneCallUITests: XCTestCase {
    private func launch(_ scene: String, dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_PHONE_PREVIEW"] = scene
        app.launchEnvironment["TODO_DEBUG_PHONE_DARK"] = dark ? "1" : "0"
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testAnswerSaveAndHangUp() {
        for dark in [false, true] {
            let mode = dark ? "dunkel" : "hell"
            let app = launch("run", dark: dark)
            XCTAssertTrue(app.buttons["phone.option.A"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.descendants(matching: .any)["phone.badge"].exists)
            shot(app, "1-frage-\(mode)")
            app.buttons["phone.option.A"].tap()
            XCTAssertTrue(app.buttons["phone.yes"].waitForExistence(timeout: 5))
            shot(app, "2-rueckfrage-\(mode)")
            app.buttons["phone.yes"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["phone.saved"].waitForExistence(timeout: 5))
            shot(app, "3-gespeichert-\(mode)")
            app.buttons["Gespräch beenden"].tap()
            XCTAssertTrue(app.buttons["phone.done"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.descendants(matching: .any)["phone.summary"].exists)
            shot(app, "4-zusammenfassung-\(mode)")
            app.terminate()
        }
    }

    func testOtherStates() {
        for scene in ["connecting", "warning", "failure"] {
            for dark in [false, true] {
                let app = launch(scene, dark: dark)
                XCTAssertTrue(app.staticTexts["Gespräch"].waitForExistence(timeout: 20))
                if scene == "warning" { XCTAssertTrue(app.buttons["phone.option.A"].waitForExistence(timeout: 5)) }
                if scene == "failure" { XCTAssertTrue(app.buttons["phone.done"].waitForExistence(timeout: 5)) }
                shot(app, "\(scene)-\(dark ? "dunkel" : "hell")")
                app.terminate()
            }
        }
    }
}
