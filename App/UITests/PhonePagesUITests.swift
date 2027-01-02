import XCTest

/// Card FC0F92F0: chat, deploy and settings of the iPhone look and read like the phone view of the web app.
/// Chat, settings and the empty states need only the seeded backend (CI: group "chat"). The deploy page needs an SFTP server
/// too: `TODO_UITEST_SEEDS="FEED STATE BOARD W3 CHAT" TODO_DEPLOY_UI_CLASS=PhonePagesUITests scripts/deploy-ui-e2e.sh`
/// (real server, SFTP container, GitHub stand-in). Pictures of the pages are attached and written to `TODO_TOUR_OUT`;
/// the lines `TEMPO` hold the time from a tap until the page shows its content.
final class PhonePagesUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = "", token = "", helper = ""
    /// Only with the SFTP container of scripts/deploy-ui-e2e.sh; without it the deploy page with a target is left out.
    private var sftpPort: Int?

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Only testPadPictures runs on the iPad.
        try XCTSkipIf((UIDevice.current.userInterfaceIdiom == .pad) != name.contains("testPad"), "other device")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let helper = env["TODO_UITEST_HELPER"]
        else { throw XCTSkip("no backend (scripts/ui-tests.sh)") }
        self.server = server; self.token = token; self.helper = helper; sftpPort = env["TODO_UITEST_SFTP_PORT"].flatMap(Int.init)
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "YES"]
        try seedDeploy()
    }

    @MainActor func testPagesLight() async throws { try await tour("light", size: nil) }
    @MainActor func testPagesDark() async throws { try await tour("dark", size: nil) }
    @MainActor func testPagesLargeText() async throws { try await tour("large", size: "accessibility-large") }

    @MainActor private func tour(_ look: String, size: String?) async throws {
        try await help("/appearance/\(look == "dark" ? "dark" : "light")")
        try await help("/size/\(size ?? "large")")
        addTeardownBlock { try await self.help("/appearance/light"); try await self.help("/size/large") }
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 40), "signed in")

        // Chat: the list of conversations, then the project chat.
        app.tabBars.buttons["Projekte"].tap()
        openProject("Todolino")
        let chatTab = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chat'")).firstMatch
        XCTAssertTrue(chatTab.waitForExistence(timeout: 20), "tab Chat")
        var start = Date()
        chatTab.tap()
        let row = app.buttons["chat.row.project"]
        XCTAssertTrue(row.waitForExistence(timeout: 20), "conversations")
        tempo("chat-list", start)
        try await shot("\(look)-chat")
        row.tap()
        XCTAssertTrue(app.textFields["chat.field"].waitForExistence(timeout: 20) || app.textViews["chat.field"].exists, "the conversation has its field")
        try await shot("\(look)-thread")
        app.buttons["chat.back"].tap()
        let card = app.buttons["chat.row.card"].firstMatch
        for _ in 0..<4 where !(card.waitForExistence(timeout: 3) && card.frame.midY < app.frame.height - 200) { app.swipeUp() } // large text
        XCTAssertTrue(card.waitForExistence(timeout: 20), "conversation at a card")
        card.tap()
        XCTAssertTrue(app.buttons["chat.openCard"].waitForExistence(timeout: 20), "card conversation")
        try await shot("\(look)-cardchat")
        app.buttons["chat.back"].tap()

        let deployTab = app.buttons.matching(NSPredicate(format: "label == 'Deploy'")).firstMatch
        if sftpPort != nil { try await deploy(look, deployTab) }
        // Scrolling folds the tab bar away; scrolling back brings it.
        for _ in 0..<8 where !app.tabBars.buttons["Projekte"].exists { app.swipeDown() }

        // Settings: the list of pages, then the page with the colour scheme.
        app.tabBars.buttons["Projekte"].tap()
        let menu = app.buttons["accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        start = Date()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.textFields["settings.search"].waitForExistence(timeout: 20), "list of pages")
        tempo("settings", start)
        // The seeded account administers the instance, so the list is the whole one of the web app.
        for page in ["account", "signIn", "appearance", "teams", "agentAccess", "help",
                     "adminAccounts", "adminServer", "adminDelivery", "adminRules"] {
            XCTAssertTrue(app.buttons["settings.page.\(page)"].exists, "entry \(page)")
        }
        try await shot("\(look)-settings")
        app.swipeUp()
        try await shot("\(look)-settings-admin")
        app.swipeDown()
        app.buttons["settings.page.appearance"].tap()
        XCTAssertTrue(app.segmentedControls["settings.scheme"].waitForExistence(timeout: 20), "appearance")
        try await shot("\(look)-appearance")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["settings.page.account"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'alice'")).firstMatch.waitForExistence(timeout: 20), "account page")
        try await shot("\(look)-account")
        let data = app.descendants(matching: .any)["settings.web.data"].firstMatch
        for _ in 0..<6 where !(data.exists && data.isHittable) { app.swipeUp() }
        XCTAssertTrue(data.exists, "what only the web app has stays reachable")
        app.navigationBars.buttons.firstMatch.tap()
        // Search narrows the list, as in the web app.
        let search = app.textFields["settings.search"]
        search.tap(); search.typeText("zzz")
        XCTAssertTrue(app.staticTexts["Keine passende Einstellung gefunden."].waitForExistence(timeout: 10), "empty search")
        try await shot("\(look)-settings-empty")
        app.navigationBars.buttons.firstMatch.tap() // out of the settings, with the keyboard of the search

        // Empty states: a project without messages and without a target. With large text the bar is folded after the settings.
        for _ in 0..<8 where !app.tabBars.buttons["Projekte"].waitForExistence(timeout: 2) { app.swipeDown() }
        app.tabBars.buttons["Projekte"].tap()
        // The second tap pops to the list; with large text the bar folds away once the list is there.
        if app.tabBars.buttons["Projekte"].waitForExistence(timeout: 3) { app.tabBars.buttons["Projekte"].tap() }
        openProject(Self.emptyProject)
        XCTAssertTrue(chatTab.waitForExistence(timeout: 20), "tab Chat of the empty project")
        chatTab.tap()
        XCTAssertTrue(app.buttons["chat.row.project"].waitForExistence(timeout: 20), "empty conversations")
        try await shot("\(look)-empty-chat")
        deployTab.tap()
        XCTAssertTrue(app.buttons["deploy.addTarget"].waitForExistence(timeout: 30), "next step without a target")
        try await shot("\(look)-empty-deploy")
    }

    /// Time from a tap to the content of chat, deploy and settings, three runs each. It looks only for texts both the old and
    /// the new pages show, so the same file measures a build of main next to this one.
    @MainActor func testTempo() async throws {
        guard sftpPort != nil else { throw XCTSkip("a measurement, run locally (scripts/deploy-ui-e2e.sh)") }
        try await help("/appearance/light"); try await help("/size/large")
        for _ in 0..<3 {
            // Each measurement starts from a fresh launch: inside a project there is no way to the account menu.
            try relaunch()
            app.buttons["accountMenu"].tap()
            let settings = app.buttons["Einstellungen"]
            XCTAssertTrue(settings.waitForExistence(timeout: 10))
            try measure("settings", until: "Darstellung") { settings.tap() }
            try relaunch()
            app.tabBars.buttons["Projekte"].tap()
            openProject("Todolino")
            let chatTab = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chat'")).firstMatch
            XCTAssertTrue(chatTab.waitForExistence(timeout: 20), "tab Chat")
            try await Task.sleep(for: .seconds(2))
            try measure("chat", until: "Chat sichtbar machen") { chatTab.tap() }
            if sftpPort != nil {
                try await Task.sleep(for: .seconds(2))
                let deployTab = app.buttons.matching(NSPredicate(format: "label == 'Deploy'")).firstMatch
                try measure("deploy", until: "Webseite Test") { deployTab.tap() }
            }
        }
    }

    @MainActor private func relaunch() throws {
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 40), "signed in")
    }

    @MainActor private func measure(_ name: String, until text: String, _ act: () -> Void) throws {
        let content = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        let start = Date()
        act()
        XCTAssertTrue(content.waitForExistence(timeout: 60), "\(name): \(text)")
        tempo(name, start)
    }

    /// The iPad stays as it was: the same file pictures a build of main and of this branch for a comparison.
    @MainActor func testPadPictures() async throws {
        try await help("/appearance/light"); try await help("/size/large")
        app.launch()
        XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 40), "signed in")
        // The iPad starts with its sidebar hidden in portrait.
        let sidebar = app.buttons["Seitenleiste einblenden"]
        if sidebar.waitForExistence(timeout: 5) { sidebar.tap() }
        // The sidebar row, not the header or a card that names the project.
        let rows = app.staticTexts.matching(NSPredicate(format: "label == 'Todolino'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20), "projects in the sidebar")
        try XCTUnwrap(rows.allElementsBoundByIndex.first { $0.frame.minX < 200 && $0.frame.minY > 300 }, "sidebar row").tap()
        let chatTab = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chat'")).firstMatch
        XCTAssertTrue(chatTab.waitForExistence(timeout: 20), "tab Chat")
        chatTab.tap()
        try await Task.sleep(for: .seconds(4))
        try await shot("pad-chat")
        if sftpPort != nil {
            app.buttons.matching(NSPredicate(format: "label == 'Deploy'")).firstMatch.tap()
            try await Task.sleep(for: .seconds(8))
            try await shot("pad-deploy")
        }
        // A hidden sidebar keeps its avatar in the tree, just not on screen.
        if !app.buttons["accountMenu"].isHittable, sidebar.exists { sidebar.tap() }
        if app.buttons["accountMenu"].waitForExistence(timeout: 5) { app.buttons["accountMenu"].tap() }
        let entry = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Einstellungen'")).firstMatch
        if !entry.waitForExistence(timeout: 5) { app.buttons["accountMenu"].press(forDuration: 0.1) }
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "entry of the settings")
        entry.tap()
        try await Task.sleep(for: .seconds(3))
        try await shot("pad-settings")
    }

    /// Without the right to change the project the deploy page says so instead of offering the action (needs the seed READONLY).
    @MainActor func testDeployReadOnly() async throws {
        guard let sftpPort else { throw XCTSkip("needs the SFTP container (scripts/deploy-ui-e2e.sh)") }
        let projects = try items(call("GET", "/v1/projects"))
        guard let project = projects.first(where: { $0["name"] as? String == "Nur Lesen" })?["id"] as? String
        else { throw XCTSkip("seed READONLY missing") }
        let me = try XCTUnwrap(try XCTUnwrap(try call("GET", "/v1/me") as? [String: Any])["id"] as? String)
        if try items(call("GET", "/v1/projects/\(project)/deploy-targets")).isEmpty {
            _ = try call("POST", "/v1/projects/\(project)/deploy-targets",
                         body: ["name": "Webseite Live", "stage": "prod", "protocol": "sftp", "host": "127.0.0.1", "port": sftpPort,
                                "basePath": "site", "username": "deploy", "password": "sftp-Geheim-41d9"])
            _ = try call("PUT", "/v1/projects/\(project)/grants", body: ["principalType": "person", "principalID": me, "role": "read"])
        }
        for look in ["light", "dark"] {
            try await help("/appearance/\(look)")
            app.launch()
            XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 40), "signed in")
            app.tabBars.buttons["Projekte"].tap()
            openProject("Nur Lesen")
            let deployTab = app.buttons.matching(NSPredicate(format: "label == 'Deploy'")).firstMatch
            XCTAssertTrue(deployTab.waitForExistence(timeout: 20), "tab Deploy")
            deployTab.tap()
            XCTAssertTrue(app.descendants(matching: .any)["deploy.locked"].firstMatch.waitForExistence(timeout: 40), "locked card")
            XCTAssertFalse(app.buttons["deploy.sync"].exists, "no action without the right")
            try await shot("\(look)-deploy-readonly")
        }
        try await help("/appearance/light")
    }

    private func items(_ answer: Any?) throws -> [[String: Any]] {
        try XCTUnwrap((answer as? [[String: Any]]) ?? (answer as? [String: Any])?["items"] as? [[String: Any]])
    }

    /// The deploy page of the same project: compare, waiting approval, history, filter and error, as in the web app.
    @MainActor private func deploy(_ look: String, _ deployTab: XCUIElement) async throws {
        XCTAssertTrue(deployTab.waitForExistence(timeout: 20), "tab Deploy")
        var start = Date()
        deployTab.tap()
        XCTAssertTrue(app.buttons["deploy.target"].firstMatch.waitForExistence(timeout: 40), "the targets")
        tempo("deploy-first-content", start)
        try await shot("\(look)-deploy-loading")
        // The page compares by itself, as in the web app.
        XCTAssertTrue(app.staticTexts["deploy.source"].waitForExistence(timeout: 90), "compare result")
        tempo("deploy", start)
        XCTAssertTrue(app.staticTexts["deploy.server"].label.hasPrefix("Verbunden mit 127.0.0.1/site"), app.staticTexts["deploy.server"].label)
        // Production is chosen first, as in the web app: the one action asks for approval, the conflict is left out.
        let sync = app.buttons["deploy.sync"]
        XCTAssertTrue(sync.waitForExistence(timeout: 10), "the one action")
        XCTAssertTrue(sync.label.hasSuffix("zur Freigabe"), sync.label)
        XCTAssertTrue(app.staticTexts["deploy.selection"].label.contains("1 ungelöster Konflikt"), app.staticTexts["deploy.selection"].label)
        try await shot("\(look)-deploy-production")
        // The test target, where a proposal waits.
        app.buttons["Webseite Test · Test"].tap()
        XCTAssertTrue(app.staticTexts["1 Vorschlag wartet auf Freigabe"].waitForExistence(timeout: 90)
                      || app.otherElements["deploy.pending"].exists, "waiting approval")
        for _ in 0..<8 where !sync.waitForExistence(timeout: 8) { app.swipeUp() } // large text: further down
        XCTAssertTrue(sync.exists, "compared again")
        XCTAssertTrue(sync.label.hasSuffix("mit Webseite Test synchronisieren"), sync.label)
        try await shot("\(look)-deploy")
        // The waiting proposal opens its plan and leads back.
        let history = app.buttons["deploy.history"]
        // Clear of both bars: with large text the button can stand below the middle as well as above the screen.
        for _ in 0..<12 where !(history.exists && history.isHittable && history.frame.midY > 140 && history.frame.midY < app.frame.height - 200) {
            if history.exists && history.frame.midY >= app.frame.height - 200 { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
        }
        start = Date()
        history.tap()
        for _ in 0..<4 where !app.buttons["deploy.history.open"].firstMatch.waitForExistence(timeout: 8) { app.swipeUp() }
        XCTAssertTrue(app.buttons["deploy.history.open"].firstMatch.exists, "history")
        tempo("deploy-history", start)
        try await shot("\(look)-deploy-history")
        XCTAssertTrue(app.staticTexts["wartet auf Freigabe"].exists, "the state in words")
        app.navigationBars.buttons.firstMatch.tap()
        let same = app.buttons["deploy.kind.same"]
        XCTAssertTrue(same.waitForExistence(timeout: 10))
        for _ in 0..<5 where !same.isHittable { app.swipeUp() }
        same.tap()
        XCTAssertTrue(same.isSelected, "one filter at a time")
        app.buttons["deploy.kind.different"].tap()
        app.swipeUp()
        try await shot("\(look)-deploy-files")
        let source = app.buttons["deploy.sourceSettings"]
        for _ in 0..<8 where !(source.exists && source.isHittable) { app.swipeUp() }
        source.tap()
        app.swipeUp()
        try await shot("\(look)-deploy-source")
        let ref = app.textFields["deploy.ref"]
        for _ in 0..<5 where !(ref.exists && ref.isHittable) { app.swipeDown() }
        ref.tap()
        ref.typeText("gibt-es-nicht\n")
        XCTAssertTrue(app.staticTexts["deploy.error"].firstMatch.waitForExistence(timeout: 60)
                      || app.descendants(matching: .any)["deploy.error"].exists, "the error says what is wrong")
        for _ in 0..<3 where !app.buttons["deploy.retry"].isHittable { app.swipeDown() }
        try await shot("\(look)-deploy-error")
    }

    @MainActor private func openProject(_ name: String) {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        // Clear of the bars at the bottom: a row below them counts as hittable, but the tap goes into the bar.
        let limit = app.frame.height - 200
        // The list keeps its scroll position: look further down first, then back up.
        for i in 0..<16 where !(row.waitForExistence(timeout: 2) && row.isHittable && row.frame.midY < limit) {
            if i < 8 { app.swipeUp() } else { app.swipeDown() }
        }
        row.tap()
    }

    @MainActor private func tempo(_ name: String, _ start: Date) {
        print("TEMPO \(name) \(String(format: "%.2f", Date().timeIntervalSince(start)))")
    }

    @MainActor private func shot(_ name: String) async throws {
        try await Task.sleep(for: .seconds(2))
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = "app-\(name)"; attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("app-\(name).png"))
        }
    }

    private func help(_ path: String) async throws {
        _ = try await URLSession.shared.data(from: URL(string: helper + path)!)
    }

    // MARK: Data

    private static let emptyProject = "Neue Webseite"

    /// Two targets and the repository at the project "Todolino" of the chat seed; a second run finds them.
    private func seedDeploy() throws {
        let answer = try call("GET", "/v1/projects")
        let projects = try XCTUnwrap((answer as? [[String: Any]]) ?? (answer as? [String: Any])?["items"] as? [[String: Any]])
        let project = try XCTUnwrap(projects.first { $0["name"] as? String == "Todolino" }?["id"] as? String, "chat seed")
        if !projects.contains(where: { $0["name"] as? String == Self.emptyProject }) {
            _ = try call("POST", "/v1/projects", body: ["name": Self.emptyProject])
        }
        guard let sftpPort else { return }
        let existing = try call("GET", "/v1/projects/\(project)/deploy-targets")
        let targets = (existing as? [[String: Any]]) ?? (existing as? [String: Any])?["items"] as? [[String: Any]] ?? []
        guard targets.isEmpty else { return }
        for (name, stage) in [("Webseite Test", "test"), ("Webseite Live", "prod")] {
            let body: [String: Any] = ["name": name, "stage": stage, "protocol": "sftp", "host": "127.0.0.1", "port": sftpPort,
                                       "basePath": "site", "username": "deploy", "password": "sftp-Geheim-41d9"]
            let target = try XCTUnwrap((try call("POST", "/v1/projects/\(project)/deploy-targets", body: body) as? [String: Any])?["id"] as? String)
            let tested = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(target)/test") as? [String: Any])
            let key = try XCTUnwrap((tested["offeredHostKey"] as? [String: Any])?["fingerprint"] as? String, "\(tested)")
            _ = try call("POST", "/v1/deploy-targets/\(target)/host-key", body: ["fingerprint": key])
        }
        let github = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_GITHUB_URL"])
        var connections = try XCTUnwrap((try call("GET", "/v1/github") as? [String: Any])?["connections"] as? [[String: Any]])
        if connections.isEmpty {
            let connect = try XCTUnwrap((try call("POST", "/v1/github/connect", body: ["mode": "install"]) as? [String: Any])?["url"] as? String)
            let state = try XCTUnwrap(URLComponents(string: connect)?.queryItems?.first { $0.name == "state" }?.value)
            var install = try XCTUnwrap(URLComponents(string: "\(github)/fake/install"))
            install.queryItems = [URLQueryItem(name: "user", value: "alice"), URLQueryItem(name: "state", value: state)]
            let back = try redirect(try XCTUnwrap(install.url))
            func value(_ name: String) throws -> String { try XCTUnwrap(back.first { $0.name == name }?.value, name) }
            let done = try XCTUnwrap(try call("POST", "/v1/github/setup", body: [
                "state": try value("state"), "installationID": try value("installation_id"), "code": try value("code")]) as? [String: Any])
            connections = try XCTUnwrap(done["connections"] as? [[String: Any]])
        }
        let connection = try XCTUnwrap(connections.first?["id"] as? String)
        _ = try call("POST", "/v1/projects/\(project)/github-repositories", body: ["connectionID": connection, "repository": "alice/site"])
        // One proposal that waits for approval, so the page shows it.
        let test = try XCTUnwrap(((try call("GET", "/v1/projects/\(project)/deploy-targets") as? [String: Any])?["items"] as? [[String: Any]])?
            .first { $0["name"] as? String == "Webseite Test" }?["id"] as? String)
        let planned = try XCTUnwrap(try call("POST", "/v1/deploy-targets/\(test)/plans", body: ["repository": "alice/site"]) as? [String: Any])
        let plan = try XCTUnwrap((planned["plan"] as? [String: Any])?["id"] as? String, "\(planned)")
        _ = try call("POST", "/v1/deploy-plans/\(plan)/request", body: [:])
    }

    private final class Box: @unchecked Sendable { var data = Data(); var response: HTTPURLResponse? }

    private func send(_ request: URLRequest, delegate: URLSessionTaskDelegate? = nil) throws -> Box {
        let box = Box(), done = DispatchSemaphore(value: 0)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        session.dataTask(with: request) { data, response, _ in
            box.data = data ?? Data(); box.response = response as? HTTPURLResponse; done.signal()
        }.resume()
        XCTAssertEqual(done.wait(timeout: .now() + 60), .success, request.url?.path ?? "")
        return box
    }

    private func call(_ method: String, _ path: String, body: [String: Any]? = nil) throws -> Any? {
        var request = URLRequest(url: URL(string: server + path)!)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let box = try send(request)
        XCTAssertLessThan(box.response?.statusCode ?? 0, 300, "\(method) \(path): \(String(decoding: box.data, as: UTF8.self))")
        return try? JSONSerialization.jsonObject(with: box.data)
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    /// The query of the address the GitHub stand-in sends the browser back to.
    private func redirect(_ url: URL) throws -> [URLQueryItem] {
        let box = try send(URLRequest(url: url), delegate: NoRedirect())
        let location = try XCTUnwrap(box.response?.value(forHTTPHeaderField: "Location"))
        return try XCTUnwrap(URLComponents(string: location)?.queryItems)
    }
}
