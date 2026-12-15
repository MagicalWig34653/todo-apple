import XCTest

/// Card BE8064D1 against the real local backend (no mocks): a variant that is a PDF stands there with file name and page count
/// and a tap opens it; files the review does not name are folded away under "Ältere Anhänge (n)", replaced ones under
/// "Überholt (n)", equal files show once. Seed: `LiveReviewFilesTests.testSeedReviewFiles` (scripts/ui-tests.sh with
/// `TODO_UITEST_ALL=1 TODO_UITEST_SEED_FILTER=testSeedReviewFiles`). With `TODO_TOUR_OUT=<dir>` it writes PNGs.
@MainActor
final class ReviewFilesServerE2E: XCTestCase {
    private var app: XCUIApplication!
    private var look = "light"

    func testReviewFilesLight() throws { try run("light") }
    func testReviewFilesDark() throws { try run("dark") }

    private func run(_ scheme: String) throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else { throw XCTSkip("server variables not set") }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone layout")
        continueAfterFailure = false
        look = scheme
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "task:Angebot Küche"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", scheme, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        // The PDF variant: a tile with name and page count, not "Vorschau nicht verfügbar".
        let tile = app.buttons.matching(identifier: "review.variant.file").firstMatch
        // The first launch after an install can answer its first requests with 401; one relaunch absorbs it.
        if !tile.waitForExistence(timeout: 30) { app.terminate(); app.launch() }
        XCTAssertTrue(tile.waitForExistence(timeout: 30), "PDF variant is a tappable tile")
        scroll(to: tile)
        let pages = NSPredicate(format: "label CONTAINS 'Angebot-Eiche.pdf' AND label CONTAINS '2 Seiten' AND label CONTAINS 'PDF öffnen'")
        wait(for: [expectation(for: pages, evaluatedWith: tile)], timeout: 20)
        shot("variante-pdf")
        tile.tap()
        XCTAssertTrue(app.navigationBars["Angebot-Eiche"].waitForExistence(timeout: 20), "tap opens the PDF")
        // Quick Look animates the page in; a picture taken at once shows page 1 blurred under the bar.
        Thread.sleep(forTimeInterval: 2)
        shot("pdf-geoeffnet")
        app.terminate(); app.launch()

        // Attachments: the review's files are listed, everything else is folded.
        let older = app.buttons["attachments.older"]
        XCTAssertTrue(tile.waitForExistence(timeout: 30))
        scroll(to: older)
        XCTAssertEqual(older.label, "Ältere Anhänge (2)", "one reference file (its copy once) and one replaced result")
        XCTAssertTrue(row("Angebot-Stein.pdf").exists, "a file of the review stays visible")
        XCTAssertFalse(row("Aufmass").exists, "other files are folded")
        XCTAssertFalse(row("Entwurf-alt.pdf").exists)
        shot("anhaenge-eingeklappt")
        older.tap()
        XCTAssertTrue(row("Aufmass").waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Aufmass'")).count, 1, "equal checksum shows once")
        let superseded = app.buttons["attachments.superseded"]
        scroll(to: superseded)
        XCTAssertEqual(superseded.label, "Überholt (1)")
        XCTAssertFalse(row("Entwurf-alt.pdf").exists, "replaced files stay folded inside")
        superseded.tap()
        XCTAssertTrue(row("Entwurf-alt.pdf").waitForExistence(timeout: 5))
        scroll(to: row("Entwurf-alt.pdf"))
        shot("anhaenge-offen")

        // By hand, like in the PWA: a file is marked replaced (leaves the valid ones, folds under "Überholt") and valid again.
        let more = app.buttons["attachment.more.Angebot-Stein.pdf"]
        app.terminate(); app.launch()
        XCTAssertTrue(tile.waitForExistence(timeout: 30))
        scroll(to: more)
        XCTAssertFalse(app.buttons["attachment.more.Angebot-Stein.pdf"].label.contains("Überholt"), "start picture: not yet marked")
        shot("ausgang-markieren")
        more.tap()
        shot("menue")
        app.buttons["Als überholt markieren"].tap()
        let olderNow = app.buttons["attachments.older"]
        scroll(to: olderNow)
        XCTAssertEqual(olderNow.label, "Ältere Anhänge (3)", "the marked file joins the folded ones")
        XCTAssertFalse(row("Angebot-Stein.pdf").exists, "it left the valid files")
        olderNow.tap()
        let folded = app.buttons["attachments.superseded"]
        scroll(to: folded)
        XCTAssertEqual(folded.label, "Überholt (2)", "next to the replaced result")
        folded.tap()
        XCTAssertTrue(row("Angebot-Stein.pdf").waitForExistence(timeout: 5))
        scroll(to: row("Angebot-Stein.pdf"))
        shot("markiert")
        app.buttons["attachment.more.Angebot-Stein.pdf"].tap()
        shot("wieder-menue")
        app.buttons["Wieder gültig"].tap()
        XCTAssertTrue(row("Angebot-Stein.pdf").waitForExistence(timeout: 20), "valid again")
        XCTAssertFalse(folded.exists && folded.label == "Überholt (2)", "the display of two replaced files is gone")
        scroll(to: row("Angebot-Stein.pdf"))
        shot("wieder-gueltig")
        XCTAssertEqual(app.buttons["attachments.older"].label, "Ältere Anhänge (2)", "back among the valid files")
    }

    private func row(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND identifier != 'review.variant.file'", prefix)).firstMatch
    }

    private func scroll(to element: XCUIElement) {
        var swipes = 0
        // Clear of the chat field at the bottom edge, which covers what is merely "hittable".
        while !(element.exists && element.isHittable && element.frame.maxY < app.windows.firstMatch.frame.maxY - 160) && swipes < 30 {
            let window = app.windows.firstMatch
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            swipes += 1
        }
    }

    private func shot(_ name: String) {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(look == "dark" ? "dunkel" : "hell").png"))
    }
}
