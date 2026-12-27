import XCTest

/// Card FC0F92F0: chat, deploy and settings of the iPhone look and read like the phone view of the web app.
/// Run with `TODO_UITEST_SEEDS="FEED STATE BOARD W3 CHAT" TODO_DEPLOY_UI_CLASS=PhonePagesUITests scripts/deploy-ui-e2e.sh`
/// (real server, SFTP container, GitHub stand-in). Pictures of the pages are attached and written to `TODO_TOUR_OUT`;
/// the lines `TEMPO` hold the time from a tap until the page shows its content.
final class PhonePagesUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = "", token = "", helper = "", sftpPort = 0

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let helper = env["TODO_UITEST_HELPER"],
              let port = env["TODO_UITEST_SFTP_PORT"].flatMap(Int.init)
        else { throw XCTSkip("deploy servers not set (scripts/deploy-ui-e2e.sh)") }
        self.server = server; self.token = token; self.helper = helper; sftpPort = port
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
        XCTAssertTrue(card.waitForExistence(timeout: 20), "conversation at a card")
        card.tap()
        XCTAssertTrue(app.buttons["chat.openCard"].waitForExistence(timeout: 20), "card conversation")
        try await shot("\(look)-cardchat")
        app.buttons["chat.back"].tap()

        // Deploy: the targets of the same project.
        let deployTab = app.buttons.matching(NSPredicate(format: "label == 'Deploy'")).firstMatch
        XCTAssertTrue(deployTab.waitForExistence(timeout: 20), "tab Deploy")
        start = Date()
        deployTab.tap()
        XCTAssertTrue(app.buttons["deploy.target"].firstMatch.waitForExistence(timeout: 40), "the targets")
        tempo("deploy-first-content", start)
        try await shot("\(look)-deploy-loading")
        // The page compares by itself, as in the web app.
        XCTAssertTrue(app.staticTexts["deploy.source"].waitForExistence(timeout: 90), "compare result")
        tempo("deploy", start)
        XCTAssertTrue(app.buttons["Webseite Live · Prod"].exists, "the other target in the picker")
        try await shot("\(look)-deploy")
        app.swipeUp()
        try await shot("\(look)-deploy-files")
        let source = app.buttons["deploy.sourceSettings"]
        for _ in 0..<8 where !(source.exists && source.isHittable) { app.swipeUp() }
        source.tap()
        let ref = app.textFields["deploy.ref"]
        for _ in 0..<5 where !(ref.exists && ref.isHittable) { app.swipeUp() }
        ref.tap()
        ref.typeText("gibt-es-nicht\n")
        XCTAssertTrue(app.staticTexts["deploy.error"].firstMatch.waitForExistence(timeout: 60)
                      || app.descendants(matching: .any)["deploy.error"].exists, "the error says what is wrong")
        for _ in 0..<3 where !app.buttons["deploy.retry"].isHittable { app.swipeDown() }
        try await shot("\(look)-deploy-error")
        app.navigationBars.buttons["Fertig"].tap()

        // Settings: the list of pages, then the page with the colour scheme.
        app.tabBars.buttons["Projekte"].tap()
        let menu = app.buttons["accountMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        start = Date()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.textFields["settings.search"].waitForExistence(timeout: 20), "list of pages")
        tempo("settings", start)
        for page in ["account", "signIn", "appearance", "teams", "agentAccess", "help"] {
            XCTAssertTrue(app.buttons["settings.page.\(page)"].exists, "entry \(page)")
        }
        try await shot("\(look)-settings")
        app.buttons["settings.page.appearance"].tap()
        XCTAssertTrue(app.segmentedControls["settings.scheme"].waitForExistence(timeout: 20), "appearance")
        try await shot("\(look)-appearance")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["settings.page.account"].tap()
        XCTAssertTrue(app.staticTexts["alice"].waitForExistence(timeout: 20) || app.navigationBars.firstMatch.exists, "account page")
        try await shot("\(look)-account")

        // Empty states: a project without messages and without a target.
        app.tabBars.buttons["Projekte"].tap()
        app.tabBars.buttons["Projekte"].tap()
        openProject(Self.emptyProject)
        XCTAssertTrue(chatTab.waitForExistence(timeout: 20), "tab Chat of the empty project")
        chatTab.tap()
        XCTAssertTrue(app.buttons["chat.row.project"].waitForExistence(timeout: 20), "empty conversations")
        try await shot("\(look)-empty-chat")
        deployTab.tap()
        XCTAssertTrue(app.buttons["deploy.addTarget"].waitForExistence(timeout: 30), "next step without a target")
        try await shot("\(look)-empty-deploy")
    }

    @MainActor private func openProject(_ name: String) {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        for _ in 0..<8 where !(row.waitForExistence(timeout: 5) && row.isHittable) { app.swipeUp() }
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
