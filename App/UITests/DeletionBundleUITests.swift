import XCTest

/// Card E0BAE513: bundled deletion requests in "Für dich". Real app against a real backend seeded by
/// `LiveBundleSeed.testSeedDeletionBundles` (42 attachments on "Startseite"). Opens the list, unticks two, one tap deletes
/// the other 40, the outcome stays on the card and the two stay open as a bundle. The second test decides the 3 comments while
/// the database refuses one of them. Consumes the requests: runs only with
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
        // This is about the list: the decision stack shows one card at a time (card 2D66CC0A).
        try setStack(false, server: server, token: token)
        addTeardownBlock { try self.setStack(true, server: server, token: token) }
    }

    private func shot(_ name: String) {
        guard let out else { return }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(out)/\(device)-\(dark ? "dunkel" : "hell")-\(name).png"))
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "feed"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        app.launch()
        return app
    }

    func testOneTapDeletesTheTickedItemsAndKeepsTheRestOpen() throws {
        let app = launch()
        let delete = app.buttons.matching(identifier: "bundle.delete").firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 60), "bundle card")
        XCTAssertEqual(delete.label, "42 löschen")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "42 Anhänge an „Startseite“ löschen")).firstMatch.exists)
        Thread.sleep(forTimeInterval: 2)
        shot("1-zugeklappt")
        // Round 3 findings: collect all of them in one run.
        continueAfterFailure = true
        XCTAssertFalse(app.staticTexts["Nichts wartet auf dich"].exists, "must not claim that nothing waits above open requests")
        let dangling = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "möchte:"))
        XCTAssertEqual(dangling.count, 0, "a bundle names the agent without a sentence that breaks off")
        let ratio = try contrast(delete.screenshot().image)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, "contrast of the delete button")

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

        // The list scrolls inside the card, so the buttons stay within reach of 42 rows.
        scrollPage(app, to: delete, drags: 4)
        XCTAssertTrue(delete.isHittable, "decision buttons stay close to the list")
        continueAfterFailure = false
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

    /// Runs after the test above (name order): its leftover single card would break that test's wording check.
    /// The database refuses one of the three comment requests (`scripts/ui-tests.sh`): the card says what was deleted and
    /// what was not, and the failed one stays open below.
    func testServerErrorOnOneEntrySaysWhatRanAndWhatStaysOpen() throws {
        let app = launch()
        XCTAssertTrue(app.buttons.matching(identifier: "bundle.delete").firstMatch.waitForExistence(timeout: 60), "bundle card")
        let delete = app.buttons["3 löschen"]
        scrollPage(app, to: delete, drags: 20)
        XCTAssertTrue(delete.isHittable, "comment bundle")
        delete.tap()

        let outcome = app.staticTexts["2 gelöscht, 1 nicht ausgeführt: Der Server hatte dabei einen Fehler."]
        XCTAssertTrue(outcome.waitForExistence(timeout: 30), "says what ran and what did not")
        XCTAssertTrue(app.staticTexts["1 weiterer ist noch offen und steht darunter."].exists)
        let stillOpen = app.buttons.matching(identifier: "confirm.confirm").firstMatch
        XCTAssertTrue(stillOpen.waitForExistence(timeout: 10), "the failed request stays open as its own card")
        // The whole decided card below the navigation bar, the open card under it.
        let title = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "3 Kommentare an „Preisseite“")).firstMatch
        for _ in 0..<3 where abs(title.frame.minY - 190) > 30 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: max(-300, min(300, 190 - title.frame.minY)))),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTAssertTrue(title.isHittable && outcome.isHittable && stillOpen.isHittable, "outcome and open card on one screen")
        XCTAssertGreaterThan(stillOpen.frame.minY, outcome.frame.maxY, "open card below the outcome")
        Thread.sleep(forTimeInterval: 2)
        shot("5-teilerfolg")
    }

    /// The delay proxy holds the decision, so "Wird ausgeführt …" can be seen; then the whole call fails with 500. The indicator
    /// goes away, the card says why and nothing was deleted (the proxy never asked the backend), so the other tests are unaffected.
    func testRunningIndicatorShowsAndEndsWhenTheWholeCallFails() throws {
        let env = ProcessInfo.processInfo.environment
        let proxy = try XCTUnwrap(env["TODO_UITEST_DELAY_PROXY"], "run through scripts/ui-tests.sh")
        try control(proxy, ["decide": ["hold": true]])
        defer { try? control(proxy, [:]) }
        server = proxy
        let app = launch()
        let delete = app.buttons.matching(identifier: "bundle.delete").firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 60), "bundle card")
        let label = delete.label
        for _ in 0..<10 where !delete.isHittable { app.swipeUp() }
        Thread.sleep(forTimeInterval: 2)
        shot("6-vor-dem-tipp")
        delete.tap()

        let running = app.buttons["Wird ausgeführt …"]
        XCTAssertTrue(running.waitForExistence(timeout: 10), "running indicator")
        XCTAssertFalse(running.isEnabled, "no second tap while the server works")
        Thread.sleep(forTimeInterval: 1)
        shot("7-laeuft")

        try control(proxy, ["decide": ["status": 500]])
        let error = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Der Server hatte einen Fehler (Code 500)")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 30), "the card says what happened")
        XCTAssertTrue(running.waitForNonExistence(timeout: 10), "the indicator ends")
        XCTAssertEqual(delete.label, label)
        XCTAssertTrue(delete.isEnabled, "the decision can be tapped again")
        // The error pushes the buttons under the call bar: bring both into the picture.
        for _ in 0..<3 where delete.frame.maxY > app.frame.height - 230 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -150)), withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTAssertTrue(delete.isHittable && error.isHittable, "error and buttons on one screen")
        Thread.sleep(forTimeInterval: 2)
        shot("8-fehler")
    }

    /// Scrolls the page until the button stands clear of the floating bars. Drags in the side margin: a swipe through the
    /// middle of the screen may land in the list inside the card, and a hittable button under the bars does not get the tap.
    private func scrollPage(_ app: XCUIApplication, to button: XCUIElement, drags: Int) {
        for _ in 0..<drags where !button.isHittable || button.frame.maxY > app.frame.height * 0.75 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.65))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -250)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
    }

    private func control(_ proxy: String, _ rules: [String: Any]) throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "\(proxy)/__control")))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        let done = expectation(description: "proxy rules set")
        URLSession.shared.dataTask(with: request) { _, response, _ in
            if (response as? HTTPURLResponse)?.statusCode == 200 { done.fulfill() }
        }.resume()
        wait(for: [done], timeout: 10)
    }

    /// WCAG contrast between the most frequent colour of the picture (the fill) and the label colour furthest from it.
    private func contrast(_ image: UIImage) throws -> Double {
        let source = try XCTUnwrap(image.cgImage)
        let width = source.width, height = source.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        func luminance(_ i: Int) -> Double {
            func channel(_ v: UInt8) -> Double { let c = Double(v) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(bytes[i]) + 0.7152 * channel(bytes[i + 1]) + 0.0722 * channel(bytes[i + 2])
        }
        // Only the inner part: the corners of the capsule show the card behind it.
        var counts: [Int: (n: Int, i: Int)] = [:]
        for y in (height / 4)..<(height * 3 / 4) {
            for x in (width / 8)..<(width * 7 / 8) {
                let i = (y * width + x) * 4
                let key = Int(bytes[i]) << 16 | Int(bytes[i + 1]) << 8 | Int(bytes[i + 2])
                counts[key] = ((counts[key]?.n ?? 0) + 1, i)
            }
        }
        let fill = luminance(try XCTUnwrap(counts.values.max { $0.n < $1.n }).i)
        let ratios = counts.values.filter { $0.n >= 4 }.map { (max(fill, luminance($0.i)) + 0.05) / (min(fill, luminance($0.i)) + 0.05) }
        return ratios.max() ?? 1
    }
}
