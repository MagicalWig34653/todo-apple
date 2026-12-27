import XCTest

/// Card 10a, Apple part: tab "Chat" in a project (iPhone, iPad). Real app against the real backend (a second person, Bob, wrote
/// the messages), fresh seed per look:
/// `TODO_UITEST_SEEDS=CHAT scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/ChatTabUITests/testLight` (then `testDark`).
/// With `TODO_TOUR_OUT=<dir>` upright pictures are written with a line "Hier prüfen: …" (mock-ups apple-iphone-chat / apple-ipad-chat r3).
@MainActor
final class ChatTabUITests: XCTestCase {
    private var app: XCUIApplication!
    private var look = "hell"
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var server = ""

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

    private func run(_ look: String) throws {
        self.look = look
        launch()
        openProject("Todolino")

        // The tab shows "2 neu"; the list has the project chat first and the cards with their numbers.
        let tab = app.buttons["project.tab.chat"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        XCTAssertEqual(tab.value as? String, "2 neu")
        tab.tap()
        let list = app.scrollViews["chat.list"]
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        let project = app.buttons["chat.row.project"]
        XCTAssertTrue(project.waitForExistence(timeout: 15))
        XCTAssertTrue(project.label.hasPrefix("Projekt-Chat, "), project.label)
        let cards = app.buttons.matching(identifier: "chat.row.card")
        XCTAssertEqual(cards.count, 3)
        let chatCard = app.buttons.matching(NSPredicate(format: "identifier == 'chat.row.card' AND label BEGINSWITH 'Chat sichtbar machen'")).firstMatch
        XCTAssertTrue(chatCard.exists)
        XCTAssertTrue(chatCard.label.contains("2 neu"), chatCard.label)
        XCTAssertTrue(chatCard.label.contains("1 Rückfrage offen"), chatCard.label)
        XCTAssertFalse(project.label.contains("1 neu"), "the project chat was read")
        shot("1-liste", "Reiter Chat: Projekt-Chat oben, darunter die Gespräche an Karten; „2 neu“ am Reiter und an „Chat sichtbar machen“, dazu „1 Rückfrage offen“.")

        // Filter "Nur neue": only the conversation with news (and the project chat) stays.
        app.buttons["Nur neue"].tap()
        XCTAssertEqual(app.buttons.matching(identifier: "chat.row.card").count, 1)
        app.buttons["Alle"].tap()
        XCTAssertEqual(app.buttons.matching(identifier: "chat.row.card").count, 3)

        // Opening the conversation reads it: "2 neu" is gone at the tab afterwards.
        chatCard.tap()
        let mine = app.staticTexts["Die Mockups sind fertig."]
        XCTAssertTrue(mine.waitForExistence(timeout: 15), "messages of the card show")
        XCTAssertTrue(app.staticTexts["Soll der Chat auch auf dem Mac im Reiter liegen?"].waitForExistence(timeout: 15), "the open question is shown")
        XCTAssertTrue(app.buttons["An der Karte beantworten"].exists, "with its way to the card")
        shot("2-karte", "Gespräch an der Karte: die Nachrichten von Bob, die offene Rückfrage mit „An der Karte beantworten“, unten das Feld.")
        if !pad {
            // iPhone: the conversation fills the screen; project head and tabs step aside until "‹ Chat".
            XCTAssertFalse(tab.isHittable, "the open conversation uses the whole screen")
            app.buttons["chat.back"].tap()
        }
        XCTAssertTrue(waitForValue(tab, ""), "reading removes the number at the tab: \(String(describing: tab.value))")

        // Back in the list (iPhone) or at the project chat (iPad); then the project chat with a # reference.
        app.buttons["chat.row.project"].tap()
        XCTAssertTrue(app.buttons["chat.ref.card"].firstMatch.waitForExistence(timeout: 15), "Bob's message with its reference chip shows")
        let field = app.textFields["chat.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("Passt gut zu #Akz")
        let pick = app.buttons.matching(NSPredicate(format: "label == 'Akzentfarbe je Nutzer' AND identifier != 'chat.ref.card'")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 10), "typing # offers the cards")
        shot("3-verweis", "Beim Tippen von „#Akz“ bietet das Feld die passende Karte an; ein Tipp setzt den Verweis.")
        pick.tap()
        app.buttons["chat.send"].tap()
        let chips = app.buttons.matching(identifier: "chat.ref.card")
        XCTAssertTrue(app.staticTexts["chat.sentHint"].waitForExistence(timeout: 15), "after sending: Gesendet HH:MM")
        XCTAssertGreaterThanOrEqual(chips.count, 2, "Bob's message and mine show the reference as a chip")
        XCTAssertEqual(chips.firstMatch.label, "Akzentfarbe je Nutzer")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'task:'")).firstMatch.exists, "no raw token")
        shot("4-gesendet", "Projekt-Chat: deine Nachricht rechts; „Akzentfarbe je Nutzer“ steht als umrandeter Chip mit #, darunter „Gesendet HH:MM“.")

        // A tap on the chip opens the card.
        chips.element(boundBy: chips.count - 1).tap()
        XCTAssertTrue(app.buttons["Fertig"].waitForExistence(timeout: 15), "the card opened (its sheet with \"Fertig\")")
        shot("5-karte-offen", "Nach dem Tipp auf den Chip „Akzentfarbe je Nutzer“: die Karte ist geöffnet.")
    }

    /// Card 76AB13D0: the chat tab and the card window show the content of a message with one component: the same `#` and
    /// `@` chips and the same files. Reads only, so both looks run against one seed. It goes on after a failure, so that the
    /// pictures of both places exist (before and after).
    func testMessagesLight() throws { messages("hell") }
    func testMessagesDark() throws { messages("dunkel") }

    private func messages(_ look: String) {
        self.look = look
        continueAfterFailure = true
        launch()
        openProject("Todolino")
        let tab = app.buttons["project.tab.chat"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()

        // References: the chat, then the window of the same card.
        openConversation("Chat sichtbar machen")
        XCTAssertTrue(app.staticTexts["Die Mockups sind fertig."].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["chat.ref.card"].waitForExistence(timeout: 10), "chat: the card reference is a chip")
        XCTAssertTrue(element("chat.ref.person", in: app).exists, "chat: the mention is a chip")
        shot("m1-chat-verweise", "Chat: Bobs Nachricht mit „@“ und „#“ als umrandete Chips.")
        let card = openCardWindow()
        shot("m2-karte-verweise", "Kartenfenster, dieselbe Unterhaltung: „@“ und „#“ als dieselben Chips wie im Chat.")
        let chip = card.buttons["chat.ref.card"]
        XCTAssertTrue(chip.exists, "card window: the card reference is a chip")
        XCTAssertTrue(element("chat.ref.person", in: card).exists, "card window: the mention is a chip")
        XCTAssertFalse(card.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'task:' OR label CONTAINS 'user:'")).firstMatch.exists, "no raw token")
        if chip.exists {
            XCTAssertEqual(chip.label, "Deploy: Vergleich lokal und Server")
            chip.tap()
            XCTAssertTrue(text("Bitte den Knopf umbenennen.", in: app).waitForExistence(timeout: 15), "the chip opens the card it names")
        }
        closeCardWindow()

        // Files: the chat, then the window of the same card.
        openConversation("Deploy: Vergleich")
        XCTAssertTrue(app.staticTexts["Bitte den Knopf umbenennen."].waitForExistence(timeout: 15))
        let messages = app.scrollViews["chat.messages"]
        XCTAssertTrue(messages.staticTexts["entwurf.png"].waitForExistence(timeout: 10), "chat: the upload is a message")
        shot("m3-chat-anhang", "Chat: die hochgeladene Datei „entwurf.png“ steht als Nachricht von Bob da.")
        let deploy = openCardWindow()
        XCTAssertTrue(text("entwurf.png", in: deploy).exists, "card window: the upload is a message")
        shot("m4-karte-anhang", "Kartenfenster, dieselbe Unterhaltung: „entwurf.png“ sieht aus wie im Chat.")
        closeCardWindow()
    }

    /// Card 35024EC5: the project chat shows what happened to cards between the messages (review asked, question asked, card
    /// done), in plain words like the web app. Reads only, so both looks run against one seed.
    func testEventsLight() throws { try events("hell") }
    func testEventsDark() throws { try events("dunkel") }

    private func events(_ look: String) throws {
        self.look = look
        launch()
        openProject("Todolino")
        let tab = app.buttons["project.tab.chat"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        let project = app.buttons["chat.row.project"]
        XCTAssertTrue(project.waitForExistence(timeout: 15))
        shot("e0-liste", "Reiter „Chat“: Tippe oben auf „Projekt-Chat“. Dort stehen jetzt auch die Ereignisse der Karten.")
        project.tap()
        let lines = app.staticTexts.matching(identifier: "chat.event")
        func line(_ ending: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "identifier == 'chat.event' AND label ENDSWITH %@", ending)).firstMatch
        }
        // The seed acts as a person (Alice), so the lines name her; agents would read "Claude (Agent)".
        XCTAssertTrue(line(" hat eine Rückfrage gestellt: #Chat sichtbar machen").waitForExistence(timeout: 15), "question line: \(lines.allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(line(" hat ein Review angefragt: #Deploy: Vergleich lokal und Server").exists, "review line")
        XCTAssertTrue(line(" hat die Karte erledigt: #Akzentfarbe je Nutzer").exists, "done line")
        XCTAssertEqual(lines.count, 3, "review, question and ONE done line for a card that was taken over, reviewed and accepted: \(lines.allElementsBoundByIndex.map(\.label))")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'review.requested' OR label CONTAINS 'question.asked' OR label CONTAINS 'status_changed'")).firstMatch.exists, "no internal event names")
        XCTAssertTrue(app.staticTexts["Super, die Farben sind durch. Danke euch!"].exists, "the newer message stands after the lines")
        shot("e1-ereigniszeilen", "Projekt-Chat: zwischen den Nachrichten stehen kleine graue Zeilen – „Review angefragt“, „Rückfrage gestellt“ und genau einmal „Karte erledigt“; darunter die neuere Nachricht.")
        let field = app.textFields["chat.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText("Sieht gut aus.")
        app.buttons["chat.send"].tap()
        XCTAssertTrue(app.staticTexts["chat.sentHint"].waitForExistence(timeout: 15))
        XCTAssertEqual(lines.count, 3, "sending keeps the lines")
        shot("e2-gesendet", "Nach dem Senden: deine Nachricht steht unter den Ereigniszeilen, die Zeilen bleiben.")
    }

    private func element(_ id: String, in root: XCUIElement) -> XCUIElement { root.descendants(matching: .any)[id].firstMatch }

    /// From the list (iPhone: back first) into the conversation at a card.
    private func openConversation(_ title: String) {
        if !pad, app.buttons["chat.back"].exists { app.buttons["chat.back"].tap() }
        let row = app.buttons.matching(NSPredicate(format: "identifier == 'chat.row.card' AND label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
    }

    /// A bubble of the card window is one element for VoiceOver: its text is part of the label.
    private func text(_ part: String, in root: XCUIElement) -> XCUIElement {
        root.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// "Zur Karte", then down to the card's chat.
    private func openCardWindow() -> XCUIElement {
        app.buttons["chat.openCard"].tap()
        XCTAssertTrue(app.buttons["Fertig"].waitForExistence(timeout: 15), "the card window opened")
        let conversation = app.descendants(matching: .any)["chat.task"].firstMatch
        for _ in 0..<8 where !(conversation.exists && conversation.frame.maxY <= app.windows.firstMatch.frame.maxY - 80) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(conversation.exists, "the card's chat is there")
        return conversation
    }

    private func closeCardWindow() {
        let done = app.buttons["Fertig"].firstMatch
        if done.exists { done.tap() }
        XCTAssertTrue(app.buttons["chat.openCard"].waitForExistence(timeout: 15), "back in the chat")
    }

    /// Abnahme f-f5d4c9d7, Nachforderung 2: with the role "Lesen" there is no field, but a way to ask for the role (as in the web app):
    /// "Kommentieren" at the card, "Bearbeiten" in the project chat. Seed `CHAT`: Bob's project "Vereinsfest", Alice reads.
    func testRoleRequestLight() throws { try roleRequest("hell") }
    func testRoleRequestDark() throws { try roleRequest("dunkel") }

    private func roleRequest(_ look: String) throws {
        self.look = look
        launch()
        openProject("Vereinsfest")
        let tab = app.buttons["project.tab.chat"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()

        // Card conversation first: no field, "Rolle ‚Kommentieren‘ anfragen".
        let card = app.buttons.matching(NSPredicate(format: "identifier == 'chat.row.card' AND label BEGINSWITH 'Plakat drucken'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        XCTAssertTrue(app.staticTexts["Der Entwurf liegt im Ordner."].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["chat.readOnlyHint"].waitForExistence(timeout: 10), "role Lesen: only reading")
        XCTAssertFalse(app.textFields["chat.field"].exists, "no field without the role")
        let askComment = app.buttons["chat.roleRequest"]
        XCTAssertTrue(askComment.waitForExistence(timeout: 10))
        XCTAssertEqual(askComment.label, "Rolle ‚Kommentieren‘ anfragen")
        shot("6-lesen-anfragen", "Rolle „Lesen“ am Kartengespräch: kein Feld, sondern der Hinweis und der Knopf „Rolle ‚Kommentieren‘ anfragen“.")
        askComment.tap()
        let asked = app.staticTexts["chat.roleAsked"]
        XCTAssertTrue(asked.waitForExistence(timeout: 15), "the request went to the server")
        XCTAssertEqual(asked.label, "Angefragt: Rolle ‚Kommentieren‘. Die Verwaltung des Projekts sieht deine Anfrage.")
        XCTAssertFalse(app.buttons["chat.roleRequest"].exists)
        shot("7-angefragt", "Nach dem Tipp: „Angefragt: Rolle ‚Kommentieren‘. Die Verwaltung des Projekts sieht deine Anfrage.“ statt des Knopfes.")

        // The project chat asks for "Bearbeiten" (a higher role than the one already asked for).
        if !pad { app.buttons["chat.back"].tap() }
        app.buttons["chat.row.project"].tap()
        XCTAssertTrue(app.staticTexts["Wer druckt die Plakate bis Freitag?"].waitForExistence(timeout: 15))
        let askEdit = app.buttons["chat.roleRequest"]
        XCTAssertTrue(askEdit.waitForExistence(timeout: 10))
        XCTAssertEqual(askEdit.label, "Rolle ‚Bearbeiten‘ anfragen")
        askEdit.tap()
        XCTAssertTrue(app.staticTexts["chat.roleAsked"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["chat.roleAsked"].label, "Angefragt: Rolle ‚Bearbeiten‘. Die Verwaltung des Projekts sieht deine Anfrage.")
        shot("8-angefragt-projekt", "Projekt-Chat mit Rolle „Lesen“: „Angefragt: Rolle ‚Bearbeiten‘. Die Verwaltung des Projekts sieht deine Anfrage.“")
    }

    // MARK: Helpers

    private func launch() {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = ProcessInfo.processInfo.environment["TODO_UITEST_TOKEN"]
        if !pad { app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects" }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let ready = pad ? app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seitenleiste' OR identifier == 'ToggleSidebar' OR label == 'Für dich'")).firstMatch
                        : app.tabBars.buttons["Projekte"]
        if !ready.waitForExistence(timeout: 30) { app.terminate(); app.launch() }
        XCTAssertTrue(ready.waitForExistence(timeout: 30), "app is signed in")
    }

    private func openProject(_ name: String) {
        if !pad { app.tabBars.buttons["Projekte"].tap() }
        // iPad: the sidebar header also starts with the account name, so the project row is the last match.
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name))
        let row = pad ? rows.element(boundBy: max(rows.count - 1, 0)) : rows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "project \(name) is listed")
        if pad { _ = app.staticTexts["Meine Projekte"].waitForExistence(timeout: 10) }
        let target = pad ? app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).allElementsBoundByIndex.last ?? row : row
        target.tap()
        // The list still settles while its counts arrive (slow machines); a tap that lands in that moment is lost.
        if !pad, !app.buttons["project.tab.chat"].waitForExistence(timeout: 10), target.isHittable { target.tap() }
    }

    private func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval = 15) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if (element.value as? String ?? "") == value { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    /// Upright screenshot with the line what to check on top.
    private func shot(_ name: String, _ caption: String) {
        let full = "chat-\(pad ? "ipad" : "iphone")-\(look)-\(name)"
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
