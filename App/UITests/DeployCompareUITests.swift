import XCTest

/// Deploy compare against GitHub (backend ADR 0041/0042 addendum, card A291CAB7): the real app compares a real SFTP target with
/// a repository the server reads itself, light and dark. No folder is chosen and nothing is uploaded. The test prepares its own
/// project, target and GitHub connection over HTTP. The app talks to the server through scripts/selection-proxy.py, which delays
/// the three deploy requests so that every loading indicator is seen before, while and after. Run it with
/// scripts/deploy-ui-e2e.sh (real server, SFTP container, GitHub stand-in); without those variables it is skipped.
final class DeployCompareUITests: XCTestCase {
    private var server = "", token = "", github = "", proxy = "", sftpPort = 0
    private var projectName = "", projectID = ""

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"],
              let github = env["TODO_UITEST_GITHUB_URL"], let port = env["TODO_UITEST_SFTP_PORT"].flatMap(Int.init),
              let proxy = env["TODO_UITEST_DELAY_PROXY"]
        else { throw XCTSkip("deploy servers not set (scripts/deploy-ui-e2e.sh)") }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad && !name.contains("Wide"), "iPhone tab bar")
        self.server = server; self.token = token; self.github = github; self.proxy = proxy; sftpPort = port
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        if !proxy.isEmpty { try delay([:]) }
    }

    func testCompareAgainstGitHubLight() throws { try check(scheme: "light") }
    func testCompareAgainstGitHubDark() throws { try check(scheme: "dark") }
    func testTargetListErrorEmptyAndBackLight() throws { try checkTargetList(scheme: "light") }
    func testTargetListErrorEmptyAndBackDark() throws { try checkTargetList(scheme: "dark") }
    func testLeavingWhileLoadingLight() throws { try checkLeaving(scheme: "light") }
    func testLeavingWhileLoadingDark() throws { try checkLeaving(scheme: "dark") }
    func testExcludesShowAndSaveLight() throws { try checkExcludes(scheme: "light") }
    func testExcludesShowAndSaveDark() throws { try checkExcludes(scheme: "dark") }
    func testSyncChoiceAndDeleteLight() throws { try checkChoiceAndDelete(scheme: "light") }
    func testSyncChoiceAndDeleteDark() throws { try checkChoiceAndDelete(scheme: "dark") }
    func testSyncOwnOldStateLight() throws { try checkOwnOldState(scheme: "light") }
    func testSyncOwnOldStateDark() throws { try checkOwnOldState(scheme: "dark") }
    func testSyncDiffLight() throws { try checkDiff(scheme: "light") }
    func testSyncDiffDark() throws { try checkDiff(scheme: "dark") }

    func testSyncFetchLight() throws { try checkFetch(scheme: "light") }
    func testSyncFetchDark() throws { try checkFetch(scheme: "dark") }
    func testSyncFolderDeleteLight() throws { try checkFolderDelete(scheme: "light") }
    func testSyncFolderDeleteDark() throws { try checkFolderDelete(scheme: "dark") }
    func testSyncFilterAndCompareByLight() throws { try checkFilterAndCompareBy(scheme: "light") }
    func testSyncFilterAndCompareByDark() throws { try checkFilterAndCompareBy(scheme: "dark") }
    func testSyncWideLight() throws { try checkWide(scheme: "light") }
    func testSyncWideDark() throws { try checkWide(scheme: "dark") }
    func testSyncProdConfirmLight() throws { try checkProd(scheme: "light") }
    func testSyncProdConfirmDark() throws { try checkProd(scheme: "dark") }

    // MARK: Waiting deploys on the overview (card 92516C58)

    func testWaitingDeploysLight() throws { try checkWaiting(scheme: "light") }
    func testWaitingDeploysDark() throws { try checkWaiting(scheme: "dark") }

    /// A waiting deploy stands on "Für dich" (also "Überblick" and "Jetzt") with its count, opens the one plan view and is
    /// declined with a reason or confirmed there (production asks a second time). Cancelling keeps it; deciding, a refusal
    /// and a decision made elsewhere take it away.
    private func checkWaiting(scheme: String) throws {
        try prepare("Wartend", scheme)
        // Without about.php nothing on the test server is newer: the plan that is not locked. Production stays locked.
        let test = try addTarget("Webseite Test", excludes: ["about.php"])
        let prod = try addTarget("Webseite Prod", stage: "prod")
        try mapRepository()
        let card = try string(try call("POST", "/v1/tasks", body: ["projectID": projectID, "title": "Kontaktformular erneuern"]), "id")
        func requested(_ target: String) throws -> String {
            let made = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(target)/plans", body: ["repository": "alice/site", "taskIDs": [card]]) as? [String: Any])
            let id = try string(try XCTUnwrap(made["plan"] as? [String: Any], "\(made)"), "id")
            _ = try call("POST", "/v1/deploy-plans/\(id)/request", body: [:], expect: 200)
            return id
        }
        func state(_ plan: String) throws -> String { try string(try call("GET", "/v1/deploy-plans/\(plan)"), "state") }
        // Plans left waiting by earlier runs against this server would be counted too.
        func othersGone() throws {
            let center = try XCTUnwrap(try call("GET", "/v1/command-center?laneLimit=1") as? [String: Any])
            for d in (center["summary"] as? [String: Any])?["waitingDeploys"] as? [[String: Any]] ?? [] {
                _ = try call("POST", "/v1/deploy-plans/\(try string(d, "planID"))/reject", body: [:])
            }
        }
        try othersGone()
        let testPlan = try requested(test)
        let prodPlan = try requested(prod)

        let app = launch(scheme)
        let title = app.staticTexts["deploy.waiting.title"]
        let rows = app.buttons.matching(identifier: "deploy.waiting.row")
        func row(_ target: String) -> XCUIElement { rows.matching(NSPredicate(format: "label CONTAINS %@", target)).firstMatch }
        XCTAssertTrue(title.waitForExistence(timeout: 60), "waiting deploys on the overview")
        XCTAssertEqual(title.label, "2 Deploys warten auf dich")
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(row("Webseite Test").label.contains("Kontaktformular erneuern"), row("Webseite Test").label)
        XCTAssertTrue(row("Webseite Prod").label.contains("Prod"), row("Webseite Prod").label)
        // The tab counts them with what waits for the person.
        let tab = app.tabBars.buttons["Für dich"]
        func waitingCount() -> Int { Int((tab.value as? String)?.split(separator: " ").first ?? "") ?? 0 }
        let before = waitingCount()
        XCTAssertGreaterThanOrEqual(before, 2, "tab badge: \(String(describing: tab.value))")
        try shot(app, "wartend-fuer-dich", scheme)
        // The project list marks the project of the waiting deploys.
        app.tabBars.buttons["Projekte"].tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20))
        for _ in 0..<6 { app.swipeUp() } // the project of this run is the newest, at the end of the list
        XCTAssertTrue(app.staticTexts[projectName].firstMatch.isHittable, "project row on screen")
        try shot(app, "wartend-projekte", scheme)
        // The iPhone folds the tab bar away while scrolled down.
        for _ in 0..<3 where !tab.exists { app.swipeDown() }
        tab.tap()

        func close() {
            back(app, from: "Vorschau")
            let done = app.buttons["Fertig"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            done.tap()
        }

        // Cancelling the refusal keeps the deploy waiting.
        row("Webseite Test").tap()
        XCTAssertTrue(app.staticTexts["deploy.plan.summary"].waitForExistence(timeout: 60), "the waiting plan is open")
        let reject = app.buttons["deploy.plan.reject"]
        let target = app.descendants(matching: .any).matching(identifier: "deploy.plan.target").firstMatch
        XCTAssertTrue(target.label.contains("Webseite Test") && target.label.contains("Test") && target.label.contains(projectName)
                      && target.label.contains("Kontaktformular erneuern"), "what is decided: \(target.label)")
        XCTAssertFalse(app.switches["deploy.plan.override"].exists, "not locked")
        XCTAssertTrue(app.buttons["deploy.plan.run"].isEnabled && reject.exists, "both decisions")
        try shot(app, "wartend-vorschau", scheme)
        find(app, reject).tap()
        let reason = app.descendants(matching: .any).matching(identifier: "deploy.plan.reject.reason").firstMatch
        XCTAssertTrue(reason.waitForExistence(timeout: 10), "reason field")
        find(app, app.buttons["deploy.plan.reject.cancel"]).tap()
        XCTAssertFalse(reason.exists)
        XCTAssertEqual(try state(testPlan), "requested")
        // Declined with a reason: the card gets it.
        find(app, reject).tap()
        XCTAssertTrue(reason.waitForExistence(timeout: 10))
        find(app, app.buttons["deploy.plan.reject.cancel"])
        try shot(app, "wartend-ablehnen-formular", scheme)
        find(app, reason).tap()
        reason.typeText("Erst am Montag")
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: app.buttons["deploy.plan.reject.go"]) // above the keyboard
        waitForExpectations(timeout: 10)
        try shot(app, "wartend-ablehnen", scheme)
        find(app, app.buttons["deploy.plan.reject.go"]).tap()
        let result = app.staticTexts["deploy.plan.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertEqual(result.label, "Der Plan wurde abgelehnt.")
        XCTAssertFalse(app.buttons["deploy.plan.run"].exists)
        XCTAssertEqual(try state(testPlan), "rejected")
        let comments = try call("GET", "/v1/tasks/\(card)/comments")
        XCTAssertTrue("\(comments)".contains("Erst am Montag"), "\(comments)")
        try shot(app, "wartend-abgelehnt", scheme)
        close()
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        expectation(for: NSPredicate(format: "label == 'Ein Deploy wartet auf dich'"), evaluatedWith: title)
        waitForExpectations(timeout: 30)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(waitingCount(), before - 1, "the tab count goes down")
        try shot(app, "wartend-einer", scheme)

        // Production: confirming asks a second time; cancelling there keeps the deploy.
        row("Webseite Prod").tap()
        let run = app.buttons["deploy.plan.run"]
        XCTAssertTrue(app.staticTexts["deploy.plan.summary"].waitForExistence(timeout: 60)) // the buttons are further down
        // The seeded server holds a newer file: the person accepts that before the run.
        let override = app.switches["deploy.plan.override"]
        find(app, override).switches.firstMatch.tap() // locked: the run stays off until the person accepts
        find(app, app.buttons["deploy.plan.reject"])
        try shot(app, "wartend-vorschau-gesperrt", scheme)
        find(app, run).tap()
        let alert = app.alerts["Das ist Produktion"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "second confirmation")
        try shot(app, "wartend-prod-rueckfrage", scheme)
        alert.buttons["Abbrechen"].firstMatch.tap()
        XCTAssertEqual(try state(prodPlan), "requested", "cancelling runs nothing")
        close()
        XCTAssertEqual(title.label, "Ein Deploy wartet auf dich", "still waiting after cancelling")

        // The other overviews show the same entry.
        if !phone { find(app, app.buttons["moreViews.jump"]).tap() } // the iPhone "Für dich" has no jump line
        find(app, app.buttons["moreViews.overview"]).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 60), "on Überblick")
        XCTAssertEqual(rows.count, 1)
        try shot(app, "wartend-ueberblick", scheme)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        find(app, app.buttons["moreViews.now"]).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 60), "on Jetzt")
        try shot(app, "wartend-jetzt", scheme)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        tabButton(app, "Für dich").tap() // to the top: a row further down can lie under the call bar
        row("Webseite Prod").tap()
        XCTAssertTrue(app.staticTexts["deploy.plan.summary"].waitForExistence(timeout: 60)) // the buttons are further down
        find(app, override).switches.firstMatch.tap()
        find(app, run).tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Ja, auf Prod hochladen"].firstMatch.tap()
        XCTAssertTrue(result.waitForExistence(timeout: 180), "run")
        XCTAssertEqual(try state(prodPlan), "succeeded")
        try shot(app, "wartend-prod-ergebnis", scheme)
        close()
        XCTAssertTrue(title.waitForNonExistence(timeout: 30), "nothing waits any more")
        XCTAssertEqual(rows.count, 0)
        tabButton(app, "Für dich").tap() // the selected tab scrolls to its top
        XCTAssertTrue(app.staticTexts["Agenten"].waitForExistence(timeout: 10))
        try shot(app, "wartend-leer", scheme)
        try takeBack(prod, prod: true)

        // Decided elsewhere while the plan is open: the run is refused, the view says what happened and the entry goes.
        let late = try requested(test)
        app.terminate()
        let again = launch(scheme)
        let lateRow = again.buttons.matching(identifier: "deploy.waiting.row").firstMatch
        XCTAssertTrue(lateRow.waitForExistence(timeout: 60))
        lateRow.tap()
        XCTAssertTrue(again.staticTexts["deploy.plan.summary"].waitForExistence(timeout: 60))
        _ = try call("POST", "/v1/deploy-plans/\(late)/reject", body: [:], expect: 200)
        let lateOverride = again.switches["deploy.plan.override"]
        if lateOverride.exists { find(again, lateOverride).switches.firstMatch.tap() }
        find(again, again.buttons["deploy.plan.run"]).tap()
        XCTAssertTrue(again.staticTexts["deploy.error"].waitForExistence(timeout: 30), "refusal")
        XCTAssertEqual(again.staticTexts["deploy.plan.result"].label, "Der Plan wurde abgelehnt.")
        XCTAssertFalse(again.buttons["deploy.plan.run"].exists)
        try shot(again, "wartend-fehler", scheme)
        back(again, from: "Vorschau")
        again.buttons["Fertig"].firstMatch.tap()
        XCTAssertTrue(again.staticTexts["deploy.waiting.title"].waitForNonExistence(timeout: 30), "gone after the refusal")
        again.terminate()
    }

    // MARK: Tapped deploy notification (card 5BD05C0D)

    func testPushTapOpensTheWaitingPlanWideLight() throws { try checkPushTap(scheme: "light") }
    func testPushTapOpensTheWaitingPlanWideDark() throws { try checkPushTap(scheme: "dark") }

    /// The request and its reminder after 4 hours, with the app quit and running, land on the waiting plan itself; a plan
    /// replaced meanwhile says so and offers no run. No real push is sent: the debug build calls the real delegate.
    private func checkPushTap(scheme: String) throws {
        try prepare("Mitteilung", scheme)
        let target = try addTarget("Webseite Test")
        try mapRepository()
        func requestedPlan() throws -> String {
            let made = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(target)/plans", body: ["repository": "alice/site"]) as? [String: Any])
            let id = try string(try XCTUnwrap(made["plan"] as? [String: Any], "\(made)"), "id")
            _ = try call("POST", "/v1/deploy-plans/\(id)/request", body: [:], expect: 200)
            return id
        }
        func tap(_ plan: String, title: String, warm: Bool) -> XCUIApplication {
            let project = projectID.uppercased(), subject = plan.uppercased()
            let app = XCUIApplication()
            app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
            app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
            app.launchEnvironment["TODO_DEBUG_DELIVER_RESPONSE"] = "{\"aps\":{\"alert\":{\"body\":\"Ein Deploy wartet auf deine Freigabe.\",\"title\":\"\(title)\"},\"badge\":1,\"category\":\"TODO_DEPLOY\",\"mutable-content\":1,\"sound\":\"default\",\"thread-id\":\"\(project)\"},\"kind\":\"comment\",\"projectID\":\"\(project)\",\"subjectID\":\"\(subject)\",\"url\":\"/project/\(project)/deploy?target=\(target.uppercased())&plan=\(subject)\"}"
            app.launchEnvironment["TODO_DEBUG_DELIVER_DELAY"] = warm ? "10" : "0"
            app.launchEnvironment["TODO_DEBUG_DELIVER_ONLY"] = "didReceive"
            if warm { app.launchEnvironment["TODO_DEBUG_SELECT"] = "search" }
            app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", scheme, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
            app.launch()
            return app
        }
        func assertPlan(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
            let summary = app.staticTexts["deploy.plan.summary"]
            XCTAssertTrue(summary.waitForExistence(timeout: 60), "the waiting plan is open", file: file, line: line)
            XCTAssertTrue(app.navigationBars["Vorschau"].exists, "plan view on top", file: file, line: line)
        }

        let first = try requestedPlan()
        var app = tap(first, title: "Deploy wartet auf Freigabe", warm: false)
        assertPlan(app)
        XCTAssertTrue(find(app, app.buttons["deploy.plan.run"]).isEnabled || app.switches["deploy.plan.override"].exists, "it can be approved here")
        try shot(app, "mitteilung-kalt-plan", scheme)
        // Back leads to the targets of the project.
        back(app, from: "Vorschau")
        XCTAssertTrue(targetRow(app, "Webseite Test").waitForExistence(timeout: 20))
        app.terminate()

        // The reminder, with the app running on another screen; the plan is slow to arrive.
        try delay(["deploy-plan": 6])
        app = tap(first, title: "Deploy wartet noch", warm: true)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 30), "on the search screen before the tap")
        try shot(app, "mitteilung-erinnerung-vorher", scheme)
        XCTAssertTrue(app.descendants(matching: .any)["deploy.plan.loading"].waitForExistence(timeout: 30), "loading indicator")
        try shot(app, "mitteilung-erinnerung-laedt", scheme)
        assertPlan(app)
        XCTAssertFalse(app.descendants(matching: .any)["deploy.plan.loading"].exists)
        try shot(app, "mitteilung-erinnerung-plan", scheme)
        try delay([:])
        app.terminate()

        // A newer request replaced the plan of the notification.
        _ = try requestedPlan()
        app = tap(first, title: "Deploy wartet noch", warm: false)
        assertPlan(app)
        XCTAssertTrue(find(app, app.staticTexts["deploy.plan.result"]).label.hasPrefix("Dieser Plan ist überholt"))
        XCTAssertFalse(app.buttons["deploy.plan.run"].exists, "nothing to run on a replaced plan")
        try shot(app, "mitteilung-ueberholt", scheme)
        app.terminate()

        // A plan that does not exist any more: the sheet says so.
        app = tap(UUID().uuidString, title: "Deploy wartet noch", warm: false)
        XCTAssertTrue(app.staticTexts["Diesen Deploy gibt es nicht mehr oder du hast keinen Zugriff darauf."].waitForExistence(timeout: 60), "plan gone")
        XCTAssertFalse(app.descendants(matching: .any)["deploy.plan.loading"].exists)
        try shot(app, "mitteilung-weg", scheme)
        app.terminate()
    }

    // MARK: Upload and sync view (card EABB035C)

    /// Fetched files become a pull request, the view stays, they are skipped afterwards, and the rest is a plan to open.
    private func checkFetch(scheme: String) throws {
        try prepare("Holen", scheme)
        let id = try addTarget("Webseite Test")
        try mapRepository()
        let app = try openCompared(scheme)
        choose(app, "about.php", "Vom Server holen")
        choose(app, "designer.html", "Vom Server holen")
        let selection = find(app, app.staticTexts["deploy.selection"])
        XCTAssertTrue(selection.label.contains("2 holen"), selection.label)
        try shot(app, "sync-holen-auswahl", scheme)
        find(app, app.buttons["deploy.sync"]).tap()
        let pr = app.staticTexts["deploy.pr"]
        XCTAssertTrue(pr.waitForExistence(timeout: 180), "pull request")
        assertNothingLoads(app)
        XCTAssertTrue(pr.label.hasPrefix("Pull Request #"), pr.label)
        XCTAssertTrue(app.descendants(matching: .any)["deploy.pr.link"].exists, "link to the pull request")
        XCTAssertFalse(app.staticTexts["deploy.plan.summary"].exists, "with a pull request the view stays")
        XCTAssertFalse(app.descendants(matching: .any)["deploy.error"].exists)
        try shot(app, "sync-holen-pr", scheme)
        let after = find(app, app.staticTexts["deploy.selection"]).label
        // The iPhone names only what is there, like the web app.
        XCTAssertTrue(phone ? !after.contains("holen") : after.contains("0 holen"), "nothing is fetched twice: \(after)")
        find(app, app.buttons["deploy.plan.open"]).tap()
        let summary = app.staticTexts["deploy.plan.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 30), "the plan of the other files")
        XCTAssertTrue(summary.label.hasPrefix("1 hochladen, 0 löschen"), summary.label)
        back(app, from: "Vorschau")
        XCTAssertEqual(chosen(app, "about.php"), "Überspringen")
        XCTAssertEqual(chosen(app, "designer.html"), "Überspringen")
        try shot(app, "sync-holen-danach", scheme)
        let compared = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(id)/compare", body: ["repository": "alice/site", "ref": "main"]) as? [String: Any])
        let files = try XCTUnwrap(compared["files"] as? [[String: Any]])
        XCTAssertTrue(files.contains { $0["serverPath"] as? String == "designer.html" }, "fetching changes nothing on the server")
        app.terminate()
    }

    /// A folder closes and opens; its action takes every file below, deleting only by this explicit tap.
    private func checkFolderDelete(scheme: String) throws {
        try prepare("Ordner", scheme)
        let id = try addTarget("Webseite Test")
        try mapRepository()
        let app = try openCompared(scheme)
        let folder = find(app, app.buttons["deploy.folder.inc"])
        let file = fileRow(app, "inc/config.php")
        XCTAssertTrue(find(app, file).exists)
        folder.tap()
        XCTAssertTrue(file.waitForNonExistence(timeout: 5), "closed")
        folder.tap()
        XCTAssertTrue(file.waitForExistence(timeout: 5), "open")
        XCTAssertEqual(chosen(app, "inc/config.php"), "Überspringen")
        if phone {
            let delete = find(app, app.buttons["deploy.folderMenu.inc.delete"])
            XCTAssertFalse(app.buttons["deploy.folderMenu.inc.upload"].exists, "nothing below can be uploaded")
            try shot(app, "sync-ordner-menue", scheme)
            delete.tap()
        } else {
            find(app, app.buttons["deploy.folderMenu.inc"]).tap()
            XCTAssertTrue(app.buttons["Auf dem Server löschen"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["Hochladen"].exists, "nothing below can be uploaded")
            try shot(app, "sync-ordner-menue", scheme)
            app.buttons["Auf dem Server löschen"].tap()
        }
        XCTAssertEqual(chosen(app, "inc/config.php"), "Auf dem Server löschen")
        let warn = find(app, app.staticTexts["deploy.deleteWarn"])
        XCTAssertTrue(warn.label.contains("inc/config.php"), warn.label)
        XCTAssertFalse(warn.label.contains("designer.html"), "only the folder: \(warn.label)")
        try shot(app, "sync-ordner-loeschen", scheme)
        // Only the deletion.
        choose(app, "about.php", "Überspringen")
        choose(app, "kontakt.php", "Überspringen")
        find(app, app.buttons["deploy.sync"]).tap()
        let summary = app.staticTexts["deploy.plan.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 120), "plan")
        XCTAssertTrue(summary.label.hasPrefix("0 hochladen, 1 löschen"), summary.label)
        XCTAssertEqual(app.buttons["deploy.plan.run"].label, "Jetzt löschen")
        try shot(app, "sync-ordner-plan", scheme)
        app.buttons["deploy.plan.run"].tap()
        let result = app.staticTexts["deploy.plan.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 180), "run")
        let compared = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(id)/compare", body: ["repository": "alice/site", "ref": "main"]) as? [String: Any])
        let files = try XCTUnwrap(compared["files"] as? [[String: Any]])
        XCTAssertFalse(files.contains { $0["serverPath"] as? String == "inc/config.php" }, "deleted on the server")
        XCTAssertTrue(files.contains { $0["serverPath"] as? String == "designer.html" })
        app.terminate()
        try takeBack(id)
    }

    /// Head with both sides, switches, filter and comparing by size.
    private func checkFilterAndCompareBy(scheme: String) throws {
        try prepare("Filter", scheme)
        try addTarget("Webseite Test")
        try mapRepository()
        let app = try openCompared(scheme)
        if !phone {
            XCTAssertEqual(app.staticTexts["deploy.source.date"].label, "Stand vom 01.01.2020")
            XCTAssertTrue(app.staticTexts["deploy.server"].label.contains("deploy@127.0.0.1:\(sftpPort)/site"), app.staticTexts["deploy.server"].label)
        } else {
            XCTAssertEqual(app.staticTexts["deploy.server"].label, "Verbunden mit 127.0.0.1/site")
        }
        app.swipeUp(velocity: .slow)
        try shot(app, "sync-kopf", scheme)
        let about = fileRow(app, "about.php"), same = fileRow(app, "index.php"), serverOnly = fileRow(app, "designer.html"), new = fileRow(app, "kontakt.php")
        XCTAssertTrue(find(app, about).label.contains("Repo about.php, 4 B"), about.label)
        XCTAssertTrue(about.label.contains("Server"), about.label)
        find(app, new)
        XCTAssertFalse(same.exists, "equal files are hidden at first")
        let sameSwitch = find(app, kind(app, "same"))
        XCTAssertFalse(sameSwitch.isSelected)
        sameSwitch.tap()
        XCTAssertTrue(sameSwitch.isSelected)
        XCTAssertTrue(find(app, same).exists, "equal files shown")
        try shot(app, "sync-gleich-an", scheme)
        if phone {
            // One filter at a time, as in the web app.
            find(app, kind(app, "new")).tap()
            find(app, new)
            XCTAssertFalse(serverOnly.exists, "server files hidden")
            find(app, kind(app, "different")).tap()
        } else {
            find(app, kind(app, "serverOnly")).tap()
            find(app, new)
            XCTAssertFalse(serverOnly.exists, "server files hidden")
            find(app, kind(app, "serverOnly")).tap()
            find(app, kind(app, "same")).tap()
        }

        let filter = find(app, app.textFields["deploy.filter"])
        filter.tap()
        filter.typeText("kont\n")
        XCTAssertTrue(find(app, new).exists)
        XCTAssertFalse(about.exists, "filtered")
        XCTAssertFalse(serverOnly.exists)
        try shot(app, "sync-filter", scheme)
        find(app, filter).tap()
        filter.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "gibtsnicht\n")
        XCTAssertTrue(find(app, app.staticTexts["Keine passenden Dateien."]).exists)
        find(app, filter).tap()
        filter.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + "\n")

        // By size: about.php (same size) counts as equal, css/app.css (other line endings) as different.
        XCTAssertTrue(find(app, app.staticTexts["deploy.selection"]).label.hasPrefix("1 hochladen")) // about.php is a conflict
        openSourceSettings(app)
        find(app, app.buttons["Größe"]).tap()
        XCTAssertTrue(find(app, app.staticTexts["deploy.selection"]).label.hasPrefix("2 hochladen"), "css/app.css instead of about.php")
        XCTAssertTrue(find(app, fileRow(app, "css/app.css")).exists)
        find(app, new)
        XCTAssertFalse(about.exists, "equal by size")
        try shot(app, "sync-nach-groesse", scheme)
        find(app, app.buttons["Inhalt"]).tap()
        XCTAssertTrue(find(app, about).exists)
        app.terminate()
    }

    /// iPad in landscape: repository, action and server side by side. Pictures only on an iPad simulator.
    private func checkWide(scheme: String) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "wide layout: iPad")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        try prepare("Breit", scheme)
        try addTarget("Webseite Test")
        try mapRepository()
        let warm = launch(scheme); Thread.sleep(forTimeInterval: 6); warm.terminate()
        let app = launch(scheme)
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", projectName)).firstMatch
        // A swipe in the middle would scroll the detail column: drag inside the sidebar.
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)), high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.3))
        for _ in 0..<14 where !(row.waitForExistence(timeout: 3) && row.isHittable) { low.press(forDuration: 0.05, thenDragTo: high) }
        XCTAssertTrue(row.exists, "project \(projectName) in the sidebar")
        row.tap()
        openMenu(app).tap()
        targetRow(app, "Webseite Test").tap()
        let start = app.buttons["deploy.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 60), "branches loaded")
        start.tap()
        XCTAssertTrue(app.staticTexts["deploy.source"].waitForExistence(timeout: 90), "compare result")
        let file = find(app, fileRow(app, "kontakt.php"))
        let choice = action(app, "kontakt.php")
        XCTAssertLessThan(choice.frame.minY, file.frame.maxY, "the action sits beside the file, not below it")
        // The whole screen: a picture of the app alone is cut off in landscape.
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = "sync-breit-\(scheme)"; attachment.lifetime = .keepAlways; add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try upright(picture).write(to: URL(fileURLWithPath: "\(out)/sync-breit-\(scheme).png"))
        }
        app.terminate()
    }

    /// The landscape screenshot carries its turn only as image orientation, which `pngRepresentation` drops: draw it once so
    /// the saved picture reads as seen.
    private func upright(_ picture: XCUIScreenshot) throws -> Data {
        let image = picture.image
        let format = UIGraphicsImageRendererFormat(); format.scale = image.scale
        let png = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }.pngData()
        return try XCTUnwrap(png)
    }

    /// One file skipped, one deleted on the server, the new one uploaded: the plan shows exactly that, "Jetzt hochladen" runs it.
    /// The run is taken back over HTTP at the end, so the server is as before for the next test.
    private func checkChoiceAndDelete(scheme: String) throws {
        try prepare("Auswahl", scheme)
        let id = try addTarget("Webseite Test")
        try mapRepository()
        let app = try openCompared(scheme)
        // The server's about.php is newer than the repository's state: a conflict, as in the web app.
        XCTAssertEqual(chosen(app, "about.php"), "Überspringen", "a conflict is never overwritten by default")
        XCTAssertEqual(chosen(app, "kontakt.php"), "Hochladen", "new files are uploaded by default")
        XCTAssertEqual(chosen(app, "designer.html"), "Überspringen", "a delete is never chosen by default")
        let row = fileRow(app, "about.php")
        XCTAssertTrue(row.label.contains("Server"), "size and server date are named: \(row.label)")
        choose(app, "about.php", "Überspringen")
        choose(app, "designer.html", "Auf dem Server löschen")
        try shot(app, "sync-auswahl", scheme)
        let sync = app.buttons["deploy.sync"]
        scrollUp(app, to: sync)
        sync.tap()
        let summary = app.staticTexts["deploy.plan.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 120), "plan")
        assertNothingLoads(app)
        XCTAssertTrue(summary.label.hasPrefix("1 hochladen, 1 löschen"), summary.label)
        XCTAssertTrue(planFile(app, "kontakt.php").label.contains("neu"), planFile(app, "kontakt.php").label)
        XCTAssertTrue(planFile(app, "designer.html").label.contains("löschen"), planFile(app, "designer.html").label)
        XCTAssertFalse(planFile(app, "about.php").exists, "a skipped file is not in the plan")
        XCTAssertFalse(app.switches["deploy.plan.override"].exists, "nothing blocked")
        XCTAssertEqual(app.buttons["deploy.plan.run"].label, "Jetzt hochladen und löschen")
        try shot(app, "sync-plan", scheme)
        app.buttons["deploy.plan.run"].tap()
        let result = app.staticTexts["deploy.plan.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 180), "run")
        assertNothingLoads(app)
        XCTAssertEqual(result.label, "2 Dateien geschrieben.")
        XCTAssertFalse(app.buttons["deploy.plan.run"].exists, "a run is not started twice")
        try shot(app, "sync-ergebnis", scheme)
        let compared = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(id)/compare", body: ["repository": "alice/site", "ref": "main"]) as? [String: Any])
        let files = try XCTUnwrap(compared["files"] as? [[String: Any]])
        XCTAssertFalse(files.contains { $0["serverPath"] as? String == "designer.html" }, "deleted on the server")
        XCTAssertTrue(files.contains { $0["serverPath"] as? String == "kontakt.php" && $0["status"] as? String == "same" }, "uploaded")
        XCTAssertTrue(files.contains { $0["serverPath"] as? String == "about.php" && $0["status"] as? String == "changed" }, "skipped")
        app.terminate()
        try takeBack(id)
    }

    /// "Auf Test hochladen" plans the default branch; the server's about.php is newer than the commit, so the plan asks whether it
    /// is the person's own old state. Only with the switch the upload runs.
    private func checkOwnOldState(scheme: String) throws {
        try prepare("Alter Stand", scheme)
        let id = try addTarget("Webseite Test")
        try mapRepository()
        let app = openProject(scheme)
        openMenu(app).tap()
        targetRow(app, "Webseite Test").tap()
        let upload = app.buttons["deploy.uploadAll"]
        if phone {
            XCTAssertTrue(app.staticTexts["deploy.source"].waitForExistence(timeout: 90), "compare result")
            openSourceSettings(app)
            find(app, upload)
        }
        XCTAssertTrue(upload.waitForExistence(timeout: 60), "upload button")
        XCTAssertEqual(upload.label, "Auf Test hochladen")
        try shot(app, "sync-ziel", scheme)
        upload.tap()
        let summary = app.staticTexts["deploy.plan.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 120), "plan")
        assertNothingLoads(app)
        let blocker = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'deploy.plan.blocker' AND label CONTAINS 'about.php'")).firstMatch
        XCTAssertTrue(blocker.exists, "about.php is newer on the server")
        XCTAssertTrue(blocker.label.contains("neuer"), blocker.label)
        let toggle = app.switches["deploy.plan.override"]
        XCTAssertTrue(toggle.exists)
        XCTAssertTrue(toggle.label.contains("Ist mein alter Stand, überschreiben"), toggle.label)
        let run = app.buttons["deploy.plan.run"]
        for _ in 0..<6 where !run.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertFalse(run.isEnabled, "blocked until the switch is on")
        try shot(app, "sync-alter-stand", scheme)
        for _ in 0..<6 where !toggle.isHittable { app.swipeDown(velocity: .slow) }
        if toggle.switches.firstMatch.exists { toggle.switches.firstMatch.tap() } else { toggle.tap() }
        for _ in 0..<6 where !run.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(run.isEnabled)
        try shot(app, "sync-alter-stand-an", scheme)
        run.tap()
        let result = app.staticTexts["deploy.plan.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 180), "run")
        assertNothingLoads(app)
        XCTAssertTrue(result.label.hasSuffix("Dateien geschrieben."), result.label)
        try shot(app, "sync-alter-stand-ergebnis", scheme)
        let compared = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(id)/compare", body: ["repository": "alice/site", "ref": "main"]) as? [String: Any])
        let files = try XCTUnwrap(compared["files"] as? [[String: Any]])
        XCTAssertTrue(files.contains { $0["serverPath"] as? String == "about.php" && $0["status"] as? String == "same" }, "overwritten")
        XCTAssertTrue(files.contains { $0["serverPath"] as? String == "designer.html" }, "an upload never deletes")
        app.terminate()
        try takeBack(id)
    }

    /// The diff of one file: a changed line with its count and "Nächster Unterschied", line endings only, and a secret.
    private func checkDiff(scheme: String) throws {
        try prepare("Diff", scheme)
        try addTarget("Webseite Test")
        try mapRepository()
        let app = try openCompared(scheme)
        openFile(app, "about.php")
        let count = app.staticTexts["deploy.diff.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 60), "diff")
        assertNothingLoads(app)
        XCTAssertEqual(count.label, "1 Unterschied")
        XCTAssertTrue(app.staticTexts["neu"].exists, "repository line")
        XCTAssertTrue(app.staticTexts["alt"].exists, "server line")
        app.buttons["deploy.diff.next"].tap()
        try shot(app, "sync-diff", scheme)
        back(app, from: "about.php")
        // The same content with other line endings: no line differs, the endings are named.
        let sameSwitch = find(app, kind(app, "same"))
        sameSwitch.tap()
        XCTAssertTrue(sameSwitch.isSelected, "equal files switched on")
        openFile(app, "css/app.css")
        let eol = app.staticTexts["deploy.diff.eol"]
        XCTAssertTrue(eol.waitForExistence(timeout: 60), "line endings")
        XCTAssertTrue(eol.label.contains("LF") && eol.label.contains("CRLF"), eol.label)
        XCTAssertEqual(app.staticTexts["deploy.diff.count"].label, "Nur die Zeilenenden unterscheiden sich.")
        try shot(app, "sync-diff-zeilenenden", scheme)
        back(app, from: "app.css")
        // A file that looks like a secret is never shown. The iPhone shows one filter at a time, so the differing files again.
        if phone { find(app, kind(app, "different")).tap() }
        openFile(app, "inc/config.php")
        let notice = app.staticTexts["deploy.diff.notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 60), "secret")
        XCTAssertTrue(notice.label.contains("Geheimnis"), notice.label)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'E2E-GEHEIM'")).firstMatch.exists)
        try shot(app, "sync-diff-geheimnis", scheme)
        app.terminate()
    }

    /// The target "Webseite Test" compared with main.
    private func openCompared(_ scheme: String, target: String = "Webseite Test") throws -> XCUIApplication {
        let app = openProject(scheme)
        openMenu(app).tap()
        targetRow(app, target).tap()
        let start = app.buttons["deploy.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 60), "branches loaded")
        // The iPhone page compares by itself; a tap while the page still moves can land on "Synchronisieren".
        if !(phone && app.staticTexts["deploy.source"].waitForExistence(timeout: 30)) { start.tap() }
        XCTAssertTrue(app.staticTexts["deploy.source"].waitForExistence(timeout: 90), "compare result")
        assertNothingLoads(app)
        return app
    }

    private func action(_ app: XCUIApplication, _ path: String) -> XCUIElement {
        let element = app.descendants(matching: .any).matching(identifier: "deploy.action.\(path)").firstMatch
        return find(app, element)
    }

    /// What happens to a file: the menu's value (iPad), the caption under the slider (iPhone).
    private func chosen(_ app: XCUIApplication, _ path: String) -> String? {
        phone ? action(app, path).label : action(app, path).value as? String
    }

    /// The slider of the iPhone: one key per choice.
    private static let slots = ["Hochladen": "upload", "Vom Server holen": "fetch", "Auf dem Server löschen": "delete", "Überspringen": "skip"]

    private func choose(_ app: XCUIApplication, _ path: String, _ option: String) {
        if phone {
            find(app, app.buttons["deploy.action.\(path).\(Self.slots[option] ?? option)"]).tap()
            XCTAssertEqual(chosen(app, path), option)
            return
        }
        action(app, path).tap()
        let item = app.buttons[option].firstMatch
        // Right after the previous menu closed the system may still swallow a tap; one more opens the menu.
        if !item.waitForExistence(timeout: 4) { action(app, path).tap() }
        XCTAssertTrue(item.waitForExistence(timeout: 10), "option \(option)")
        item.tap()
        XCTAssertEqual(chosen(app, path), option)
    }

    private func openFile(_ app: XCUIApplication, _ path: String) {
        find(app, fileRow(app, path)).tap()
    }

    private func planFile(_ app: XCUIApplication, _ path: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'deploy.plan.file' AND label CONTAINS %@", path)).firstMatch
    }

    /// Takes the last run of a target back (rollback plan, request, approve), so the SFTP server holds the seed again.
    private func takeBack(_ target: String, prod: Bool = false) throws {
        let plans = try XCTUnwrap((try call("GET", "/v1/deploy-targets/\(target)/plans") as? [String: Any])?["items"] as? [[String: Any]])
        let ran = try XCTUnwrap(plans.first { $0["canRollback"] as? Bool == true }, "a run to take back")
        let back = try XCTUnwrap(try call("POST", "/v1/deploy-plans/\(try string(ran, "id"))/rollback", body: [:]) as? [String: Any])
        let plan = try string(try XCTUnwrap(back["plan"], "\(back)"), "id")
        _ = try call("POST", "/v1/deploy-plans/\(plan)/request", body: [:])
        var approve: [String: Any] = ["overrideDrift": true]
        if prod { approve["confirmProd"] = true }
        let done = try XCTUnwrap(try call("POST", "/v1/deploy-plans/\(plan)/approve", body: approve) as? [String: Any])
        XCTAssertEqual(done["state"] as? String, "succeeded", "\(done)")
    }

    /// Card 682BB5C2 (ADR 0045): production over SFTP is written like test, but every run needs the person's confirmation.
    /// Cancelling writes nothing; the confirm button names the effect.
    private func checkProd(scheme: String) throws {
        try prepare("Prod", scheme)
        let id = try addTarget("Webseite Prod", stage: "prod")
        try mapRepository()
        let app = try openCompared(scheme, target: "Webseite Prod")
        openSourceSettings(app)
        XCTAssertEqual(find(app, app.buttons["deploy.uploadAll"]).label, "Auf Prod hochladen")
        choose(app, "about.php", "Überspringen")
        let sync = app.buttons["deploy.sync"]
        scrollUp(app, to: sync)
        XCTAssertTrue(sync.isEnabled, "production over SFTP is writable")
        try shot(app, "prod-auswahl", scheme)
        sync.tap()
        let summary = app.staticTexts["deploy.plan.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 120), "plan")
        assertNothingLoads(app)
        XCTAssertTrue(summary.label.hasPrefix("1 hochladen, 0 löschen"), summary.label)
        let run = app.buttons["deploy.plan.run"]
        run.tap()
        let alert = app.alerts["Das ist Produktion"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "confirmation")
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Webseite Prod' AND label CONTAINS 'sofort live'")).firstMatch.exists)
        XCTAssertTrue(alert.buttons["Ja, auf Prod hochladen"].firstMatch.exists)
        try shot(app, "prod-bestaetigen", scheme)
        alert.buttons["Abbrechen"].firstMatch.tap()  // the system alert lists its cancel button twice
        XCTAssertFalse(app.staticTexts["deploy.plan.result"].waitForExistence(timeout: 3), "cancelling runs nothing")
        let plans = try XCTUnwrap((try call("GET", "/v1/deploy-targets/\(id)/plans") as? [String: Any])?["items"] as? [[String: Any]])
        XCTAssertFalse(plans.contains { $0["state"] as? String == "succeeded" }, "nothing written after cancelling")
        run.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Ja, auf Prod hochladen"].firstMatch.tap()
        let result = app.staticTexts["deploy.plan.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 180), "run")
        assertNothingLoads(app)
        XCTAssertEqual(result.label, "1 Datei geschrieben.")
        try shot(app, "prod-ergebnis", scheme)
        app.terminate()
        try takeBack(id, prod: true)
    }

    /// Card 2A06456E: the target's own excludes, the defaults on top, and a saved change that the server keeps.
    private func checkExcludes(scheme: String) throws {
        try prepare("Ausschluesse", scheme)
        let id = try addTarget("Beispiel Test", excludes: ["*.log", "/public/_archiv"])
        let app = openProject(scheme)
        openMenu(app).tap()
        let target = targetRow(app, "Beispiel Test")
        XCTAssertTrue(target.waitForExistence(timeout: 30), "target list")
        target.tap()
        let row = app.buttons["deploy.excludes"]
        XCTAssertTrue(row.waitForExistence(timeout: 30), "excludes row")
        XCTAssertTrue(row.label.contains("2"), row.label)
        row.tap()
        let editor = app.textViews["deploy.excludes.editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "editor")
        XCTAssertEqual(editor.value as? String, "*.log\n/public/_archiv")
        XCTAssertTrue(app.descendants(matching: .any)["deploy.excludes.defaults"].exists, "defaults shown")
        let save = app.buttons["deploy.excludes.save"]
        XCTAssertFalse(save.isEnabled, "nothing changed yet")
        try shot(app, "deploy-ausschluesse", scheme)
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95)).tap()
        editor.typeText("\n/server")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.descendants(matching: .any)["deploy.excludes.saved"].waitForExistence(timeout: 30), "saved")
        try shot(app, "deploy-ausschluesse-gesichert", scheme)
        let stored = try XCTUnwrap(try call("GET", "/v1/deploy-targets/\(id)") as? [String: Any])
        XCTAssertEqual((stored["rules"] as? [String: Any])?["excludes"] as? [String], ["*.log", "/public/_archiv", "/server"])
        // Back on the target the count follows.
        back(app, from: "Ausschlüsse")
        XCTAssertTrue(app.buttons["deploy.excludes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["deploy.excludes"].label.contains("3"), app.buttons["deploy.excludes"].label)
    }

    private func check(scheme: String) throws {
        try prepare("Abgleich", scheme)
        try addTarget("Gleichstand", excludes: ["designer.html", "inc/**"])
        try addTarget("Webseite Test")
        let app = openProject(scheme)
        let entry = openMenu(app)
        try shot(app, "deploy-ziele-vorher", scheme)
        try delay(["deploy-targets": 6])
        entry.tap()
        try shotWhileLoading(app, "deploy-ziele-waehrend", scheme)
        let target = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Webseite Test'")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 30), "target list")
        assertNothingLoads(app)
        try shot(app, "deploy-ziele", scheme)
        try delay(["deploy-github": 6])
        target.tap()
        try shotWhileLoading(app, "deploy-laden-waehrend", scheme)

        // Nothing mapped yet: the reason is said in words, with a way to try again.
        let error = app.descendants(matching: .any).matching(identifier: "deploy.error").firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 60), "no repository mapped")
        assertNothingLoads(app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'kein passendes Repository'")).firstMatch.exists)
        try shot(app, "deploy-nicht-zugeordnet", scheme)
        try mapRepository()
        try delay([:])
        app.buttons["deploy.retry"].tap()

        let start = app.buttons["deploy.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 60), "branches loaded")
        if phone { // the page compares by itself first; the branch is folded away under "Stand ändern"
            XCTAssertTrue(app.staticTexts["deploy.source"].waitForExistence(timeout: 90), "first compare")
            assertNothingLoads(app)
            openSourceSettings(app)
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'main (Standard)' OR value CONTAINS 'main (Standard)'")).firstMatch.waitForExistence(timeout: 10))
        try shot(app, "deploy-auswahl", scheme)
        if phone { scrollUp(app, to: start) }
        try delay(["deploy-compare": 6])
        start.tap()
        try shotWhileLoading(app, "deploy-vergleich-waehrend", scheme)
        let source = app.staticTexts["deploy.source"]
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare result")
        assertNothingLoads(app)
        // The iPhone names the state in the web app's words.
        XCTAssertTrue(source.label.hasPrefix(phone ? "Lokal: GitHub alice/site, main" : "Verglichen mit alice/site, Branch main, Commit "), source.label)
        find(app, fileRow(app, "about.php"))
        try shot(app, "deploy-ergebnis", scheme)

        // Nothing new: the same state again. The indicator comes and goes, the result stays what it was.
        let again = app.buttons["deploy.start"]
        scrollUp(app, to: again)
        let first = source.label
        try delay(["deploy-compare": 6])
        again.tap()
        try shotWhileLoading(app, "deploy-erneut-waehrend", scheme)
        XCTAssertTrue(source.waitForExistence(timeout: 90), "second compare")
        assertNothingLoads(app)
        XCTAssertEqual(source.label, first, "nothing new")
        find(app, fileRow(app, "about.php"))
        XCTAssertFalse(error.exists, "no error for an unchanged state")
        try shot(app, "deploy-erneut-ergebnis", scheme)

        // A branch that does not exist: the reason, no result.
        openSourceSettings(app)
        let field = app.textFields["deploy.ref"]
        scrollUp(app, to: field)
        field.tap()
        field.typeText("gibt/es-nicht")
        try shot(app, "deploy-fehler-vorher", scheme)
        try delay(["deploy-compare": 6])
        field.typeText("\n")
        try shotWhileLoading(app, "deploy-fehler-waehrend", scheme)
        let missing = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Diesen Branch gibt es im Repository nicht'")).firstMatch
        XCTAssertTrue(missing.waitForExistence(timeout: 60), "missing branch is named")
        XCTAssertFalse(source.exists, "no result for a missing branch")
        assertNothingLoads(app)
        try shot(app, "deploy-fehler-branch", scheme)
        try delay([:])

        // Another branch from the list.
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "gibt/es-nicht".count))
        field.typeText("\n")
        openSourceSettings(app)
        find(app, app.descendants(matching: .any).matching(identifier: "deploy.branch").firstMatch) // above or below
        app.descendants(matching: .any).matching(identifier: "deploy.branch").firstMatch.tap()
        app.buttons["feature/neu"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        if phone { scrollUp(app, to: start) } // the iPhone has the button at the top
        for _ in 0..<6 where !start.isHittable { app.swipeUp(velocity: .slow) }
        start.tap()
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare of the branch")
        XCTAssertTrue(source.label.contains(phone ? "alice/site, feature/neu" : "Branch feature/neu"), source.label)
        find(app, fileRow(app, "aktion.php"))
        try shot(app, "deploy-branch", scheme)

        // No differences: a target without the server-only files against a branch with the server's content.
        if !phone { back(app, from: "Webseite Test") }
        targetRow(app, "Gleichstand").tap()
        XCTAssertTrue(app.buttons["deploy.start"].waitForExistence(timeout: 60), "choice of the second target")
        let ref = app.textFields["deploy.ref"]
        if phone {
            XCTAssertTrue(source.waitForExistence(timeout: 90), "the second target compares by itself")
            assertNothingLoads(app)
            openSourceSettings(app)
        }
        ref.tap()
        ref.typeText("wie-server\n")
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare without differences")
        assertNothingLoads(app)
        let none = app.staticTexts["Keine Unterschiede."]
        XCTAssertTrue(find(app, none).exists, "no differences is said")
        try shot(app, "deploy-gleich-keine", scheme)
        find(app, kind(app, "same")).tap()
        XCTAssertTrue(none.waitForNonExistence(timeout: 10), "the equal files are listed instead")
        try shot(app, "deploy-gleich-vorher", scheme)
        find(app, kind(app, phone ? "different" : "same")).tap()
        XCTAssertTrue(find(app, none).exists)
        // Another branch with differences: the sentence is gone, the files are listed.
        scrollUp(app, to: ref)
        ref.tap()
        ref.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "wie-server".count))
        ref.typeText("feature/neu\n")
        XCTAssertTrue(source.waitForExistence(timeout: 90), "compare with differences")
        assertNothingLoads(app)
        XCTAssertTrue(none.waitForNonExistence(timeout: 10), "the sentence is gone")
        find(app, fileRow(app, "aktion.php"))
        try shot(app, "deploy-gleich-weg", scheme)
        app.terminate()
    }

    /// A project without targets: a failed load says so and can be retried, the empty list says so, and both disappear.
    private func checkTargetList(scheme: String) throws {
        try prepare("Leer", scheme)
        let app = openProject(scheme)
        let entry = openMenu(app)
        try shot(app, "deploy-liste-vorher", scheme)
        try delay(["deploy-targets": 6], status: 500)
        entry.tap()
        try shotWhileLoading(app, "deploy-liste-waehrend", scheme)
        let error = app.descendants(matching: .any).matching(identifier: "deploy.error").firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 30), "failed load is said")
        assertNothingLoads(app)
        try shot(app, "deploy-liste-fehler", scheme)

        try delay(["deploy-targets": 6])
        app.buttons["deploy.retry"].tap()
        try shotWhileLoading(app, "deploy-liste-erneut-waehrend", scheme)
        // The iPhone shows the web app's card with the next step instead of an empty list.
        let empty = phone ? app.descendants(matching: .any).matching(identifier: "deploy.startCard").firstMatch
            : app.staticTexts["Noch keine Deploy-Ziele."]
        XCTAssertTrue(empty.waitForExistence(timeout: 30), "empty list is said")
        assertNothingLoads(app)
        XCTAssertFalse(error.exists, "the error is gone")
        try shot(app, "deploy-liste-leer", scheme)

        // A target is added in the web app: the next look shows it and the sentence is gone.
        app.buttons["Fertig"].tap()
        try addTarget("Webseite Test")
        try mapRepository() // the iPhone compares a lone target right away
        let reopen = openMenu(app)
        try shot(app, "deploy-liste-neu-vorher", scheme)
        reopen.tap()
        try shotWhileLoading(app, "deploy-liste-neu-waehrend", scheme)
        XCTAssertTrue(targetRow(app, "Webseite Test").waitForExistence(timeout: 30), "target list")
        assertNothingLoads(app)
        XCTAssertFalse(empty.exists, "the empty sentence is gone")
        XCTAssertFalse(error.exists)
        try shot(app, "deploy-liste-neu", scheme)
        app.terminate()
    }

    /// Leaving while each of the three requests is on the way: no indicator stays, no error appears, also not when the late
    /// answer would arrive, and opening again works.
    private func checkLeaving(scheme: String) throws {
        try prepare("Abbruch", scheme)
        try addTarget("Webseite Test")
        try mapRepository()
        let app = openProject(scheme)
        let error = app.descendants(matching: .any).matching(identifier: "deploy.error").firstMatch
        let start = app.buttons["deploy.start"]
        let source = app.staticTexts["deploy.source"]

        // 1. The target list: close the sheet.
        let entry = openMenu(app)
        try shot(app, "abbruch-ziele-vorher", scheme)
        try delay(["deploy-targets": 8])
        entry.tap()
        try shotWhileLoading(app, "abbruch-ziele-waehrend", scheme)
        app.buttons["Fertig"].tap()
        assertNothingLoads(app)
        assertNoLateError(app, error)
        try shot(app, "abbruch-ziele-nachher", scheme)
        try delay([:])
        openMenu(app).tap()
        let target = targetRow(app, "Webseite Test")
        XCTAssertTrue(target.waitForExistence(timeout: 30), "the list loads again")
        assertNothingLoads(app)
        XCTAssertFalse(error.exists)
        try shot(app, "abbruch-ziele-neu", scheme)

        // 2. Repository and branches: close the sheet (the iPhone shows the target right on the page), the iPad goes back.
        try delay(["deploy-github": 8])
        openTarget(app, "Webseite Test")
        leaveTarget(app, "Webseite Test")
        assertNothingLoads(app)
        assertNoLateError(app, error)
        try delay([:])
        openTarget(app, "Webseite Test", reopen: true)
        XCTAssertTrue(start.waitForExistence(timeout: 60), "branches load again")
        assertNothingLoads(app)
        XCTAssertFalse(error.exists)

        // 3. The compare.
        try delay(["deploy-compare": 8])
        start.tap()
        leaveTarget(app, "Webseite Test")
        assertNothingLoads(app)
        assertNoLateError(app, error)
        try delay([:])
        openTarget(app, "Webseite Test", reopen: true)
        XCTAssertTrue(start.waitForExistence(timeout: 60))
        assertNothingLoads(app)
        if phone { // the page compares again by itself
            XCTAssertTrue(source.waitForExistence(timeout: 90), "a fresh compare")
            assertNothingLoads(app)
        } else {
            XCTAssertFalse(source.exists, "no result of the abandoned compare")
        }
        XCTAssertFalse(error.exists)
        XCTAssertTrue(start.isEnabled, "a new compare can start")
        app.terminate()
    }

    /// Waits until the delayed answer of 8 s has arrived and checks that nothing complains.
    private func assertNoLateError(_ app: XCUIApplication, _ error: XCUIElement) {
        Thread.sleep(forTimeInterval: 9)
        XCTAssertFalse(error.exists, "no error after leaving")
        XCTAssertEqual(app.alerts.count, 0, "no alert after leaving")
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "no indicator after leaving")
    }

    private func openProject(_ scheme: String) -> XCUIApplication {
        // The first launch after an install answers 401 to its first requests; absorb it.
        let warm = launch(scheme); Thread.sleep(forTimeInterval: 6); warm.terminate()
        let app = launch(scheme)
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label == %@", projectName)).firstMatch
        for _ in 0..<14 where !(row.waitForExistence(timeout: 3) && row.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.exists, "project \(projectName)")
        row.tap()
        // A row under the call bar counts as hittable, but the bar takes the tap.
        if !app.navigationBars.buttons["Mehr"].waitForExistence(timeout: 10) {
            app.swipeUp(velocity: .slow)
            row.tap()
        }
        return app
    }

    /// Opens the project menu and returns its entry for the compare.
    private func openMenu(_ app: XCUIApplication) -> XCUIElement {
        let more = app.navigationBars.buttons["Mehr"]
        XCTAssertTrue(more.waitForExistence(timeout: 20), "project menu")
        more.tap()
        let entry = app.buttons["Deploy-Abgleich"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "menu entry")
        return entry
    }

    private var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// A row of the target list (iPad) or a key of the target picker (iPhone); one target alone is only named there.
    private func targetRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        guard phone else { return app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch }
        // By identifier and start of the label: the action of the page ("… auf Webseite Test hochladen") names the target too.
        let label = NSPredicate(format: "label BEGINSWITH %@", name)
        let key = app.buttons.matching(identifier: "deploy.target").matching(label).firstMatch
        if key.waitForExistence(timeout: 10) { return key }
        return app.staticTexts.matching(label).firstMatch
    }

    private func openTarget(_ app: XCUIApplication, _ name: String, reopen: Bool = false) {
        if phone, reopen { openMenu(app).tap() }
        let row = targetRow(app, name)
        XCTAssertTrue(row.waitForExistence(timeout: 30), name)
        row.tap()
    }

    /// Leaves the compare of a target: the iPhone closes the sheet, the iPad goes back to the list.
    private func leaveTarget(_ app: XCUIApplication, _ name: String) {
        if phone { app.buttons["Fertig"].tap() } else { back(app, from: name) }
    }

    private func back(_ app: XCUIApplication, from title: String) {
        let button = app.navigationBars[title].buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "back from \(title)")
        button.tap()
    }

    /// The spinner of a delayed request, photographed while it runs.
    private func shotWhileLoading(_ app: XCUIApplication, _ name: String, _ scheme: String) throws {
        // The iPhone page shows the web app's progress bar, the other screens a spinner. Look for both at once: waiting for
        // one after the other would outlast the delayed request.
        let deadline = Date(timeIntervalSinceNow: 5)
        var seen = false
        repeat { seen = app.activityIndicators.firstMatch.exists || (phone && app.progressIndicators.firstMatch.exists) }
        while !seen && Date() < deadline
        XCTAssertTrue(seen, "loading indicator \(name)")
        try shot(app, name, scheme)
    }

    private func assertNothingLoads(_ app: XCUIApplication) {
        XCTAssertTrue(app.activityIndicators.firstMatch.waitForNonExistence(timeout: 15), "loading indicator ends")
        if phone { XCTAssertTrue(app.progressIndicators.firstMatch.waitForNonExistence(timeout: 15), "progress bar ends") }
    }

    /// Replaces the rules of the proxy: seconds per rule, optionally answered with `status` instead of the server's answer.
    private func delay(_ rules: [String: Int], status forced: Int = 200) throws {
        var request = URLRequest(url: URL(string: "\(proxy)/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules.mapValues { ["delay": $0, "status": forced] })
        var status = 0
        let done = expectation(description: "proxy")
        URLSession.shared.dataTask(with: request) { _, r, _ in status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertEqual(status, 200, "proxy rules")
    }

    private func fileRow(_ app: XCUIApplication, _ path: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'deploy.file' AND label BEGINSWITH %@", path + ",")).firstMatch
    }

    private func kind(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "deploy.kind.\(name)").firstMatch
    }

    /// Scrolls the lazy list down, then up, until the element can be tapped. A row below the navigation bar of the compare
    /// counts as hittable, but the bar takes the tap, so it is scrolled out from under it first.
    @discardableResult private func find(_ app: XCUIApplication, _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let bar = app.navigationBars["Webseite Test"]
        func underBar() -> Bool { element.exists && bar.exists && element.frame.minY < bar.frame.maxY }
        func tappable() -> Bool { element.exists && element.isHittable && !underBar() }
        if element.waitForExistence(timeout: 2), tappable() { return element }
        for _ in 0..<3 where underBar() { app.swipeDown(velocity: .slow) }
        for _ in 0..<6 where !tappable() { app.swipeUp(velocity: .slow) }
        for _ in 0..<12 where !tappable() { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(element)", file: file, line: line)
        return element
    }

    /// The iPhone folds the tab bar away while scrolled down; at the top only a tap on the folded tab brings it back.
    private func tabButton(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let button = app.tabBars.buttons[name]
        for _ in 0..<8 where !button.exists {
            let folded = app.tabBars.buttons.matching(NSPredicate(format: "value == 'Reduziert'")).firstMatch
            if folded.exists { folded.tap() } else { app.swipeDown() }
        }
        return button
    }

    private func scrollUp(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(element)")
    }

    private func shot(_ app: XCUIApplication, _ name: String, _ scheme: String) throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name)-\(scheme)"; attachment.lifetime = .keepAlways; add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(scheme).png"))
        }
    }

    private func launch(_ scheme: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", scheme, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    // MARK: Server setup

    /// A project of its own.
    private func prepare(_ name: String, _ scheme: String) throws {
        projectName = "\(name) \(scheme) \(Int(Date().timeIntervalSince1970) % 100_000)"
        projectID = try string(try call("POST", "/v1/projects", body: ["name": projectName]), "id")
    }

    /// One SFTP target of the project with a confirmed host key.
    @discardableResult private func addTarget(_ name: String, stage: String = "test", excludes: [String] = []) throws -> String {
        // The password of the throw-away SFTP container (main repository, scripts/test-deploy-servers.sh).
        var body: [String: Any] = ["name": name, "stage": stage, "protocol": "sftp", "host": "127.0.0.1", "port": sftpPort,
                                   "basePath": "site", "username": "deploy", "password": "sftp-Geheim-41d9"]
        if !excludes.isEmpty { body["rules"] = ["excludes": excludes] }
        let target = try string(try call("POST", "/v1/projects/\(projectID)/deploy-targets", body: body, expect: 201), "id")
        let tested = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(target)/test") as? [String: Any])
        let offered = try XCTUnwrap(tested["offeredHostKey"] as? [String: Any], "\(tested)")
        _ = try call("POST", "/v1/deploy-targets/\(target)/host-key", body: ["fingerprint": try string(offered, "fingerprint")])
        return target
    }

    /// Connects the GitHub account "alice" of the stand-in (once per server) and releases her repository for the project.
    private func mapRepository() throws {
        var connections = try XCTUnwrap((try call("GET", "/v1/github") as? [String: Any])?["connections"] as? [[String: Any]])
        if connections.isEmpty {
            let state = try XCTUnwrap(URLComponents(string: try string(try call("POST", "/v1/github/connect", body: ["mode": "install"]), "url"))?
                .queryItems?.first { $0.name == "state" }?.value)
            var install = try XCTUnwrap(URLComponents(string: "\(github)/fake/install"))
            install.queryItems = [URLQueryItem(name: "user", value: "alice"), URLQueryItem(name: "state", value: state)]
            let back = try XCTUnwrap(try redirect(try XCTUnwrap(install.url)).queryItems)
            func value(_ name: String) throws -> String { try XCTUnwrap(back.first { $0.name == name }?.value, name) }
            let done = try XCTUnwrap(try call("POST", "/v1/github/setup", body: [
                "state": try value("state"), "installationID": try value("installation_id"), "code": try value("code")]) as? [String: Any])
            connections = try XCTUnwrap(done["connections"] as? [[String: Any]])
        }
        let connection = try string(try XCTUnwrap(connections.first), "id")
        _ = try call("POST", "/v1/projects/\(projectID)/github-repositories", body: ["connectionID": connection, "repository": "alice/site"], expect: nil)
    }

    private func string(_ object: Any, _ key: String) throws -> String {
        try XCTUnwrap((object as? [String: Any])?[key] as? String, "\(key) in \(object)")
    }

    /// `expect: nil` accepts any success status.
    @discardableResult
    private func call(_ method: String, _ path: String, body: [String: Any]? = nil, expect: Int? = nil) throws -> Any {
        var request = URLRequest(url: URL(string: "\(server)\(path)")!)
        request.httpMethod = method
        request.timeoutInterval = 200
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        var data: Data?; var status = 0
        let done = expectation(description: path)
        URLSession.shared.dataTask(with: request) { d, r, _ in data = d; status = (r as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill() }.resume()
        wait(for: [done], timeout: 210)
        let text = String(decoding: data ?? Data(), as: UTF8.self)
        if let expect { XCTAssertEqual(status, expect, "\(method) \(path): \(text)") }
        else { XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(text)") }
        return (data?.isEmpty ?? true) ? [String: Any]() : try JSONSerialization.jsonObject(with: data ?? Data())
    }

    /// The target of one redirect of the stand-in, without following it.
    private func redirect(_ url: URL) throws -> URLComponents {
        final class Stay: NSObject, URLSessionTaskDelegate {
            func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
        }
        let session = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var location: String?
        let done = expectation(description: "redirect")
        session.dataTask(with: url) { _, r, _ in location = (r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"); done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        return try XCTUnwrap(URLComponents(string: try XCTUnwrap(location, "redirect of \(url.path)")))
    }

    /// The iPhone keeps repository, branch and commit folded away under "Stand ändern".
    private func openSourceSettings(_ app: XCUIApplication) {
        guard phone, !app.textFields["deploy.ref"].exists else { return }
        let toggle = app.buttons["deploy.sourceSettings"]
        for _ in 0..<8 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        toggle.tap()
    }
}
