import XCTest

/// Card 648EAA28: on the iPhone a project's board and list look and work like the phone view of the web app.
/// Runs against the local backend of `scripts/ui-tests.sh` with a project of its own, deleted afterwards.
/// Pictures go to `TODO_TOUR_OUT`.
@MainActor final class PhoneProjectUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private var projectID = ""
    private var doneColumnID = ""
    private var openColumnID = ""
    private var keepProject = false
    /// One name per test: the app may still list another test's deleted project from its cache.
    private var projectName = "Gartenhaus Ostwind"

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        if name.contains("ReadAndWork") { projectName = "Gartenhaus Südwind" }
        if name.contains("Speed") { projectName = "Gartenhaus Westwind" }
        if name.contains("LargestText") { projectName = "Gartenhaus Nordwind" }
        if name.contains("Keyboard") { projectName = "Gartenhaus Morgenwind" }
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server
        self.token = token
        projectID = try await id(of: request("POST", "/v1/projects", body: ["name": projectName]))
        let columns = "/v1/projects/\(projectID)/columns"
        let open = try await id(of: request("POST", columns, body: ["name": "Ideen", "color": "#EB8909"]))
        let done = try await id(of: request("POST", columns, body: ["name": "Fertig", "color": "#058527", "isDone": true]))
        doneColumnID = done
        openColumnID = open
        for (title, column) in [("Zaun streichen", open), ("Holz bestellen", open), ("Fundament prüfen", done)] {
            let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": title, "description": "Vor dem Wochenende."])
            _ = try await request("PUT", "/v1/tasks/\(id(of: task))/column", body: ["version": version(of: task), "columnID": column])
        }
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    override func tearDown() async throws {
        if !projectID.isEmpty && !keepProject { _ = try? await request("DELETE", "/v1/projects/\(projectID)") }
    }

    func testBoardAndListReadAndWorkLikeThePhoneViewOfTheWebApp() async throws {
        try await appearance("light")
        openProject()
        XCTAssertTrue(app.staticTexts["project.title"].waitForExistence(timeout: 20), "the page brings its own head\n\(app.debugDescription)")
        XCTAssertFalse(app.segmentedControls["project.layout"].exists, "no second switch of the old page")

        app.buttons["project.view.board"].tap()
        let lanes = app.buttons.matching(identifier: "column.menu")
        XCTAssertTrue(lanes.firstMatch.waitForExistence(timeout: 20), "count screens")
        XCTAssertEqual(lanes.count, 2)
        XCTAssertEqual(lanes.element(boundBy: 0).frame.minY, lanes.element(boundBy: 1).frame.minY, accuracy: 1, "two columns side by side")
        XCTAssertLessThanOrEqual(lanes.element(boundBy: 1).frame.maxX, app.windows.firstMatch.frame.width, "both on screen")
        XCTAssertTrue(app.buttons["Zaun streichen"].exists, "card")
        try await shoot("app-board-light")

        try await shoot("flow-add-1-before")
        lanes.element(boundBy: 0).tap()
        app.buttons["Aufgabe hinzufügen"].firstMatch.tap()
        let field = app.textFields["board.addTask"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "line for the new task")
        // The simulator's one-time keyboard tip would hide the line being typed.
        if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
        field.typeText("Dach decken")
        try await shoot("flow-add-2-typing")
        try expectNothingBehindTheBar()
        field.typeText("\n")
        try await expectTask("Dach decken") { _ in true }

        app.terminate()
        openProject()
        app.buttons["project.view.board"].tap()
        XCTAssertTrue(app.buttons["Dach decken"].firstMatch.waitForExistence(timeout: 20), "the new card is saved")
        try await shoot("flow-add-3-after") // after the relaunch, so no keyboard covers the card
        let card = app.buttons["Holz bestellen"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        try await shoot("flow-done-1-before")
        card.press(forDuration: 1.2)
        try await shoot("flow-done-2-menu")
        app.buttons["Als erledigt markieren"].firstMatch.tap()
        try await expectTask("Holz bestellen") { $0 == "done" }
        try await shoot("flow-done-3-after")

        app.buttons["project.view.list"].tap()
        XCTAssertTrue(app.textFields["list.addTask"].firstMatch.waitForExistence(timeout: 10), "quick line under each column")
        let row = app.buttons["Zaun streichen"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "row")
        try await shoot("app-list-light")
        row.swipeRight()
        let done = app.buttons["Als erledigt markieren"].firstMatch
        if done.waitForExistence(timeout: 2) && done.isHittable && done.frame.minX < 100 { done.tap() }
        try await expectTask("Zaun streichen") { $0 == "done" }

        XCTAssertTrue(app.buttons["task.more"].firstMatch.exists, "menu on every card")

        app.buttons["project.more"].tap()
        for entry in ["Anzeige", "Teilen …", "Beschreibung", "Umbenennen", "Projekt löschen"] {
            XCTAssertTrue(app.buttons[entry].waitForExistence(timeout: 5), "\(entry) stays reachable")
        }
        try await shoot("app-menu-light")

        try await appearance("dark")
        app.terminate()
        openProject()
        app.buttons["project.view.board"].tap()
        XCTAssertTrue(lanes.firstMatch.waitForExistence(timeout: 20))
        try await shoot("app-board-dark")
        app.buttons["project.view.list"].tap()
        XCTAssertTrue(app.textFields["list.addTask"].firstMatch.waitForExistence(timeout: 10))
        try await shoot("app-list-dark")
        try await appearance("light")
    }

    func testLargestTextStaysOnScreen() async throws {
        try await appearance("light")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        openProject()
        for view in ["board", "list"] {
            let key = app.buttons["project.view.\(view)"]
            XCTAssertTrue(key.waitForExistence(timeout: 20))
            key.tap()
            try await Task.sleep(for: .seconds(2))
            let width = app.windows.firstMatch.frame.width
            for name in ["project.more", "project.view.chat", "project.title"] where app.descendants(matching: .any)[name].firstMatch.exists {
                XCTAssertLessThanOrEqual(app.descendants(matching: .any)[name].firstMatch.frame.maxX, width + 1, name)
            }
            let card = app.buttons["Zaun streichen"].firstMatch
            for _ in 0..<6 where !card.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(card.isHittable, "\(view): a task is reachable")
            XCTAssertGreaterThanOrEqual(card.frame.minX, -1)
            XCTAssertLessThanOrEqual(card.frame.maxX, width + 1, "\(view): the task fits the screen")
            try await shoot("app-\(view)-large")
            for _ in 0..<6 where !key.isHittable { app.swipeDown() }
        }
    }

    /// The line being typed, with the suggestion bar under it, stays above the keyboard, in the board and in the list.
    /// `TODO_KEYBOARD_LOOK` (light, dark) and `TODO_KEYBOARD_LARGE` pick how the pictures look.
    func testAddLineStaysAboveTheKeyboard() async throws {
        let env = ProcessInfo.processInfo.environment
        let look = env["TODO_KEYBOARD_LOOK"] ?? "light", large = env["TODO_KEYBOARD_LARGE"] != nil
        let suffix = large ? "\(look)-large" : look
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        // Enough cards that both add lines start below the middle of the screen.
        for number in 1...6 {
            let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": "Brett \(number) zusägen"])
            _ = try await request("PUT", "/v1/tasks/\(id(of: task))/column", body: ["version": version(of: task), "columnID": openColumnID])
        }
        try await appearance(look)
        openProject()
        let boardKey = app.buttons["project.view.board"]
        XCTAssertTrue(boardKey.waitForExistence(timeout: 20))
        boardKey.tap()
        let lane = app.buttons.matching(identifier: "column.menu").firstMatch
        XCTAssertTrue(lane.waitForExistence(timeout: 20))
        lane.tap()
        app.buttons["Aufgabe hinzufügen"].firstMatch.tap()
        try await typeAndExpectAboveKeyboard(app.textFields["board.addTask"], "Dach decken", picture: "keyboard-board-\(suffix)")
        // A second task right away: the line moved down by one card and has to follow.
        try await typeAndExpectAboveKeyboard(app.textFields["board.addTask"], "Rinne montieren", picture: "keyboard-board-next-\(suffix)")
        try await closeKeyboard(app.textFields["board.addTask"], picture: "keyboard-board-closed-\(suffix)")

        app.terminate()
        openProject()
        app.buttons["project.view.list"].tap()
        XCTAssertTrue(app.buttons["Zaun streichen"].firstMatch.waitForExistence(timeout: 20))
        let lines = app.textFields.matching(identifier: "list.addTask")
        // The line under the last column is the lowest one there is; the list builds it only once scrolled to.
        for _ in 0..<6 { app.swipeUp() }
        XCTAssertTrue(lines.firstMatch.waitForExistence(timeout: 10))
        let last = lines.element(boundBy: lines.count - 1)
        last.tap()
        try await typeAndExpectAboveKeyboard(last, "Tür einhängen", picture: "keyboard-list-\(suffix)")
        try await closeKeyboard(last, picture: "keyboard-list-closed-\(suffix)")
        try await appearance("light")
    }

    private func typeAndExpectAboveKeyboard(_ field: XCUIElement, _ title: String, picture: String) async throws {
        XCTAssertTrue(field.waitForExistence(timeout: 5), "line for the new task")
        // The simulator's one-time keyboard tip would hide the line being typed.
        if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "software keyboard")
        field.typeText(title)
        try await Task.sleep(for: .seconds(1))
        try await shoot(picture)
        // `keyboards.frame` starts at the keys; the suggestion bar sits above it.
        let limit = keyboard.frame.minY - Self.suggestionBar
        print("KEYBOARD \(picture) field=\(field.frame) keyboard=\(keyboard.frame)")
        XCTAssertLessThanOrEqual(field.frame.maxY, limit, "\(picture): the line and the suggestion bar are above the keyboard")
        XCTAssertGreaterThanOrEqual(field.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "\(picture): not scrolled under the bar on top")
        field.typeText("\n")
        try await expectTask(title) { _ in true }
    }

    private static let suggestionBar: CGFloat = 50

    /// Return on the empty line ends the typing.
    private func closeKeyboard(_ field: XCUIElement, picture: String) async throws {
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "\(picture): the keyboard is gone")
        try await shoot(picture)
    }

    /// The head scrolls up while typing. Between the buttons of the bar on top, no letters of the title may show through.
    private func expectNothingBehindTheBar() throws {
        let bar = app.navigationBars.firstMatch
        XCTAssertLessThan(app.staticTexts["project.title"].frame.minY, bar.frame.maxY, "the title is scrolled under the bar")
        let back = bar.buttons.firstMatch.frame
        let image = XCUIScreen.main.screenshot().image
        let scale = image.scale
        let gap = CGRect(x: (back.maxX + 8) * scale, y: back.minY * scale, width: 100 * scale, height: back.height * scale)
        let crop = try XCTUnwrap(image.cgImage?.cropping(to: gap.integral))
        var gray = [UInt8](repeating: 0, count: crop.width * crop.height)
        gray.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
                .draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        }
        XCTAssertEqual(gray.filter { $0 < 115 }.count, 0, "dark letters of the title between the bar's buttons (light appearance)")
    }

    /// A project without tasks says what to do next, in both views, and the first task replaces that.
    func testEmptyProjectTakesItsFirstTask() async throws {
        try await appearance("light")
        for (view, line, title) in [("board", "board.addTask", "Tomaten säen"), ("list", "list.addTask", "Salat pflanzen")] {
            _ = try await request("DELETE", "/v1/projects/\(projectID)")
            projectName = "Gewächshaus \(view == "board" ? "Nord" : "Süd")"
            projectID = try await id(of: request("POST", "/v1/projects", body: ["name": projectName]))
            openProject()
            app.buttons["project.view.\(view)"].tap()
            let hint = view == "board" ? app.buttons["Erste Aufgabe anlegen"]
                : app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Dieses Projekt ist leer")).firstMatch
            XCTAssertTrue(hint.waitForExistence(timeout: 20), "the empty \(view) says what to do\n\(app.debugDescription)")
            try await shoot("empty-\(view)-1-before")
            let field = app.textFields[line].firstMatch
            if view == "board" { hint.tap() } else { field.tap() }
            XCTAssertTrue(field.waitForExistence(timeout: 5), "line for the first task")
            if app.buttons["Continue"].waitForExistence(timeout: 2) { app.buttons["Continue"].tap() }
            field.typeText(title)
            try await shoot("empty-\(view)-2-typing")
            field.typeText("\n")
            try await expectTask(title) { _ in true }
            field.typeText("\n")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "an empty line ends the typing")
            XCTAssertTrue(hint.waitForNonExistence(timeout: 10), "the empty state is gone")
            XCTAssertTrue(app.buttons[title].firstMatch.exists, "the new task")
            try await shoot("empty-\(view)-3-after")
            app.terminate()
        }
    }

    /// Pictures of the two states that are only there for a moment or without a server: the first load and offline.
    func testPicturesOfLoadingAndOffline() async throws {
        let proxy = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"], "run through scripts/ui-tests.sh")
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_FIRST_LOAD"] = "1"  // no remembered answers, so the first load is visible
        for look in ["light", "dark"] {
            try await appearance(look)
            try await control(proxy, ["all": ["delay": 12]])
            app.launch()
            let projects = app.tabBars.buttons["Projekte"]
            XCTAssertTrue(projects.waitForExistence(timeout: 90), "app is up")
            projects.tap()
            try await shoot("loading-\(look)")
            try await control(proxy, [:])
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", projectName)).firstMatch
            if !row.waitForExistence(timeout: 30) { for _ in 0..<12 where !row.isHittable { app.swipeUp(velocity: .slow) } }
            XCTAssertTrue(row.exists, "project row")
            row.tap()
            let board = app.buttons["project.view.board"]
            XCTAssertTrue(board.waitForExistence(timeout: 20))
            board.tap()
            XCTAssertTrue(app.buttons.matching(identifier: "column.menu").firstMatch.waitForExistence(timeout: 30))
            try await shoot("online-board-\(look)")
            try await control(proxy, ["all": ["drop": true]])
            XCTAssertTrue(app.staticTexts["Offline"].waitForExistence(timeout: 90), "the app says it is offline")
            try await shoot("offline-board-\(look)")
            app.buttons["project.view.list"].tap()
            XCTAssertTrue(app.buttons["Zaun streichen"].firstMatch.waitForExistence(timeout: 20), "the cards stay")
            try await shoot("offline-list-\(look)")
            try await control(proxy, [:])
            XCTAssertTrue(app.staticTexts["Offline"].waitForNonExistence(timeout: 120), "the message goes once the server answers again")
            try await shoot("online-again-list-\(look)")
            app.terminate()
        }
        try await appearance("light")
    }

    private func control(_ proxy: String, _ rules: [String: Any]) async throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: proxy + "/__control")))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        _ = try await URLSession.shared.data(for: request)
    }

    /// Untouched data with a late, a planned and a running card, for the side-by-side pictures with the web app.
    /// The project stays on the scratch backend so `scripts/pwa-board-shots.mjs` photographs the very same one.
    func testPicturesForTheComparisonWithTheWebApp() async throws {
        let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] ?? ""
        try XCTSkipIf(out.isEmpty, "TODO_TOUR_OUT not set")
        try await addPlanning()
        keepProject = true
        try projectID.write(toFile: "\(out)/project-id", atomically: true, encoding: .utf8)
        for look in ["light", "dark"] {
            try await appearance(look)
            for large in [false, true] {
                app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
                    + (large ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] : [])
                openProject()
                let suffix = large ? "\(look)-large" : look
                for view in ["board", "list"] {
                    let key = app.buttons["project.view.\(view)"]
                    XCTAssertTrue(key.waitForExistence(timeout: 20))
                    key.tap()
                    XCTAssertTrue(app.buttons["Zaun streichen"].waitForExistence(timeout: 20))
                    try await shoot("app-\(view)-\(suffix)")
                    let raw = NSPredicate(format: "label MATCHES %@", ".*(priority|status|color|pwa)\\.[a-z0-9_]+.*")
                    XCTAssertEqual(app.staticTexts.matching(raw).count, 0, "\(view): no untranslated key on screen")
                }
                if !large {
                    app.buttons["project.view.board"].tap()
                    app.buttons["project.more"].tap()
                    XCTAssertTrue(app.buttons["Anzeige"].waitForExistence(timeout: 5))
                    try await shoot("app-menu-\(look)")
                }
                app.terminate()
            }
        }
        try await emptyProject()
    }

    /// A project without columns and tasks: both views say what to do next.
    private func emptyProject() async throws {
        let empty = try await id(of: request("POST", "/v1/projects", body: ["name": "Leeres Beet"]))
        defer { Task { _ = try? await request("DELETE", "/v1/projects/\(empty)") } }
        projectName = "Leeres Beet"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        for look in ["light", "dark"] {
            try await appearance(look)
            openProject()
            app.buttons["project.view.board"].tap()
            XCTAssertTrue(app.buttons["Erste Aufgabe anlegen"].waitForExistence(timeout: 20) || app.buttons["board.column.template"].exists
                          || app.buttons["Status-Spalten anlegen"].exists, "the empty board offers a first step")
            try await shoot("app-empty-board-\(look)")
            app.buttons["project.view.list"].tap()
            XCTAssertTrue(app.textFields["list.addTask"].firstMatch.waitForExistence(timeout: 10), "the empty list takes a first task")
            try await shoot("app-empty-list-\(look)")
            app.terminate()
        }
        try await appearance("light")
    }

    /// Time from the tap to a card on screen, for the page under test and the one before it (same steps on both).
    func testSpeedOfOpeningAndSwitching() async throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["TODO_SPEED"] == nil, "TODO_SPEED not set")
        for number in 1...60 {
            // Into the last column, so the card the steps wait for stays on top in the lazy list.
            let task = try await request("POST", "/v1/tasks", body: ["projectID": projectID, "title": "Brett \(number) zusägen", "description": "Lärche."])
            _ = try await request("PUT", "/v1/tasks/\(id(of: task))/column", body: ["version": version(of: task), "columnID": doneColumnID])
        }
        func seconds(until element: XCUIElement, after action: () -> Void) -> Double {
            let start = Date()
            action()
            while !element.exists && Date().timeIntervalSince(start) < 20 { usleep(20_000) }
            return Date().timeIntervalSince(start)
        }
        openProject()
        let card = app.buttons["Zaun streichen"].firstMatch
        let field = app.textFields["list.addTask"].firstMatch
        let oldSwitch = app.segmentedControls["project.layout"]
        let isOld = oldSwitch.waitForExistence(timeout: 5)
        func key(_ view: String, _ title: String) -> XCUIElement { isOld ? oldSwitch.buttons[title] : app.buttons["project.view.\(view)"] }
        let board = app.descendants(matching: .any)["column.menu"].firstMatch
        let oldBoard = app.staticTexts["Ideen"].firstMatch
        var open: [Double] = [], toBoard: [Double] = [], toList: [Double] = []
        for _ in 0..<7 {
            key("list", "Liste").tap()
            XCTAssertTrue(card.waitForExistence(timeout: 20))
            toBoard.append(seconds(until: isOld ? oldBoard : board) { key("board", "Board").tap() })
            toList.append(seconds(until: isOld ? card : field) { key("list", "Liste").tap() })
            app.navigationBars.buttons.firstMatch.tap()
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", projectName)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            open.append(seconds(until: card) { row.tap() })
        }
        func median(_ values: [Double]) -> String { String(format: "%.2f", values.sorted()[values.count / 2]) }
        print("SPEED \(isOld ? "before" : "after") open=\(median(open)) toBoard=\(median(toBoard)) toList=\(median(toList))")
    }

    private func addPlanning() async throws {
        let now = Date()
        let plans: [(title: String, priority: Int, days: Double?)] = [("Zaun streichen", 3, -2), ("Holz bestellen", 1, 3)]
        let tasks = try await request("GET", "/v1/tasks?projectID=\(projectID)")
        let items = (tasks as? [[String: Any]]) ?? ((tasks as? [String: Any])?["items"] as? [[String: Any]]) ?? []
        for plan in plans {
            let task = try XCTUnwrap(items.first { $0["title"] as? String == plan.title })
            var body: [String: Any] = ["priority": plan.priority, "reminders": [String](), "plannedAllDay": false]
            if let days = plan.days { body["dueAt"] = ISO8601DateFormatter().string(from: now.addingTimeInterval(days * 86_400)) }
            _ = try await request("PUT", "/v1/planning/tasks/\(id(of: task))", body: body)
        }
        let running = try XCTUnwrap(items.first { $0["title"] as? String == "Holz bestellen" })
        _ = try await request("PATCH", "/v1/tasks/\(id(of: running))", body: ["version": version(of: running), "status": "in_progress"])
    }

    private func openProject() {
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 30), "signed in")
        app.tabBars.buttons["Projekte"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", projectName)).firstMatch
        if !row.waitForExistence(timeout: 10) || !row.isHittable { for _ in 0..<12 where !row.isHittable { app.swipeUp(velocity: .slow) } }
        XCTAssertTrue(row.exists, "project row")
        row.tap()
    }

    private func expectTask(_ title: String, _ holds: (String) -> Bool) async throws {
        for _ in 0..<30 {
            let answer = try await request("GET", "/v1/tasks?projectID=\(projectID)")
            let tasks = (answer as? [[String: Any]]) ?? ((answer as? [String: Any])?["items"] as? [[String: Any]]) ?? []
            if tasks.contains(where: { $0["title"] as? String == title && holds($0["status"] as? String ?? "") }) { return }
            try await Task.sleep(for: .milliseconds(500))
        }
        XCTFail("the server does not have \(title) as expected")
    }

    private func id(of answer: Any) throws -> String { try XCTUnwrap((answer as? [String: Any])?["id"] as? String) }
    private func version(of answer: Any) throws -> Int { try XCTUnwrap((answer as? [String: Any])?["version"] as? Int) }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(look)")))
    }

    private func shoot(_ name: String) async throws {
        try await Task.sleep(for: .seconds(2))
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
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
