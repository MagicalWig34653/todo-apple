import XCTest

/// Card 622FE789: the system tab bar with the day meter and the talk key above it (`tabViewBottomAccessory` from iOS 26).
/// Real views on the debug test double (`TODO_DEBUG_PHONE_PREVIEW=entry-online`, no server, no microphone).
final class DeviceBarUITests: XCTestCase {
    private func launch(environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        for (key, value) in environment { app.launchEnvironment[key] = value }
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
        for name in ["Für dich", "Aufgaben", "Projekte", "Suche"] {
            XCTAssertTrue(app.buttons[name].firstMatch.exists, name)
        }
        XCTAssertTrue(app.descendants(matching: .any)["day.meter"].firstMatch.exists, "today's progress sits above the bar")
        XCTAssertEqual(talk.label, "Mit dem Brain sprechen")
        XCTAssertGreaterThanOrEqual(talk.frame.width, 44)
        XCTAssertGreaterThanOrEqual(talk.frame.height, 44)
        XCTAssertLessThan(talk.frame.maxY, app.buttons["Projekte"].firstMatch.frame.minY + 1, "above the tabs")
        shot(app, "bar")
    }

    /// Nobody can see that the key also reacts to holding, so the row says it until the key was held once.
    func testHoldHintStandsUntilTheKeyWasHeld() {
        let app = launch(environment: ["TODO_DEBUG_TALK_RESET": "1"])
        let talk = app.buttons["phone.entry"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        let hint = app.staticTexts["Halten: Sprachnachricht"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "the hold gesture is announced")
        shot(app, "hold-hint")
        talk.press(forDuration: 1.5)
        let decline = app.buttons["voice.consent.decline"]
        XCTAssertTrue(decline.waitForExistence(timeout: 5))
        decline.tap()
        XCTAssertTrue(talk.waitForExistence(timeout: 5))
        XCTAssertFalse(hint.waitForExistence(timeout: 2), "learned: the ticks are back")
        shot(app, "hold-hint-gone")
    }

    /// Tapping and holding ask for consent with the same kind of key (finding B7): black on light, not an orange field.
    func testBothConsentsUseTheSameKey() throws {
        let app = launch()
        let talk = app.buttons["phone.entry"]
        XCTAssertTrue(talk.waitForExistence(timeout: 30))
        talk.press(forDuration: 1.5)
        let held = app.buttons["voice.consent.accept"]
        XCTAssertTrue(held.waitForExistence(timeout: 5))
        shot(app, "hold-consent-key")
        let heldSpread = try colourSpread(held)
        app.buttons["voice.consent.decline"].tap()
        XCTAssertTrue(talk.waitForExistence(timeout: 5))
        talk.tap()
        let tapped = app.buttons["phone.consent.accept"]
        XCTAssertTrue(tapped.waitForExistence(timeout: 5))
        shot(app, "tap-consent-key")
        XCTAssertLessThan(try colourSpread(tapped), 40, "the tap consent has a neutral key")
        XCTAssertLessThan(heldSpread, 40, "and so has the hold consent")
        XCTAssertGreaterThan(try brightest(tapped), 200, "white words on the black key, not dark ones")
    }

    /// The lightest pixel in the middle of the element: the words on a dark key.
    private func brightest(_ element: XCUIElement) throws -> Int {
        let image = try XCTUnwrap(element.screenshot().image.cgImage)
        let middle = try XCTUnwrap(image.cropping(to: CGRect(x: image.width / 4, y: image.height / 4,
                                                             width: image.width / 2, height: image.height / 2)))
        var pixels = [UInt8](repeating: 0, count: middle.width * middle.height * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: middle.width, height: middle.height, bitsPerComponent: 8,
                                              bytesPerRow: middle.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(middle, in: CGRect(x: 0, y: 0, width: middle.width, height: middle.height))
        return stride(from: 0, to: pixels.count, by: 4).map { Int(pixels[$0 + 1]) }.max() ?? 0
    }

    /// Difference between the strongest and weakest channel of the element's average colour: 0 for black, white and grey.
    private func colourSpread(_ element: XCUIElement) throws -> Int {
        Thread.sleep(forTimeInterval: 1)
        let image = try XCTUnwrap(element.screenshot().image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let channels = pixel[0..<3].map(Int.init)
        return channels.max()! - channels.min()!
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
