import XCTest

/// Card E0BAE513: bundled deletion requests in "Für dich". Real app against a real backend seeded by
/// `LiveBundleSeed.testSeedDeletionBundles` (42 attachments on "Startseite"). Opens the list, unticks two, one tap deletes
/// the other 40, the outcome stays on the card and the two stay open as a bundle. Consumes the requests: runs only with
/// `TODO_UITEST_DECIDE=1`. Env: `TODO_UITEST_SERVER`, `TODO_UITEST_TOKEN`; optional `TODO_TOUR_LOOK` (`dunkel` = dark) and
/// `TODO_TOUR_OUT` (directory for the PNGs).
final class DeletionBundleUITests: XCTestCase {
    private var server = "", token = "", out: String?, dark = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["TODO_UITEST_DECIDE"] == "1", "consumes requests: TODO_UITEST_DECIDE=1")
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token; out = env["TODO_TOUR_OUT"]; dark = env["TODO_TOUR_LOOK"] == "dunkel"
    }

    private func shot(_ name: String) {
        guard let out else { return }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(out)/\(device)-\(dark ? "dunkel" : "hell")-\(name).png"))
    }

    func testOneTapDeletesTheTickedItemsAndKeepsTheRestOpen() throws {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "feed"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        app.launch()

        let delete = app.buttons.matching(identifier: "bundle.delete").firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 60), "bundle card")
        XCTAssertEqual(delete.label, "42 löschen")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "42 Anhänge an „Startseite“ löschen")).firstMatch.exists)
        Thread.sleep(forTimeInterval: 2)
        shot("1-zugeklappt")

        let toggle = app.buttons.matching(identifier: "bundle.toggleList").firstMatch
        XCTAssertEqual(toggle.label, "Liste anzeigen (42)")
        toggle.tap()
        let items = app.buttons.matching(identifier: "bundle.item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 10), "list shown")
        XCTAssertEqual(toggle.label, "Liste verbergen")
        items.element(boundBy: 0).tap()
        items.element(boundBy: 1).tap()
        XCTAssertFalse(items.element(boundBy: 0).isSelected)
        XCTAssertTrue(app.staticTexts["Mit Haken: wird entschieden. Ohne Haken: bleibt offen."].exists)
        XCTAssertTrue(app.buttons.matching(identifier: "bundle.preview").firstMatch.exists)
        Thread.sleep(forTimeInterval: 1)
        shot("2-aufgeklappt")

        // The buttons sit below the 42 rows.
        for _ in 0..<20 where !delete.isHittable { app.swipeUp() }
        XCTAssertEqual(delete.label, "40 löschen")
        XCTAssertEqual(app.buttons.matching(identifier: "bundle.reject").firstMatch.label, "40 ablehnen")
        XCTAssertTrue(app.staticTexts["2 bleiben offen."].exists)
        shot("3-abgewaehlt")
        delete.tap()

        let outcome = app.staticTexts["40 gelöscht. Das ist nicht rückgängig zu machen."]
        XCTAssertTrue(outcome.waitForExistence(timeout: 30), "outcome stays on the card")
        XCTAssertTrue(app.buttons["2 löschen"].waitForExistence(timeout: 10), "the unticked two stay open as a bundle")
        for _ in 0..<20 where !outcome.isHittable { app.swipeDown() }
        XCTAssertTrue(app.staticTexts["2 weitere sind noch offen und stehen darunter."].exists)
        Thread.sleep(forTimeInterval: 2)
        shot("4-nachher")
    }
}
