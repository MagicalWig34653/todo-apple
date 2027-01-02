import XCTest

/// Card 7BB1167B: a role request stands on "Für dich", is granted or declined there, and a tap on its notification leads to
/// it. Real app against the real local backend; only Apple's delivery is replaced (`TODO_DEBUG_DELIVER_RESPONSE` calls the
/// real `NotificationDelegate` with the backend's payload). `TODO_UITEST_SEEDS=ROLEASK TODO_UITEST_RETRIES=0
/// scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/RoleAskUITests`; two tests decide one request each, the
/// large text test decides nothing.
@MainActor
final class RoleAskUITests: XCTestCase {
    private var server = "", token = ""
    private var helper: String?

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token; helper = env["TODO_UITEST_HELPER"]
    }

    /// Light, app quit: the tap opens "Für dich" at the request; "vergeben" gives the role on the server.
    func testTapOnTheNotificationLeadsToTheRequestAndGrantWorks() async throws {
        let ask = try await openRequest(project: "Gartenfest")
        // The picture before the tap: the person is somewhere else, then the app is quit.
        let elsewhere = launch(tapping: nil, delay: 0, dark: false, select: "today")
        XCTAssertTrue(elsewhere.tabBars.firstMatch.waitForExistence(timeout: 30))
        keep("rollenanfrage-vorher-hell")
        elsewhere.terminate()
        let app = launch(tapping: ask, delay: 0, dark: false)
        let grant = app.buttons["Rolle ‚Kommentieren‘ an \(ask.userName) vergeben"]
        XCTAssertTrue(grant.waitForExistence(timeout: 40), "request on Für dich")
        XCTAssertTrue(app.staticTexts["\(ask.userName) bittet um die Rolle ‚Kommentieren‘"].exists, "who asks for what")
        XCTAssertTrue(app.staticTexts["in Gartenfest"].exists, "where")
        XCTAssertTrue(wait { grant.isHittable }, "the tap scrolled to the request")
        XCTAssertTrue(outline(app).waitForExistence(timeout: 10), "the tapped request is outlined")
        keep("rollenanfrage-hell")
        grant.tap()
        XCTAssertTrue(app.staticTexts["\(ask.userName) hat jetzt die Rolle ‚Kommentieren‘."].waitForExistence(timeout: 20), "outcome")
        XCTAssertFalse(grant.exists, "no second decision")
        keep("rollenanfrage-vergeben-hell")
        let grants = try await request("GET", "/v1/projects/\(ask.projectID)/grants") as? [[String: Any]] ?? []
        XCTAssertEqual(grants.first { ($0["principalID"] as? String) == ask.userID }?["role"] as? String, "comment")
    }

    /// Dark, app running on another screen: the tap brings "Für dich" with the request; "Ablehnen" removes it on the server.
    func testTapWhileRunningAndDecline() async throws {
        let ask = try await openRequest(project: "Vereinsfest")
        // Late enough that even a shared CI Mac shows the search screen first.
        let app = launch(tapping: ask, delay: 25, dark: true, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30), "on the search screen before the tap")
        keep("rollenanfrage-vorher-dunkel")
        let decline = app.buttons["Anfrage von \(ask.userName) zu Vereinsfest ablehnen"]
        XCTAssertTrue(decline.waitForExistence(timeout: 40), "request on Für dich")
        XCTAssertTrue(wait { decline.isHittable }, "the tap scrolled to the request")
        XCTAssertTrue(outline(app).waitForExistence(timeout: 10), "the tapped request is outlined")
        keep("rollenanfrage-dunkel")
        decline.tap()
        XCTAssertTrue(app.staticTexts["Anfrage abgelehnt."].waitForExistence(timeout: 20), "outcome")
        keep("rollenanfrage-abgelehnt-dunkel")
        let open = try await request("GET", "/v1/me/role-requests") as? [[String: Any]] ?? []
        XCTAssertFalse(open.contains { ($0["projectName"] as? String) == "Vereinsfest" })
        // A tap on the notification of a request that is gone says so.
        app.terminate()
        let again = launch(tapping: ask, delay: 0, dark: true)
        XCTAssertTrue(again.alerts["Diese Rollenanfrage ist nicht mehr offen. Sie ist bereits entschieden oder hinfällig."].waitForExistence(timeout: 40))
        keep("rollenanfrage-nicht-mehr-offen-dunkel")
    }

    /// The largest text size (project rule for every check and picture): request and both buttons are there and reachable,
    /// light and dark. Decides nothing, so it leaves the seed for the other two tests.
    func testLargestTextShowsTheRequestAndBothButtons() async throws {
        let ask = try await openRequest(project: "Gartenfest")
        for dark in [false, true] {
            let look = dark ? "dunkel" : "hell"
            let app = launch(tapping: ask, delay: 0, dark: dark, largestText: true)
            let grant = app.buttons["Rolle ‚Kommentieren‘ an \(ask.userName) vergeben"]
            let decline = app.buttons["Anfrage von \(ask.userName) zu Gartenfest ablehnen"]
            XCTAssertTrue(grant.waitForExistence(timeout: 40), "request on Für dich")
            XCTAssertTrue(outline(app).waitForExistence(timeout: 10), "the tapped request is outlined")
            keep("rollenanfrage-groesste-\(look)")
            let width = app.windows.firstMatch.frame.width, height = app.windows.firstMatch.frame.height
            // Above the lower 30 %: the bar with the conversation entry and the tabs lies over the list there.
            for _ in 0..<6 where decline.frame.maxY > height * 0.7 {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                from.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)),
                           withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            keep("rollenanfrage-groesste-knoepfe-\(look)")
            for button in [grant, decline] {
                XCTAssertTrue(button.isHittable, "\(look): \(button.label) reachable")
                XCTAssertGreaterThanOrEqual(button.frame.minX, 0)
                XCTAssertLessThanOrEqual(button.frame.maxX, width + 0.5, "\(look): not cut off at the side")
            }
            app.terminate()
        }
    }

    private func outline(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "card.focus.roleAsk").firstMatch
    }

    private struct Ask { let id, projectID, userID, userName: String }

    private func openRequest(project: String) async throws -> Ask {
        let list = try await request("GET", "/v1/me/role-requests") as? [[String: Any]] ?? []
        let row = try XCTUnwrap(list.first { ($0["projectName"] as? String) == project }, "seed ROLEASK: \(project)")
        return Ask(id: try XCTUnwrap(row["id"] as? String), projectID: try XCTUnwrap(row["projectID"] as? String),
                   userID: try XCTUnwrap(row["userID"] as? String), userName: try XCTUnwrap(row["userName"] as? String))
    }

    private func launch(tapping ask: Ask?, delay: Int, dark: Bool, select: String? = nil, largestText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        if let ask {
            let payload = #"{"kind":"comment","projectID":"\#(ask.projectID)","subjectID":"\#(ask.id)","aps":{"category":"TODO_ROLE_REQUEST","thread-id":"\#(ask.projectID)"}}"#
            app.launchEnvironment["TODO_DEBUG_DELIVER_RESPONSE"] = payload
            app.launchEnvironment["TODO_DEBUG_DELIVER_DELAY"] = String(delay)
        }
        if let select { app.launchEnvironment["TODO_DEBUG_SELECT"] = select }
        app.launchEnvironment["TODO_DEBUG_DELIVER_ONLY"] = "didReceive"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE",
                               "-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        if largestText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        return app
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)], timeout: 10) == .completed
    }

    private func keep(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
        // Also into the scratch `shots` folder of scripts/ui-tests.sh.
        if let helper, let url = URL(string: "\(helper)/shot/\(name)") { _ = try? Data(contentsOf: url) }
    }

    @discardableResult
    private func request(_ method: String, _ path: String) async throws -> Any {
        var r = URLRequest(url: URL(string: server + path)!)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: r)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(method) \(path) -> \(code)")
        return (try? JSONSerialization.jsonObject(with: data)) ?? [String: Any]()
    }
}
