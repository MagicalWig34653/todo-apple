import XCTest

/// Card 08ACA0F2 (L2): "Für dich" shows "Neue Nachrichten an dich"; "Gespräch öffnen" leads into exactly that conversation,
/// which is read afterwards. Real app against the real backend, fresh seed per look (Bob answered at a card Alice wrote at and
/// named Alice in the project chat):
/// `TODO_UITEST_SEEDS=FORYOU scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/ChatForYouUITests/testLight` (then `testDark`).
/// With `TODO_TOUR_OUT=<dir>` upright pictures are written with a line "Hier prüfen: …".
@MainActor
final class ChatForYouUITests: XCTestCase {
    private var app: XCUIApplication!
    private var look = "hell"
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var server = ""

    private let cardLabel = "Gespräch öffnen: Kuchen bestellen in Gartenfest"
    private let projectLabel = "Gespräch öffnen: Projekt-Chat in Gartenfest"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], env["TODO_UITEST_TOKEN"] != nil else { throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set") }
        self.server = server
        XCUIDevice.shared.orientation = pad ? .landscapeLeft : .portrait
    }

    override func tearDown() async throws {
        if let run = testRun, run.totalFailureCount > 0, app != nil { shot("fehler", "Fehlerbild") }
        app?.terminate()
    }

    func testLight() throws { try run("hell") }
    func testDark() throws { try run("dunkel") }

    /// Large text: heading, names and both buttons stay readable and tappable.
    func testLargeText() throws {
        look = "hell"
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        let title = app.staticTexts["chat.forYou.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the section is on Für dich")
        reveal(app.buttons[projectLabel])
        XCTAssertTrue(app.buttons[projectLabel].isHittable)
        bringToTop(title)
        shot("6-grosse-schrift", "Große Schrift: Überschrift, Name und Nachricht brechen um, nichts ist abgeschnitten.")
        reveal(app.buttons[cardLabel])
        XCTAssertTrue(app.buttons[cardLabel].isHittable)
        shot("7-grosse-schrift-knopf", "Große Schrift, weiter unten: „Gespräch öffnen“ steht ganz da und ist antippbar.")
    }

    /// The project is deleted elsewhere while "Für dich" still shows the old entry (its reload fails): "Gespräch öffnen" says
    /// that the chat is gone and shows the projects. Deletes the seeded project, so it runs on its own seed like the others.
    func testProjectGone() throws {
        guard let proxy = ProcessInfo.processInfo.environment["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("TODO_UITEST_DELAY_PROXY not set (run through scripts/ui-tests.sh)")
        }
        server = proxy
        launch()
        let title = app.staticTexts["chat.forYou.title"], project = app.buttons[projectLabel]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the section is on Für dich")

        let projects = try XCTUnwrap(try send("GET", "/v1/projects") as? [[String: Any]])
        let garden = try XCTUnwrap(projects.first { $0["name"] as? String == "Gartenfest" }?["id"] as? String, "seed: Gartenfest")
        addTeardownBlock { [self] in try send("POST", "/__control", [:]) }
        try send("POST", "/__control", ["chat-unread": ["status": 500]])
        try send("DELETE", "/v1/projects/\(garden)")
        // The app takes the deletion over by itself; the list of new messages stays the old one.
        app.tabBars.buttons["Projekte"].tap()
        XCTAssertTrue(app.staticTexts["Gartenfest"].firstMatch.waitForNonExistence(timeout: 90), "the project is gone from the app")

        openForYou()
        reveal(project)
        bringToTop(title)
        shot("8-weg-vorher", "1. Das Projekt „Gartenfest“ wurde gerade gelöscht, der Eintrag steht noch da. Jetzt „Gespräch öffnen“ tippen.")
        reveal(project)
        project.tap()
        let notice = app.staticTexts["Diesen Chat gibt es nicht mehr oder du hast keinen Zugriff darauf."]
        XCTAssertTrue(notice.waitForExistence(timeout: 20), "a clear notice instead of nothing")
        shot("9-weg-hinweis", "2. Nach „Gespräch öffnen“: Hinweis, dass es diesen Chat nicht mehr gibt, dahinter die Projektliste.")
    }

    private func run(_ look: String) throws {
        self.look = look
        launch()

        let title = app.staticTexts["chat.forYou.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the section is on Für dich")
        // The iPhone page counts the conversations like the web app does (two are seeded).
        XCTAssertEqual(title.label, UIDevice.current.userInterfaceIdiom == .phone ? "Neue Nachrichten an dich (2)" : "Neue Nachrichten an dich")
        // Before scrolling: a scrolled tab bar is minimized (iOS 26) and its tabs then report that instead of their count.
        // Card 135EF4F8: the tabs (iPad: the sidebar row) count like the PWA: two conversations concern Alice, three messages are new.
        if pad {
            XCTAssertEqual(app.descendants(matching: .any)["sidebar.forYou"].value as? String, "2 warten auf dich")
        } else {
            showTabBar()
            // Card A3A7ACFA: VoiceOver hears the words of the PWA's tabs. Before iOS 18 a tab takes no value of its own.
            XCTAssertTrue(waitForValue(app.tabBars.buttons["Für dich"], "2 warten auf dich"), "\(String(describing: app.tabBars.buttons["Für dich"].value))")
            XCTAssertTrue(waitForValue(app.tabBars.buttons["Projekte"], "3 neu"), "\(String(describing: app.tabBars.buttons["Projekte"].value))")
            // The picture for the people who decide: the spoken words are read from the tabs, not typed here.
            let said = { [app = app!] (tab: String) in "„\(tab)“: „\(app.tabBars.buttons[tab].value as? String ?? "")“" }
            shot("0-reiter-ansage", "Das sagt VoiceOver jetzt an den grün umrandeten Reitern. \(said("Für dich")). \(said("Projekte")). Vorher: „2 Objekte“ und „3 Objekte“. Zu sehen ist dasselbe wie vorher.",
                 frames: [app.tabBars.buttons["Für dich"].frame, app.tabBars.buttons["Projekte"].frame])
        }
        let card = app.buttons[cardLabel], project = app.buttons[projectLabel]
        reveal(project)
        XCTAssertTrue(project.exists, "the mention in the project chat is listed")
        reveal(card)
        XCTAssertTrue(card.exists, "the answer at the card is listed")
        bringToTop(title)
        shot("1-fuer-dich", "Für dich: „Neue Nachrichten an dich“ mit zwei Gesprächen (Projekt-Chat, Karte), je „Gespräch öffnen“.")

        // The card conversation: the message is on screen, not the list.
        reveal(card)
        card.tap()
        XCTAssertTrue(app.staticTexts["Der Bäcker braucht die Anzahl bis Freitag."].waitForExistence(timeout: 20), "the conversation at the card")
        if !pad { XCTAssertFalse(mention.exists, "not the project chat") }
        shot("2-gespraech-karte", "Nach „Gespräch öffnen“ bei „Kuchen bestellen“: das Gespräch an dieser Karte.")

        // Read: back on Für dich only the other one is left.
        openForYou()
        XCTAssertTrue(card.waitForNonExistence(timeout: 20), "the card conversation is read")
        XCTAssertTrue(project.exists)
        bringToTop(title)
        shot("3-fuer-dich-gelesen", "Zurück auf Für dich: das gelesene Gespräch ist weg, nur der Projekt-Chat bleibt.")

        reveal(project)
        project.tap()
        XCTAssertTrue(mention.waitForExistence(timeout: 20), "the project chat itself")
        // Card E98B659A: the chip of the card Alice may not read says so; the other one stays a link.
        XCTAssertTrue(app.staticTexts["chat.ref.denied"].waitForExistence(timeout: 15), "Karte ohne Zugriff")
        XCTAssertEqual(app.staticTexts["chat.ref.denied"].label, "Karte ohne Zugriff")
        XCTAssertFalse(app.buttons["Geschenkliste"].exists, "no title and no link for a card without access")
        XCTAssertTrue(app.buttons["chat.ref.card"].firstMatch.exists, "the readable card keeps its chip")
        shot("4-projekt-chat", "Nach „Gespräch öffnen“ beim Projekt-Chat: die Nachricht mit deiner Erwähnung.")

        openForYou()
        XCTAssertTrue(title.waitForNonExistence(timeout: 20), "nothing new: the section is gone")
        if !pad {
            XCTAssertTrue(waitForValue(app.tabBars.buttons["Für dich"], ""), "all read: no number at Für dich")
            XCTAssertTrue(waitForValue(app.tabBars.buttons["Projekte"], ""), "all read: no number at Projekte")
        }
        for _ in 0..<4 { app.swipeDown() }
        shot("5-fuer-dich-leer", "Alles gelesen: „Neue Nachrichten an dich“ ist ganz weg.")
    }

    // MARK: Helpers

    private func waitForValue(_ element: XCUIElement, _ value: String) -> Bool {
        let matches = NSPredicate { e, _ in ((e as? XCUIElement)?.value as? String ?? "") == value }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: element)], timeout: 20) == .completed
    }

    @discardableResult
    private func send(_ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> Any? {
        var request = URLRequest(url: try XCTUnwrap(URL(string: server + path)))
        request.httpMethod = method
        request.setValue("Bearer \(ProcessInfo.processInfo.environment["TODO_UITEST_TOKEN"] ?? "")", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        final class Box: @unchecked Sendable { var data: Data?, status = 0 }
        let box = Box(), done = expectation(description: path)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            box.data = data; box.status = (response as? HTTPURLResponse)?.statusCode ?? 0; done.fulfill()
        }.resume()
        wait(for: [done], timeout: 15)
        XCTAssertTrue((200..<300).contains(box.status), "\(method) \(path): \(box.status)")
        return box.data.flatMap { try? JSONSerialization.jsonObject(with: $0) }
    }

    /// The message naming Alice; with the mention chip the bubble is not one plain static text.
    private var mention: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Bierbänke'")).firstMatch }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = ProcessInfo.processInfo.environment["TODO_UITEST_TOKEN"]
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
        app.launch()
        let ready = pad ? app.descendants(matching: .any)["sidebar.forYou"] : app.tabBars.buttons["Für dich"]
        if !ready.waitForExistence(timeout: 30) { app.terminate(); app.launch() }
        XCTAssertTrue(ready.waitForExistence(timeout: 30), "app is signed in")
        openForYou()
    }

    private func openForYou() {
        if pad { app.descendants(matching: .any)["sidebar.forYou"].tap(); return }
        showTabBar()
        app.tabBars.buttons["Für dich"].tap()
    }

    /// The page is long with the decision stack: scrolled down, the tab bar minimizes to the selected tab.
    private func showTabBar() {
        let tab = app.tabBars.buttons["Für dich"]
        // Scrolling back up brings the other tabs back.
        for _ in 0..<6 where !tab.exists { app.swipeDown() }
        // A conversation opened in "Projekte" stays at its newest message and cannot be scrolled up: like a person, tap
        // the one remaining tab, which opens the bar again.
        if !tab.exists { app.tabBars.buttons.firstMatch.tap() }
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "the tab bar shows all tabs again")
    }

    /// The section sits below "Für mich" and the agent overview: scroll (either way) until the element is fully tappable, above the call bar.
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable && element.frame.maxY < app.frame.maxY - 170) {
            if element.exists, element.frame.minY < 130 { app.swipeDown(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
        }
    }

    /// For the pictures: the section heading under the navigation bar, so both conversations are on screen.
    private func bringToTop(_ element: XCUIElement) {
        for _ in 0..<8 where element.exists && abs(element.frame.minY - 175) > 20 {
            let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let delta = max(-300, min(300, 175 - element.frame.minY))
            middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: delta)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }

    /// Upright screenshot with the line what to check on top.
    private func shot(_ name: String, _ caption: String, frames: [CGRect] = []) {
        let full = "chat-fuer-dich-\(pad ? "ipad" : "iphone")-\(look)-\(name)"
        Thread.sleep(forTimeInterval: 1)
        let screen = XCUIScreen.main.screenshot().image
        let width = screen.size.width
        let text = NSAttributedString(string: "Hier prüfen: " + caption, attributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: UIColor.black])
        let head = ceil(text.boundingRect(with: CGSize(width: width - 24, height: 400), options: .usesLineFragmentOrigin, context: nil).height) + 24
        let format = UIGraphicsImageRendererFormat()
        format.scale = screen.scale
        let picture = UIGraphicsImageRenderer(size: CGSize(width: width, height: screen.size.height + head), format: format).image { context in
            UIColor(red: 1, green: 0.93, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: head))
            text.draw(with: CGRect(x: 12, y: 12, width: width - 24, height: head - 24), options: .usesLineFragmentOrigin, context: nil)
            screen.draw(at: CGPoint(x: 0, y: head))
            UIColor.systemGreen.setStroke()
            for frame in frames {
                let path = UIBezierPath(roundedRect: frame.insetBy(dx: -2, dy: -2).offsetBy(dx: 0, dy: head), cornerRadius: 10)
                path.lineWidth = 4
                path.stroke()
            }
        }
        let attachment = XCTAttachment(image: picture)
        attachment.name = full
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? picture.pngData()?.write(to: URL(fileURLWithPath: "\(out)/\(full).png"))
    }
}
