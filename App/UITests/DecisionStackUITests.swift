import CryptoKit
import XCTest
import notify

/// Card 8D7100AF: the decision stack on the iPhone. Runs against the local backend of `scripts/ui-tests.sh` (needs a
/// backend with `GET /v1/decision-stack`); the test seeds its own invented entries. Pictures go to `TODO_TOUR_OUT`.
final class DecisionStackUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    // MARK: Flow

    func testDecidingLaterAndUndo() async throws {
        try await appearance("light")
        // The seed holds other entries as well: these three are the newest, so they are on top.
        let project = try await seedProject()
        let paving = try await question(project, task: "Terrasse", prompt: "Soll die Terrasse gefliest werden?", options: ["Ja", "Nein"])
        let colour = try await question(project, task: "Zaun", prompt: "Welche Farbe soll der Zaun bekommen?", options: ["Grün", "Grau"])
        let flyer = try await review(project, task: "Flyer für das Sommerfest", summary: "Der Flyer ist fertig gesetzt. Druck frei?")

        app.launch()
        XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 30), "newest on top")
        XCTAssertFalse(card(colour).exists, "one card at a time")

        // "Später" only reorders the view; "Rückgängig" brings the card back.
        app.buttons["decision.later"].tap()
        XCTAssertTrue(card(colour).waitForExistence(timeout: 5))
        try await assertState(flyer.task, review: "pending")
        app.buttons["stack.undo"].tap()
        XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 5), "undo brings the postponed card to the front")

        // Shaking does the same through the system's undo.
        app.buttons["decision.later"].tap()
        XCTAssertTrue(card(colour).waitForExistence(timeout: 5))
        notify_post("com.apple.UIKit.SimulatorShake")
        let confirm = app.alerts.buttons["Widerrufen"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "the system offers to undo")
        shoot("stack-shake")
        confirm.tap()
        // A fresh simulator explains the three finger gesture once, on top of the page.
        let tip = app.buttons["OK"]
        if tip.waitForExistence(timeout: 3) { tip.tap() }
        XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 5), "shake brings the postponed card to the front")

        // Seen again after another tab: newest first.
        app.buttons["decision.later"].tap()
        XCTAssertTrue(card(colour).waitForExistence(timeout: 5))
        app.tabBars.buttons["Aufgaben"].tap()
        app.tabBars.buttons["Für dich"].tap()
        XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 10), "a new visit starts with the newest")

        // A held decision is not sent yet and can be taken back without the server knowing.
        app.buttons["decision.accept"].tap()
        XCTAssertTrue(card(colour).waitForExistence(timeout: 5))
        try await assertState(flyer.task, review: "pending")
        app.buttons["stack.undo"].tap()
        XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 5))

        // Held for a few seconds, then sent; a sent review can still be taken back.
        app.buttons["decision.accept"].tap()
        try await Task.sleep(for: .seconds(11))
        try await assertState(flyer.task, review: "accepted")
        app.buttons["stack.undo"].tap()
        XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 10), "the server's undo brings it back")
        try await assertState(flyer.task, review: "pending")
        app.buttons["decision.later"].tap()

        // Options are the keys; then a swipe to the right answers "Ja".
        XCTAssertTrue(card(colour).waitForExistence(timeout: 5))
        app.buttons["Grau"].tap()
        XCTAssertTrue(card(paving).waitForExistence(timeout: 5))
        // A real drag across the card: a swipe on one label moves only that label's width.
        let title = card(paving).staticTexts.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        title.press(forDuration: 0.05, thenDragTo: title.withOffset(CGVector(dx: 260, dy: 0)))
        XCTAssertTrue(card(paving).waitForNonExistence(timeout: 5), "the swipe answers the card")
        try await Task.sleep(for: .seconds(11))
        try await assertAnswer(colour, "Grau")
        try await assertAnswer(paving, "Ja")
    }

    /// Card 2D66CC0A: the stack can be switched off right on "Für dich"; the choice is the account's.
    func testSwitchingToTheListIsKeptOnTheAccount() async throws {
        try await appearance("light")
        let project = try await seedProject()
        let paving = try await question(project, task: "Terrasse", prompt: "Soll die Terrasse gefliest werden?", options: ["Ja", "Nein"])
        addTeardownBlock { try await self.stackChoice(true) }
        try await stackChoice(true)

        app.launch()
        XCTAssertTrue(card(paving).waitForExistence(timeout: 30))
        let toggle = app.switches["forMe.stackSwitch"].firstMatch
        toggle.switches.firstMatch.tap()
        XCTAssertTrue(card(paving).waitForNonExistence(timeout: 5), "the list replaces the pile")
        // With own entries the list starts on "Nur an mich".
        let team = app.buttons["Ganzes Team"]
        if team.waitForExistence(timeout: 3) { team.tap() }
        let prompt = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Terrasse gefliest")).firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5), "the question is in the list")
        shoot("stack-off-light")
        try await assertStackChoice(false)

        // Changed elsewhere (web, another device): seen at the next start.
        app.terminate()
        try await stackChoice(true)
        app.launch()
        XCTAssertTrue(card(paving).waitForExistence(timeout: 30), "the account's choice wins")
    }

    /// Light, dark and the largest text, with a picture on the card.
    func testPictures() async throws {
        continueAfterFailure = true // every look is judged, also after a failed one
        let project = try await seedProject()
        _ = try await question(project, task: "Terrasse", prompt: "Soll die Terrasse gefliest werden?", options: ["Ja", "Nein"])
        _ = try await question(project, task: "Zaun", prompt: "Welche Farbe soll der Zaun bekommen?", options: ["Grün", "Grau"])
        let flyer = try await review(project, task: "Flyer für das Sommerfest", summary: "Der Flyer ist fertig gesetzt. Druck frei?",
                                     picture: Self.flyerPicture())
        for look in ["light", "dark", "large"] {
            try await appearance(look == "dark" ? "dark" : "light")
            var arguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
            if look == "large" { arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
            app.launchArguments = arguments
            app.launch()
            XCTAssertTrue(card(flyer.review).waitForExistence(timeout: 30))
            try await Task.sleep(for: .seconds(3))
            shoot("stack-\(look)-1")
            assertKeys(of: card(flyer.review), large: look == "large")
            for page in 2...3 {
                app.swipeUp(velocity: .slow)
                try await Task.sleep(for: .seconds(1))
                shoot("stack-\(look)-\(page)")
            }
            app.terminate()
        }
        try await appearance("light")
    }

    // MARK: Helpers

    /// Normal text: the decision is reachable without scrolling. Large text: each key has the card's width, so no word breaks.
    private func assertKeys(of card: XCUIElement, large: Bool) {
        let keys = ["decision.changes", "decision.later", "decision.accept"].map { app.buttons[$0].firstMatch }
        if large {
            for key in keys {
                XCTAssertGreaterThan(key.frame.width, card.frame.width * 0.8, "\(key.identifier) shares its row")
            }
            return
        }
        let call = app.descendants(matching: .any).matching(identifier: "phone.entry").firstMatch
        let bottom = min(call.exists ? call.frame.minY : .greatestFiniteMagnitude, app.tabBars.firstMatch.frame.minY)
        for key in keys {
            XCTAssertLessThanOrEqual(key.frame.maxY, bottom, "\(key.identifier) needs scrolling")
        }
    }

    private func card(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier ==[c] %@", "decision.card.\(id)")).firstMatch
    }

    private func appearance(_ look: String) async throws {
        let helper = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], "run through scripts/ui-tests.sh")
        _ = try await URLSession.shared.data(from: try XCTUnwrap(URL(string: "\(helper)/appearance/\(look)")))
    }

    private func shoot(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }

    @discardableResult
    private func api(_ method: String, _ path: String, _ body: [String: Any]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "\(server)/\(path)")))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(String(decoding: data, as: UTF8.self))")
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private func id(_ reply: [String: Any]) throws -> String { try XCTUnwrap(reply["id"] as? String).lowercased() }

    private func stackChoice(_ on: Bool) async throws {
        var document = try await api("GET", "v1/me/preferences")
        document["revision"] = nil
        document["updatedAt"] = nil
        _ = try await api("PUT", "v1/me/preferences", ["version": document["version"] ?? 1, "appearance": document["appearance"] ?? [:],
                                                       "forYou": ["decisionStack": on]])
    }

    private func assertStackChoice(_ on: Bool) async throws {
        for _ in 0..<20 {
            let forYou = try await api("GET", "v1/me/preferences")["forYou"] as? [String: Any]
            if forYou?["decisionStack"] as? Bool == on { return }
            try await Task.sleep(for: .milliseconds(250))
        }
        XCTFail("the account still says \(!on)")
    }

    private func seedProject() async throws -> String {
        try id(try await api("POST", "v1/projects", ["name": "Gartenverein \(Int.random(in: 100...999))"]))
    }

    private func task(_ project: String, _ title: String) async throws -> String {
        try id(try await api("POST", "v1/tasks", ["projectID": project, "title": title]))
    }

    /// The id of the stack entry.
    private func question(_ project: String, task title: String, prompt: String, options: [String]) async throws -> String {
        let task = try await task(project, title)
        let reply = try await api("POST", "v1/tasks/\(task)/questions", ["prompt": prompt, "options": options, "agentName": "Claude", "harmless": true])
        return "question:\(try id(reply).uppercased())"
    }

    private func review(_ project: String, task title: String, summary: String, picture: Data? = nil) async throws -> (task: String, review: String) {
        let task = try await task(project, title)
        // A build picture of the card: the stack shows it on the review.
        if let picture {
            let attachment = try await upload(picture, to: task)
            try await api("POST", "v1/builds", ["attachmentID": attachment, "buildID": "1", "label": "Entwurf Flyer"])
        }
        let reply = try await api("POST", "v1/tasks/\(task)/review", ["summary": summary, "agentName": "Claude"])
        return (task, "review:\(try id(reply).uppercased())")
    }

    private func upload(_ data: Data, to task: String) async throws -> String {
        let checksum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let begun = try await api("POST", "v1/attachments/begin",
                                  ["taskID": task, "filename": "flyer.png", "role": "reference", "mediaType": "image/png", "size": data.count, "checksum": checksum])
        let attachment = try XCTUnwrap(begun["attachmentID"] as? String)
        var put = URLRequest(url: try XCTUnwrap(URL(string: try XCTUnwrap(begun["uploadURL"] as? String), relativeTo: URL(string: server))))
        put.httpMethod = "PUT"
        put.setValue("Bearer \(try XCTUnwrap(begun["token"] as? String))", forHTTPHeaderField: "Authorization")
        put.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (_, response) = try await URLSession.shared.upload(for: put, from: data)
        XCTAssertTrue((200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0), "upload")
        try await api("POST", "v1/attachments/\(attachment)/complete")
        return attachment
    }

    /// Polls: the request follows the hold time, on a slow simulator some seconds later.
    private func assertState(_ task: String, review state: String) async throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "\(server)/v1/reviews?state=\(state)&limit=100")))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let started = Date()
        while Date().timeIntervalSince(started) < 20 {
            let (data, _) = try await URLSession.shared.data(for: request)
            if String(decoding: data, as: UTF8.self).lowercased().contains(task) {
                print("review \(state) after another \(Date().timeIntervalSince(started)) s")
                return
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        shoot("stack-state-missing")
        XCTFail("review of \(task) is not \(state)")
    }

    private func assertAnswer(_ entry: String, _ answer: String) async throws {
        let id = String(entry.dropFirst("question:".count))
        let reply = try await api("GET", "v1/questions/\(id)")
        XCTAssertEqual(reply["answer"] as? String, answer)
    }

    private static func flyerPicture() -> Data {
        let size = CGSize(width: 900, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor(red: 0.98, green: 0.95, blue: 0.86, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.95, green: 0.45, blue: 0.12, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 210))
            func text(_ string: String, _ y: CGFloat, _ points: CGFloat, _ color: UIColor) {
                (string as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: [
                    .font: UIFont.systemFont(ofSize: points, weight: .bold), .foregroundColor: color])
            }
            text("Sommerfest", 50, 92, .white)
            text("im Gartenverein Sonnenblick", 260, 46, .darkText)
            text("Samstag, 12. Juni, ab 15 Uhr", 340, 40, .darkGray)
            text("Kaffee, Kuchen und Musik", 410, 40, .darkGray)
        }
    }
}
