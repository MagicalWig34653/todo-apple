import XCTest

/// Card 622FE789 on the iPhone against the real local backend: check off a task with the new key (checked on the server,
/// the day meter follows), talk key and system tab bar, in grey, cream and dark. The pictures are attached to the result
/// bundle. Needs `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` / `TODO_UITEST_HELPER` (`scripts/ui-tests.sh`).
@MainActor
final class DeviceLookUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private let projectName = "Gartenhaus Seeblick"
    private var projectID = ""

    override func setUp() async throws {
        // Not `false`: a failing async test on the main actor stalls xcodebuild.
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone tab bar")
        let project = try await request("POST", "/v1/projects", body: ["name": projectName])
        projectID = try XCTUnwrap((project as? [String: Any])?["id"] as? String, "created project")
        let due = ISO8601DateFormatter().string(from: Date().addingTimeInterval(120))
        for (title, priority) in [("Farbe für die Fassade kaufen", 3), ("Dielen abschleifen", 2), ("Schrauben nachbestellen", 1)] {
            let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": title])
            let id = try XCTUnwrap((task as? [String: Any])?["id"] as? String, "created task")
            _ = try await request("PUT", "/v1/planning/tasks/\(id)", body: ["dueAt": due, "priority": priority, "reminders": [String]()])
        }
    }

    func testCheckOffTalkKeyAndTabBar() async throws {
        try await helper("/appearance/light")
        launch()
        let meter = app.descendants(matching: .any)["day.meter"].firstMatch
        XCTAssertTrue(app.buttons["phone.entry"].waitForExistence(timeout: 10), "talk key")
        XCTAssertTrue(meter.waitForExistence(timeout: 10), "day meter")
        try await attach("01-grey-for-you")
        app.swipeUp()
        try await attach("04-grey-bar-minimized")
        // The minimized bar only comes back at the top of the list; start again instead of scrolling.
        app.terminate()
        launch()

        openProject(projectName)
        try await attach("02-grey-list")
        let before = meter.label + " " + ((meter.value as? String) ?? "")
        let open = app.buttons.matching(identifier: "Als erledigt markieren")
        let check = open.count > 0 ? open.firstMatch : app.buttons["Als erledigt markieren"].firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 10), "check key")
        check.tap()
        var done = 0
        for _ in 0..<40 where done == 0 {
            try await Task.sleep(for: .milliseconds(500))
            done = try await doneTasks()
        }
        XCTAssertEqual(done, 1, "the server has the task as done")
        try await Task.sleep(for: .seconds(2))
        XCTAssertNotEqual(meter.label + " " + ((meter.value as? String) ?? ""), before, "the day meter follows: \(before)")
        try await attach("03-grey-checked")

        let board = app.segmentedControls["project.layout"].buttons["Board"]
        XCTAssertTrue(board.waitForExistence(timeout: 10), "board switch")
        board.tap()
        try await attach("05-grey-board")

        try await helper("/appearance/dark")
        try await attach("06-dark-board")
        app.segmentedControls["project.layout"].buttons["Liste"].tap()
        try await attach("07-dark-list")
        // A scrolled tab bar is minimized (iOS 26) and only shows the selected tab until the list moves back.
        if !app.tabBars.buttons["Für dich"].exists { app.swipeDown(velocity: .slow) }
        app.tabBars.buttons["Für dich"].tap()
        try await attach("08-dark-for-you")

        app.buttons["phone.entry"].tap()
        try await Task.sleep(for: .seconds(2))
        try await attach("09-dark-talk-key-tapped")
        for label in ["Abbrechen", "Schließen", "Fertig", "Nicht jetzt", "OK"] where app.buttons[label].firstMatch.exists {
            app.buttons[label].firstMatch.tap()
            break
        }

        try await helper("/appearance/light")
        app.tabBars.buttons["Projekte"].tap()
        let avatar = app.buttons["accountMenu"]
        if !avatar.waitForExistence(timeout: 3) { app.tabBars.buttons["Projekte"].tap() }
        XCTAssertTrue(avatar.waitForExistence(timeout: 10), "account menu")
        avatar.tap()
        app.buttons["Einstellungen"].tap()
        let cream = app.buttons["Creme"]
        XCTAssertTrue(cream.waitForExistence(timeout: 10), "appearance")
        try await attach("10-grey-settings")
        XCTAssertTrue(app.buttons["Automatisch"].exists, "a row of its own, so the whole word is there")
        cream.tap()
        try await attach("11-cream-settings")
        XCTAssertTrue(cream.isSelected, "cream stays selected")
        // The page itself turns cream (finding B4): warm, where the grey standard is cool.
        let ground = try groundColour()
        XCTAssertGreaterThan(ground.red, ground.blue, "settings stand on the cream ground")
        app.tabBars.buttons["Für dich"].tap()
        try await attach("12-cream-for-you")
        // Back to the standard, so later tests on this account do not inherit cream.
        app.tabBars.buttons["Projekte"].tap()
        let automatic = app.buttons["Automatisch"]
        if !automatic.waitForExistence(timeout: 3) { app.tabBars.buttons["Projekte"].tap() }
        if automatic.waitForExistence(timeout: 5) { automatic.tap() }
        try await Task.sleep(for: .seconds(2))
    }

    /// The recording key in alarm red with its white glyph, light and dark (the simulator has no microphone).
    func testRecordingKeyColours() async throws {
        for (look, name) in [("/appearance/light", "30-recording-light"), ("/appearance/dark", "31-recording-dark")] {
            try await helper(look)
            app = XCUIApplication()
            app.launchEnvironment["TODO_DEBUG_SERVER"] = server
            app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
            app.launchEnvironment["TODO_DEBUG_SELECT"] = "brain"
            app.launchEnvironment["TODO_DEBUG_VOICE_FILE"] =
                URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/voice-sample.m4a").path
            app.launchEnvironment["TODO_DEBUG_VOICE_MUTE"] = "1"
            app.launchEnvironment["TODO_DEBUG_VOICE_CONSENT"] = "granted"
            app.launchEnvironment["TODO_DEBUG_VOICE_AUTOSTART"] = "1"
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", "system"]
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any)["brain.recording"].firstMatch.waitForExistence(timeout: 25), "recording")
            try await attach(name)
            app.terminate()
        }
        try await helper("/appearance/light")
    }

    /// The status green as text, light and dark: "Verbunden" after the server check on the sign-in screen.
    func testGreenStatusColours() async throws {
        for (look, suffix) in [("/appearance/light", "light"), ("/appearance/dark", "dark")] {
            try await helper(look)
            app = XCUIApplication()
            app.launchEnvironment["TODO_DEBUG_SERVER"] = server
            app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", "system"]
            app.launch()
            let row = app.buttons["Server"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 25), "server row on the sign-in screen")
            row.tap()
            app.buttons["Verbindung prüfen"].tap()
            let ok = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Verbunden")).firstMatch
            XCTAssertTrue(ok.waitForExistence(timeout: 15), "connected")
            try await attach("41-green-connection-\(suffix)")
            app.terminate()
        }
        try await helper("/appearance/light")
    }

    /// Page titles in the dot font at the largest text size and with "Bold Text": a long name with Latin extended letters
    /// and a colon wraps and stays readable.
    func testTitlesAtTheLargestAndBoldText() async throws {
        let long = "Łódź: Žofie besuchen und Unterlagen mitbringen"
        let project = try await request("POST", "/v1/projects", body: ["name": long])
        let id = try XCTUnwrap((project as? [String: Any])?["id"] as? String, "created project")
        try await helper("/appearance/light")
        do {
            try await titles(long, prefix: "20-title-default")
            try await helper("/size/accessibility-extra-extra-extra-large")
            try await titles(long, prefix: "21-title-largest")
            try await longTitleOfSettings()
            try await helper("/size/large")
            try await helper("/bold_text/on")
            try await titles(long, prefix: "22-title-bold")
        } catch {
            XCTFail("\(error)")
        }
        try await helper("/bold_text/off")
        try await helper("/size/large")
        _ = try? await request("DELETE", "/v1/projects/\(id)")
    }

    /// At the largest text size Tasks, Chat and Deploy are on the screen without scrolling, above the bar, and open.
    func testProjectTabsAtTheLargestText() async throws {
        try await helper("/appearance/light")
        try await helper("/size/accessibility-extra-extra-extra-large")
        do {
            launch()
            openProject(projectName)
            let tabs = ["tasks", "chat", "deploy"].map { app.buttons["project.tab.\($0)"] }
            XCTAssertTrue(tabs[0].waitForExistence(timeout: 10), "project tabs")
            try await attach("50-largest-project-light")
            let window = app.windows.firstMatch.frame
            // The talk key sits in the row above the system bar, which has no element of its own at this size.
            let bar = app.buttons["phone.entry"].frame
            for tab in tabs {
                XCTAssertTrue(tab.isHittable, "\(tab.identifier) is on the screen")
                XCTAssertTrue(window.contains(tab.frame) && tab.frame.maxY <= bar.minY, "\(tab.identifier) is whole: \(tab.frame)")
            }
            try await helper("/appearance/dark")
            try await attach("51-largest-project-dark")
            tabs[1].tap()
            XCTAssertTrue(tabs[1].isSelected, "chat opens")
            try await attach("52-largest-chat-dark")
            tabs[2].tap()
            XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS %@", "Deploy")).firstMatch
                .waitForExistence(timeout: 10), "deploy opens")
            try await attach("53-largest-deploy-dark")
        } catch {
            XCTFail("\(error)")
        }
        try await helper("/appearance/light")
        try await helper("/size/large")
    }

    /// The views changed in this card as VoiceOver gets them, with "Reduce Motion" on: every control has a name and the
    /// selected one says so. The order of the elements is attached as text (VoiceOver itself does not run in a simulator).
    func testNamesAndStatesWithReducedMotion() async throws {
        try await helper("/appearance/light")
        try await helper("/reduce_motion/on")
        do {
            launch()
            let talk = app.buttons["phone.entry"]
            XCTAssertTrue(talk.waitForExistence(timeout: 10), "talk key")
            XCTAssertEqual(talk.label, "Mit dem Brain sprechen")
            let meter = app.descendants(matching: .any)["day.meter"].firstMatch
            XCTAssertEqual(meter.label, "Heute")
            try walk("for-you")

            openProject(projectName)
            let tasks = app.buttons["project.tab.tasks"]
            XCTAssertTrue(tasks.waitForExistence(timeout: 10), "project tabs")
            XCTAssertEqual(["tasks", "chat", "deploy"].map { app.buttons["project.tab.\($0)"].label }, ["Aufgaben", "Chat", "Deploy"])
            XCTAssertTrue(tasks.isSelected, "the open area says it is selected")
            try walk("project")

            app.tabBars.buttons["Projekte"].tap()
            let avatar = app.buttons["accountMenu"]
            if !avatar.waitForExistence(timeout: 3) { app.tabBars.buttons["Projekte"].tap() }
            XCTAssertTrue(avatar.waitForExistence(timeout: 10), "account menu")
            avatar.tap()
            app.buttons["Einstellungen"].tap()
            let automatic = app.buttons["Automatisch"]
            XCTAssertTrue(automatic.waitForExistence(timeout: 10), "appearance")
            XCTAssertTrue(automatic.isSelected, "the chosen appearance says it is selected")
            for choice in ["Hellgrau", "Creme", "Dunkel"] { XCTAssertTrue(app.buttons[choice].exists, choice) }
            try walk("settings")
            try await attach("60-reduced-motion-settings")
        } catch {
            XCTFail("\(error)")
        }
        try await helper("/reduce_motion/off")
    }

    /// Apple's audit of names, traits and touch areas, and the elements in reading order, both as attachments.
    private func walk(_ screen: String) throws {
        var issues: [String] = []
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .elementDetection, .hitRegion]) { issue in
            issues.append("\(issue.compactDescription): \(issue.element?.debugDescription.prefix(200) ?? "-")")
            return true
        }
        for (name, text) in [("audit-\(screen)", issues.joined(separator: "\n")), ("tree-\(screen)", app.debugDescription)] {
            let attachment = XCTAttachment(string: text)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func titles(_ project: String, prefix: String) async throws {
        app?.terminate()
        launch()
        try await attach("\(prefix)-for-you")
        openProject(project)
        try await attach("\(prefix)-project")
        if prefix.hasSuffix("largest") {
            let name = app.descendants(matching: .any).matching(NSPredicate(format: "value == %@", project)).firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5), "project name")
            // Squeezed between bar and list, the header was pushed up under the bar and its last line cut (finding B3).
            let bar = app.navigationBars.firstMatch.frame
            XCTAssertGreaterThanOrEqual(name.frame.minY, bar.maxY - 1, "the name starts below the bar")
        }
    }

    /// "Einstellungen" is the longest title of the navigation bar. The menu cannot be scrolled at the largest size, so
    /// open the screen at the default size and enlarge the text there.
    private func longTitleOfSettings() async throws {
        try await helper("/size/large")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let avatar = app.buttons["accountMenu"]
        XCTAssertTrue(avatar.waitForExistence(timeout: 10), "account menu")
        avatar.tap()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 10), "settings")
        try await helper("/size/accessibility-extra-extra-extra-large")
        try await attach("21-title-largest-settings")
    }

    private func launch() {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        // The test server has neither a voice provider nor a Mac: show the accessory as it is on a set-up account.
        app.launchEnvironment["TODO_DEBUG_PHONE_ACCOUNT"] = #"{"allowed":true,"routeConfigured":true,"brainReachable":true}"#
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-appearance.colorScheme", "system"]
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
    }

    override func tearDown() async throws {
        if !projectID.isEmpty { _ = try? await request("DELETE", "/v1/projects/\(projectID)") }
    }

    /// The page colour in the margin beside the cards.
    private func groundColour() throws -> (red: Int, blue: Int) {
        let image = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
        let margin = try XCTUnwrap(image.cropping(to: CGRect(x: 6, y: image.height / 2, width: 8, height: 8)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(margin, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(pixel[0]), Int(pixel[2]))
    }

    private func openProject(_ name: String) {
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        // The list is lazy and the accessory floats over the lower rows.
        if !row.waitForExistence(timeout: 10) || !row.isHittable { for _ in 0..<12 where !row.isHittable { app.swipeUp(velocity: .slow) } }
        XCTAssertTrue(row.exists, "project row")
        row.tap()
    }

    private func doneTasks() async throws -> Int {
        let answer = try await request("GET", "/v1/tasks?projectID=\(projectID)")
        let tasks = (answer as? [[String: Any]]) ?? ((answer as? [String: Any])?["items"] as? [[String: Any]]) ?? []
        return tasks.filter { ($0["status"] as? String) == "done" }.count
    }

    private func attach(_ name: String) async throws {
        try await Task.sleep(for: .seconds(2))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func helper(_ path: String) async throws {
        guard let base = ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], let url = URL(string: base + path) else {
            throw XCTSkip("TODO_UITEST_HELPER not set (run through scripts/ui-tests.sh)")
        }
        let (_, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, path)
    }

    private func request(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> Any {
        var request = URLRequest(url: try XCTUnwrap(URL(string: server + path)))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(String(decoding: data, as: UTF8.self))")
        return data.isEmpty ? [String: Any]() : try JSONSerialization.jsonObject(with: data)
    }
}
