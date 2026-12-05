import XCTest

/// Local helper, not part of the regular suite (card 65124E26, time display like the PWA): the real app against a native backend.
/// Seed: `LiveZeitanzeigeTests.testSeedZeitanzeige` (project "Zeitanzeige" in board view). Needs `TODO_UITEST_SERVER`,
/// `TODO_UITEST_TOKEN`, optional `TODO_TOUR_OUT` (PNGs of the real screens, light).
final class ZeitanzeigeServerE2E: XCTestCase {
    private var out: String? { ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] }

    private func launch(_ select: String) throws -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else { throw XCTSkip("server variables not set") }
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = select
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", "light", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    private func shot(_ name: String) { if let out { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png")) } }
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    /// Point 2: the board card says "erstellt …" and, once changed, "· geändert …"; an untouched card has no change part.
    func testBoardCardShowsCreatedAndChanged() throws {
        let warm = try launch("feed"); Thread.sleep(forTimeInterval: 8); warm.terminate()
        let app = try launch("project:Zeitanzeige")
        let changed = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Karte geändert'")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 30), "changed card on the board")
        let value = changed.value as? String ?? ""
        XCTAssertTrue(value.contains("erstellt") && value.contains("geändert"), "created and changed part: \(value)")
        let plain = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Karte unverändert'")).firstMatch
        XCTAssertTrue(plain.exists)
        let plainValue = plain.value as? String ?? ""
        XCTAssertTrue(plainValue.contains("erstellt"), "created part: \(plainValue)")
        XCTAssertFalse(plainValue.contains("geändert"), "no change part on an untouched card: \(plainValue)")
        shot("iphone-board-zeile-hell")
    }

    /// Points 1, 3, 4: answered question with "beantwortet", exact time as MEZ/MESZ, task times named "Aufgabe …".
    func testAnsweredQuestionAndTaskTimeLabels() throws {
        let warm = try launch("feed"); Thread.sleep(forTimeInterval: 8); warm.terminate()
        let app = try launch("task:Frage beantwortet")
        let answered = element(app, "audit.answered")
        XCTAssertTrue(answered.waitForExistence(timeout: 30), "'beantwortet' line of the answered question")
        XCTAssertTrue(answered.label.hasPrefix("beantwortet"), "label: \(answered.label)")
        let exact = answered.value as? String ?? ""
        XCTAssertNotNil(exact.range(of: #"^\d{2}\.\d{2}\.\d{4}, \d{2}:\d{2}:\d{2} (MEZ|MESZ)$"#, options: .regularExpression), "exact moment: \(exact)")
        XCTAssertFalse(exact.contains("GMT"))
        XCTAssertTrue(element(app, "audit.asked").exists, "'gestellt' line")
        XCTAssertTrue(element(app, "audit.created").label.hasPrefix("Aufgabe erstellt"), "label: \(element(app, "audit.created").label)")
        XCTAssertTrue(element(app, "audit.updated").label.hasPrefix("Aufgabe zuletzt geändert"), "label: \(element(app, "audit.updated").label)")
        shot("iphone-frage-beantwortet-hell")
        app.terminate()

        let review = try launch("task:Review offen")
        XCTAssertTrue(element(review, "audit.created").waitForExistence(timeout: 30))
        XCTAssertTrue(element(review, "audit.created").label.hasPrefix("Aufgabe erstellt"), "label: \(element(review, "audit.created").label)")
        XCTAssertTrue(element(review, "audit.updated").label.hasPrefix("Aufgabe zuletzt geändert"))
        XCTAssertTrue(element(review, "audit.requested").exists, "'angefragt' line")
        shot("iphone-review-aufgabenzeiten-hell")
    }
}
