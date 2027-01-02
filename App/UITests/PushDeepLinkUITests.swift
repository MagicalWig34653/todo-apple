import XCTest

/// Where a tap on each push kind lands (card D97C4918), iPhone and iPad. No real push is sent: the debug build calls the
/// real `NotificationDelegate` with a response built from the backend's payload format (`TODO_DEBUG_DELIVER_RESPONSE`).
/// Every kind is tapped once during launch ("cold", light) and once with the app already up ("warm", dark). Needs
/// `TODO_UITEST_SERVER`, `TODO_UITEST_TOKEN` and the demo seed; `action_request` also needs pending confirmations
/// (`TODO_UITEST_CONFIRMATIONS=1` for `scripts/ui-tests.sh`). Optional: `TODO_TOUR_OUT` (directory for the screenshots),
/// `TODO_UITEST_DELAY_PROXY` for the project the app has not synced yet.
final class PushDeepLinkUITests: XCTestCase {
    private struct Target { let taskID: String, taskTitle: String, projectID: String, projectName: String; var subjectID: String? = nil }

    private enum Kind: String, CaseIterable {
        case reminder, question, review, comment, chat
        case actionRequest = "action_request"
        case dailyBrief = "daily_brief"

        var category: String {
            switch self {
            case .actionRequest: "TODO_CONFIRMATION"
            case .dailyBrief: "TODO_DAILY_BRIEF"
            default: "TODO_\(rawValue.uppercased())"
            }
        }
    }

    private static let chatMessage = "Die neuen Entwürfe sind im Ordner, bitte einmal drüberschauen."
    private static let largeText = "UICTContentSizeCategoryAccessibilityXXXL"
    private var server = "", token = "", out: String?

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token; out = env["TODO_TOUR_OUT"]
    }

    // MARK: Tests

    func testReminderOpensTheTaskInItsProject() throws { try coldAndWarm(.reminder) }
    func testCommentOpensTheTaskInItsProject() throws { try coldAndWarm(.comment) }
    // Since card E9300901 a question or review opens its card directly (its outline: AssignmentUITests).
    func testQuestionOpensTheCardInItsProject() throws { try coldAndWarm(.question) }
    func testReviewOpensTheCardInItsProject() throws { try coldAndWarm(.review) }
    func testDailyBriefOpensTheCommandCenterWithoutATask() throws { try coldAndWarm(.dailyBrief) }
    func testActionRequestOpensForYouWithTheRequestCard() throws { try coldAndWarm(.actionRequest) }
    /// Card 14B4D9C5: a chat notification opens the chat tab of its project, with the app quit (cold) and running (warm).
    func testChatOpensTheProjectChat() throws {
        try coldAndWarm(.chat)
        // Both looks for both ways of arriving (the picture pairs for the card): cold dark, warm light.
        let target = try seededTarget()
        var app = launch(payload(.chat, target), delay: 0, dark: true)
        assertDestination(app, .chat, target, shot: "kalt-chat-dunkel")
        app.terminate()
        app = launch(payload(.chat, target), delay: Self.warmDelay, dark: false, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30))
        settleAndShoot("warm-chat-vorher-hell")
        assertDestination(app, .chat, target, shot: "warm-chat-hell")
        app.terminate()
    }

    /// The tap on a slow connection: a loading indicator while the conversation is fetched, gone once the message is there.
    /// Uses a project no other test opens the chat of, so nothing comes from the local cache.
    func testChatTapShowsLoadingUntilTheConversationIsThere() throws {
        guard let proxy = ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("TODO_UITEST_DELAY_PROXY not set (run through scripts/ui-tests.sh)")
        }
        let projects = try XCTUnwrap(get("/v1/projects") as? [[String: Any]], "GET /v1/projects")
        addTeardownBlock { [self] in try control(proxy, [:]) }
        for (name, dark) in [("Umzug", false), ("Sport", true)] {
            let projectID = try XCTUnwrap(projects.first { ($0["name"] as? String) == name }?["id"] as? String, "demo seed: \(name)")
            _ = try post("/v1/projects/\(projectID.lowercased())/comments", ["body": Self.chatMessage])
            try control(proxy, ["project-comments": ["delay": 8]])
            let app = launch(chatPayload(projectID.uppercased()), delay: Self.warmDelay, dark: dark, server: proxy, select: "search")
            XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30), "on the search screen before the tap")
            settleAndShoot("laden-chat-vorher-\(look(dark))")
            let loading = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'werden geladen'")).firstMatch
            XCTAssertTrue(loading.waitForExistence(timeout: 30), "loading indicator while the messages are fetched")
            settleAndShoot("laden-chat-waehrend-\(look(dark))")
            XCTAssertTrue(app.staticTexts[Self.chatMessage].firstMatch.waitForExistence(timeout: 45), "the message arrived")
            XCTAssertTrue(loading.waitForNonExistence(timeout: 10), "no loading indicator left behind")
            settleAndShoot("laden-chat-nachher-\(look(dark))")
            app.terminate()
        }
    }

    /// Chat notification about a project the account cannot see (or that is gone): a clear notice, then the project list.
    func testChatForAnUnknownProjectSaysSo() throws {
        let app = launch(chatPayload(UUID().uuidString), delay: 0, dark: false)
        let notice = app.alerts.firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 60), "notice for the unknown chat")
        XCTAssertTrue(notice.staticTexts["Diesen Chat gibt es nicht mehr oder du hast keinen Zugriff darauf."].exists)
        settleAndShoot("kalt-chat-unbekannt-hell")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Chat notification without a project: "Für dich" opens instead of a tap that does nothing.
    func testChatWithoutAProjectOpensForYou() throws {
        let app = launch(chatPayload(nil), delay: 0, dark: true)
        XCTAssertTrue(app.otherElements["debug.pushProbe"].waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 4)
        XCTAssertTrue(app.buttons["Für dich"].firstMatch.isSelected || app.navigationBars["Für dich"].exists || app.staticTexts["Für dich"].exists, "Für dich is open")
        XCTAssertFalse(app.textFields["task.title"].exists)
        XCTAssertEqual(app.alerts.count, 0)
        settleAndShoot("kalt-chat-ohneprojekt-dunkel")
    }

    private func chatPayload(_ projectID: String?) -> String {
        let aps = "\"aps\":{\"alert\":{\"body\":\"Neue Nachricht\",\"title\":\"Chat\"},\"badge\":1,\"category\":\"TODO_CHAT\",\"mutable-content\":1,\"sound\":\"default\""
        guard let projectID else { return "{\(aps)},\"kind\":\"chat\"}" }
        return "{\(aps),\"thread-id\":\"\(projectID.uppercased())\"},\"kind\":\"chat\",\"projectID\":\"\(projectID.uppercased())\"}"
    }

    /// Largest accessibility sizes: the iPad shows the detail as a sheet, the destination stays the same.
    func testLargeTextReachesTheSameDestinations() throws {
        let seeded = try seededTarget(), asked = try openCardTarget(.question), review = try openCardTarget(.review)
        for (kind, dark) in [(Kind.reminder, false), (Kind.reminder, true), (Kind.question, false), (Kind.question, true), (Kind.review, false), (Kind.review, true)] {
            let target = kind == .question ? asked : kind == .review ? review : seeded
            let app = launch(payload(kind, target, subject: target.subjectID), delay: 0, dark: dark, large: true)
            assertDestination(app, kind, target, shot: "gross-\(kind.rawValue)-\(look(dark))")
            app.terminate()
        }
    }

    /// A push about a project the app has not synced yet (created by an agent a moment ago, live refresh not through):
    /// the app fetches it and lands there instead of on the account-wide fallback.
    func testPushForAProjectNotSyncedYetStillOpensIt() throws {
        guard let proxy = ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("TODO_UITEST_DELAY_PROXY not set (run through scripts/ui-tests.sh)")
        }
        try control(proxy, ["live": ["status": 500], "live-head": ["status": 500]])
        addTeardownBlock { [self] in try control(proxy, [:]) }
        let file = NSTemporaryDirectory() + "push-\(UUID().uuidString).json"
        // The payload file is written only after the project exists, which can take well over 14 s on a shared CI Mac.
        let app = launch("@" + file, delay: 45, dark: false, server: proxy, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30), "app up")
        Thread.sleep(forTimeInterval: 4)   // the first sync is through, the next one is 30 s away
        let name = "Neu vom Agenten \(UUID().uuidString.prefix(4))"
        let projectID = try XCTUnwrap(post("/v1/projects", ["name": name])["id"] as? String)
        let task = try post("/v1/tasks", ["projectID": projectID, "title": "Frisch angelegte Aufgabe"])
        let target = Target(taskID: try XCTUnwrap(task["id"] as? String), taskTitle: "Frisch angelegte Aufgabe",
                            projectID: projectID, projectName: name)
        try payload(.comment, target).write(toFile: file, atomically: true, encoding: .utf8)
        assertDestination(app, .comment, target, shot: nil)
    }

    /// "Erledigen" on a reminder with the app running: the real delegate completes the task, the server has it as done.
    func testDoneActionOfAReminderCompletesTheTaskOnTheServer() throws {
        let seeded = try seededTarget()
        let title = "Per Mitteilung erledigen \(UUID().uuidString.prefix(4))"
        let created = try post("/v1/tasks", ["projectID": seeded.projectID, "title": title])
        let id = try XCTUnwrap(created["id"] as? String)
        let target = Target(taskID: id, taskTitle: title, projectID: seeded.projectID, projectName: seeded.projectName)
        let app = launch(payload(.reminder, target), delay: Self.warmDelay, dark: false, select: "search", action: "TODO_DONE")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30), "app up")
        let probe = app.otherElements["debug.pushProbe"]
        expectation(for: NSPredicate(format: "label CONTAINS 'didReceive'"), evaluatedWith: probe)
        waitForExpectations(timeout: 25)
        var status = ""
        for _ in 0..<30 where status != "done" {
            let tasks = try XCTUnwrap(get("/v1/tasks") as? [[String: Any]])
            status = tasks.first { ($0["id"] as? String) == id }?["status"] as? String ?? ""
            if status != "done" { Thread.sleep(forTimeInterval: 1) }
        }
        XCTAssertEqual(status, "done", "server state after \"Erledigen\"")
        XCTAssertFalse(app.textFields["task.title"].exists, "\"Erledigen\" does not open the task")
    }

    // MARK: Flow

    private func coldAndWarm(_ kind: Kind) throws {
        // Question and review pushes point at a real open question / pending review (B3: a made-up id ends in "nicht mehr offen").
        let target = kind == .question || kind == .review ? try openCardTarget(kind) : try seededTarget()
        // A chat push is about a message: it has to be there when the conversation opens (and is read in the picture).
        if kind == .chat { _ = try post("/v1/projects/\(target.projectID.lowercased())/comments", ["body": Self.chatMessage]) }
        let request = kind == .actionRequest ? try pendingConfirmation() : nil
        // Cold: the response arrives while the app is still signing in and loading.
        var app = launch(payload(kind, target, subject: request?.id ?? target.subjectID), delay: 0, dark: false)
        assertDestination(app, kind, target, summary: request?.summary, shot: "kalt-\(kind.rawValue)-hell")
        app.terminate()
        // Warm: the app is up on another screen ("Suche") when the tap arrives.
        app = launch(payload(kind, target, subject: request?.id ?? target.subjectID), delay: Self.warmDelay, dark: true, select: "search")
        XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 30), "on the search screen before the tap")
        XCTAssertFalse(app.textFields["task.title"].exists, "no task open before the tap")
        if kind == .chat { settleAndShoot("warm-chat-vorher-dunkel") }
        assertDestination(app, kind, target, summary: request?.summary, shot: "warm-\(kind.rawValue)-dunkel")
        app.terminate()
    }

    private func assertDestination(_ app: XCUIApplication, _ kind: Kind, _ target: Target, summary: String? = nil, shot name: String?,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let probe = app.otherElements["debug.pushProbe"]
        let delivered = NSPredicate(format: "label CONTAINS 'didReceive'")
        switch kind {
        case .reminder, .comment, .question, .review:
            // The task is on top (sheet on iPhone, column on iPad) and shows its real title.
            let title = app.descendants(matching: .any).matching(identifier: "task.title").firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 45), "\(kind): task detail open", file: file, line: line)
            wait(title, NSPredicate(format: "value == %@", target.taskTitle), "\(kind): title of the pushed task", file: file, line: line)
            if kind == .question || kind == .review {
                let card = app.descendants(matching: .any).matching(identifier: "card.focus.\(kind.rawValue)").firstMatch
                XCTAssertTrue(card.waitForExistence(timeout: 30), "\(kind): the open \(kind.rawValue) is outlined on the task", file: file, line: line)
                XCTAssertFalse(app.staticTexts["Die Rückfrage oder das Review ist nicht mehr offen."].exists,
                               "\(kind): the \"no longer open\" hint stays away while the \(kind.rawValue) is open", file: file, line: line)
            }
            settleAndShoot(name)
            if !isPad { assertComposerPromptFits(app, large: app.launchArguments.contains(Self.largeText), "\(kind)", file: file, line: line) }
            if app.launchArguments.contains(Self.largeText) {
                let created = app.descendants(matching: .any).matching(identifier: "audit.created").firstMatch
                let updated = app.descendants(matching: .any).matching(identifier: "audit.updated").firstMatch
                XCTAssertTrue(created.waitForExistence(timeout: 10) && updated.exists, "\(kind): timestamps", file: file, line: line)
                let screen = app.windows.firstMatch.frame
                if !isPad {
                    // "zuletzt geändert vor 3 Min." (and since card 65124E26 "Aufgabe erstellt …") does not fit one line on an
                    // iPhone at this size: both have to wrap instead of ending in "geä…" (a cut-off text would be one line high).
                    let font = UIFont.preferredFont(forTextStyle: .caption1, compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
                    for (name, element) in [("created", created), ("updated", updated)] {
                        XCTAssertGreaterThanOrEqual(element.frame.height, 2 * font.lineHeight - 1,
                                                    "\(kind): \(name) wraps instead of being cut off (\(element.frame), line \(Int(font.lineHeight)) pt)",
                                                    file: file, line: line)
                    }
                }
                for (name, element) in [("created", created), ("updated", updated)] {
                    XCTAssertGreaterThanOrEqual(element.frame.minX, screen.minX, "\(kind): \(name) not cut off on the left", file: file, line: line)
                    XCTAssertLessThanOrEqual(element.frame.maxX, screen.maxX + 1, "\(kind): \(name) not cut off on the right", file: file, line: line)
                    XCTAssertLessThanOrEqual(element.frame.maxY, screen.maxY, "\(kind): \(name) on screen", file: file, line: line)
                }
                XCTAssertGreaterThanOrEqual(updated.frame.minY, created.frame.maxY - 1,
                                            "\(kind): at accessibility sizes the two timestamps stand one below the other, not squeezed side by side",
                                            file: file, line: line)
            }
            // iPhone and large text: close the sheet to see what lies underneath. iPad column: both are visible.
            if !isPad || app.launchArguments.contains(Self.largeText) {
                app.buttons["Fertig"].firstMatch.tap()
                XCTAssertTrue(title.waitForNonExistence(timeout: 10), "\(kind): detail closed", file: file, line: line)
            }
            let header = app.descendants(matching: .any).matching(NSPredicate(format: "value == %@", target.projectName)).firstMatch
            XCTAssertTrue(header.waitForExistence(timeout: 15), "\(kind): project page of \(target.projectName)", file: file, line: line)
            XCTAssertFalse(app.buttons["cc.scope.project"].exists, "\(kind): not the command center", file: file, line: line)
            if !isPad || app.launchArguments.contains(Self.largeText) { settleAndShoot(name.map { $0 + "-ziel" }) }
        case .chat:
            // The conversation itself is open (its message list), not only the list of conversations (Abnahme f-210e1286, Befund 1).
            let messages = app.descendants(matching: .any).matching(identifier: "chat.messages").firstMatch
            XCTAssertTrue(messages.waitForExistence(timeout: 45), "chat: the project chat conversation is open", file: file, line: line)
            // On the iPhone the open conversation fills the screen (the project head steps aside), so the title says where we are.
            XCTAssertTrue(app.staticTexts[Self.chatMessage].firstMatch.waitForExistence(timeout: 20), "chat: the new message is in the conversation", file: file, line: line)
            XCTAssertTrue(app.staticTexts["Projekt-Chat"].firstMatch.waitForExistence(timeout: 15), "chat: titled \"Projekt-Chat\"", file: file, line: line)
            XCTAssertFalse(app.textFields["task.title"].exists, "chat: no task opened", file: file, line: line)
            settleAndShoot(name)
        case .dailyBrief:
            let scope = app.staticTexts["cc.scope.account"]
            XCTAssertTrue(scope.waitForExistence(timeout: 45), "account-wide command center", file: file, line: line)
            expectation(for: delivered, evaluatedWith: probe)
            waitForExpectations(timeout: 15)
            XCTAssertFalse(app.textFields["task.title"].exists, "no task opened", file: file, line: line)
            settleAndShoot(name)
        case .actionRequest:
            let card = app.otherElements["confirm.card.highlighted"]
            XCTAssertTrue(card.waitForExistence(timeout: 45), "the card of the request is outlined", file: file, line: line)
            XCTAssertEqual(app.otherElements.matching(identifier: "confirm.card.highlighted").count, 1, "exactly one card", file: file, line: line)
            if let summary {
                XCTAssertTrue(card.staticTexts.matching(NSPredicate(format: "label == %@", summary)).count > 0,
                              "the outlined card is the one of the payload: \(summary)", file: file, line: line)
            }
            XCTAssertTrue(card.isHittable, "card in view", file: file, line: line)
            settleAndShoot(name)
        }
        XCTAssertEqual(app.alerts.count, 0, "\(kind): no error alert", file: file, line: line)
        XCTAssertEqual(app.state, .runningForeground, file: file, line: line)
    }

    /// The chat field at the bottom of the task (card 5016A3E3): its placeholder "Nachricht schreiben" must be readable in
    /// full. At accessibility sizes it does not fit one line on an iPhone, so the field has to be as tall as the wrapped
    /// text instead of showing "Nachricht sc…". At the standard size the field stays one line (layout unchanged).
    private func assertComposerPromptFits(_ app: XCUIApplication, large: Bool, _ what: String, file: StaticString, line: UInt) {
        let prompt = "Nachricht schreiben"
        let field = app.descendants(matching: .any).matching(identifier: "chat.field.task").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "\(what): chat field at the bottom", file: file, line: line)
        // VoiceOver name of the field (the visible placeholder itself is drawn, not announced twice).
        XCTAssertTrue(field.label == prompt || field.placeholderValue == prompt,
                      "\(what): accessible name (label \(field.label), placeholder \(field.placeholderValue ?? "nil"))", file: file, line: line)
        let size: UIContentSizeCategory = large ? .accessibilityExtraExtraExtraLarge : .large
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: size))
        let width = (prompt as NSString).size(withAttributes: [.font: font]).width
        let frame = field.frame
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(frame.minX, screen.minX, "\(what): chat field not cut off on the left", file: file, line: line)
        XCTAssertLessThanOrEqual(frame.maxX, screen.maxX + 1, "\(what): chat field not cut off on the right", file: file, line: line)
        if width > frame.width {
            // Needs at least two lines; the field must give them room instead of truncating.
            XCTAssertGreaterThanOrEqual(frame.height, 2 * font.lineHeight - 1,
                                        "\(what): placeholder wraps instead of 'Nachricht sc…' (field \(frame), text \(Int(width)) pt wide, line \(Int(font.lineHeight)) pt)",
                                        file: file, line: line)
            // Room alone is not enough: the system placeholder stays on one line ("Nachricht sc…") even in a taller field,
            // centered there. The picture of the field must show two separate lines of text.
            let lines = textLines(field, lineHeight: font.lineHeight)
            XCTAssertGreaterThanOrEqual(lines.count, 2, "\(what): 'Nachricht schreiben' on two lines, not 'Nachricht sc…' (text rows \(lines))",
                                        file: file, line: line)
        } else {
            XCTAssertLessThan(frame.height, 2 * font.lineHeight,
                              "\(what): placeholder fits one line, the field stays one line (\(frame))", file: file, line: line)
        }
        XCTAssertFalse(large && width <= frame.width, "\(what): the large-text check really needs two lines (\(Int(width)) <= \(frame.width))",
                       file: file, line: line)
    }

    /// Bands of pixel rows with text in the picture of the element (rows in pt; a band ends at the first row without
    /// text, bands lower than a third of a line are ignored). Background = bottom-right corner of the field, which stays
    /// empty in both variants (a wrapped second line is shorter than the first).
    private func textLines(_ element: XCUIElement, lineHeight: CGFloat) -> [ClosedRange<Int>] {
        guard let image = element.screenshot().image.cgImage else { return [] }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }
        let scale = CGFloat(h) / element.frame.height
        func pixel(_ x: Int, _ y: Int) -> [Int] { let i = (y * w + x) * 4; return [Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2])] }
        let background = pixel(w - 3, h - 3)
        let inked = (0..<h).map { y in (0..<w).filter { x in zip(pixel(x, y), background).contains { abs($0 - $1) > 60 } }.count >= 2 }
        var bands: [ClosedRange<Int>] = [], start: Int?
        for y in 0...h {
            if y < h && inked[y] { start = start ?? y; continue }
            if let s = start, CGFloat(y - s) >= lineHeight * scale / 3 { bands.append(Int(CGFloat(s) / scale)...Int(CGFloat(y - 1) / scale)) }
            start = nil
        }
        return bands
    }

    private func wait(_ element: XCUIElement, _ predicate: NSPredicate, _ message: String, file: StaticString, line: UInt) {
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 20)
        XCTAssertEqual(result, .completed, "\(message), saw \(String(describing: element.value))", file: file, line: line)
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private func look(_ dark: Bool) -> String { dark ? "dunkel" : "hell" }

    private func settleAndShoot(_ name: String?) {
        guard let out, let name else { return }
        Thread.sleep(forTimeInterval: 1.5)
        let device = isPad ? "ipad" : "iphone"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(device)-\(name).png"))
    }

    /// Seconds until a "warm" tap arrives: long enough that a slow GitHub Mac has reached the search screen by then.
    private static let warmDelay = 25

    private func launch(_ payload: String, delay: Int, dark: Bool, large: Bool = false, server override: String? = nil,
                        select: String? = nil, action: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        if let action { app.launchEnvironment["TODO_DEBUG_DELIVER_ACTION"] = action }
        app.launchEnvironment["TODO_DEBUG_SERVER"] = override ?? server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        if let select { app.launchEnvironment["TODO_DEBUG_SELECT"] = select }
        app.launchEnvironment["TODO_DEBUG_DELIVER_RESPONSE"] = payload
        app.launchEnvironment["TODO_DEBUG_DELIVER_DELAY"] = "\(delay)"
        app.launchEnvironment["TODO_DEBUG_DELIVER_ONLY"] = "didReceive"
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light"]
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", large ? Self.largeText : "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }

    /// Same shape and key order as `PushMessage.payload()` in the backend (sorted keys, uppercase UUIDs).
    private func payload(_ kind: Kind, _ target: Target, subject: String? = nil) -> String {
        let aps = "\"aps\":{\"alert\":{\"body\":\"Etwas wartet.\",\"title\":\"Todolino\"},\"badge\":1,\"category\":\"\(kind.category)\",\"mutable-content\":1,\"sound\":\"default\""
        let id = (subject ?? UUID().uuidString).uppercased()
        switch kind {
        case .dailyBrief: return "{\(aps)},\"kind\":\"daily_brief\"}"
        case .actionRequest: return "{\(aps)},\"kind\":\"action_request\",\"subjectID\":\"\(id)\"}"
        case .chat: return "{\(aps),\"thread-id\":\"\(target.projectID.uppercased())\"},\"kind\":\"chat\",\"projectID\":\"\(target.projectID.uppercased())\"}"
        default:
            let subjectPart = kind == .reminder ? "" : ",\"subjectID\":\"\(id)\""
            return "{\(aps),\"thread-id\":\"\(target.projectID.uppercased())\"},\"kind\":\"\(kind.rawValue)\",\"projectID\":\"\(target.projectID.uppercased())\"\(subjectPart),\"taskID\":\"\(target.taskID.uppercased())\"}"
        }
    }

    // MARK: Backend (from the test process, with the session token)

    private func seededTarget() throws -> Target {
        let projects = try XCTUnwrap(get("/v1/projects") as? [[String: Any]], "GET /v1/projects")
        let project = try XCTUnwrap(projects.first { ($0["name"] as? String) == "Website-Relaunch" }, "demo seed")
        let projectID = try XCTUnwrap(project["id"] as? String)
        let tasks = try XCTUnwrap(get("/v1/tasks") as? [[String: Any]], "GET /v1/tasks")
        let task = try XCTUnwrap(tasks.first {
            ($0["projectID"] as? String) == projectID && ($0["title"] as? String) == "Design-Review vorbereiten"
        }, "demo seed task")
        return Target(taskID: try XCTUnwrap(task["id"] as? String), taskTitle: "Design-Review vorbereiten",
                      projectID: projectID, projectName: "Website-Relaunch")
    }

    /// A task of the demo seed that really has an open question (kind .question) or a pending review (kind .review).
    private func openCardTarget(_ kind: Kind) throws -> Target {
        let seeded = try seededTarget()
        let tasks = try XCTUnwrap(get("/v1/tasks") as? [[String: Any]], "GET /v1/tasks")
        for task in tasks where (task["projectID"] as? String) == seeded.projectID {
            guard let id = task["id"] as? String, let title = task["title"] as? String,
                  let context = try? get("/v1/tasks/\(id.lowercased())/context") as? [String: Any] else { continue }
            let subject: String?
            if kind == .question {
                subject = (context["questions"] as? [[String: Any]])?.first { ($0["state"] as? String) == "open" }?["id"] as? String
            } else {
                subject = (context["review"] as? [String: Any]).flatMap { ($0["state"] as? String) == "pending" ? $0["id"] as? String : nil }
            }
            if let subject { return Target(taskID: id, taskTitle: title, projectID: seeded.projectID, projectName: seeded.projectName, subjectID: subject) }
        }
        throw XCTSkip("the demo seed has no \(kind.rawValue) waiting in \(seeded.projectName)")
    }

    private func pendingConfirmation() throws -> (id: String, summary: String) {
        let feed = try XCTUnwrap(get("/v1/feed") as? [String: Any], "GET /v1/feed")
        let last = (feed["confirmations"] as? [[String: Any]])?.last
        try XCTSkipIf(last == nil, "needs a pending confirmation request (TODO_UITEST_CONFIRMATIONS=1)")
        return (try XCTUnwrap(last?["id"] as? String), try XCTUnwrap(last?["summary"] as? String))
    }

    private func get(_ path: String) throws -> Any { try send(URLRequest(url: URL(string: server + path)!)) }

    private func post(_ path: String, _ body: [String: Any]) throws -> [String: Any] {
        var request = URLRequest(url: URL(string: server + path)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try XCTUnwrap(send(request) as? [String: Any], path)
    }

    private func control(_ proxy: String, _ rules: [String: Any]) throws {
        var request = URLRequest(url: URL(string: proxy + "/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        _ = try send(request)
    }

    private func send(_ original: URLRequest) throws -> Any {
        var request = original
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        final class Box: @unchecked Sendable { var data: Data? }
        let box = Box()
        let done = expectation(description: request.url!.path)
        URLSession.shared.dataTask(with: request) { data, _, _ in box.data = data; done.fulfill() }.resume()
        wait(for: [done], timeout: 15)
        return try XCTUnwrap(box.data.flatMap { try? JSONSerialization.jsonObject(with: $0) }, "answer of \(request.url!.path)")
    }
}
