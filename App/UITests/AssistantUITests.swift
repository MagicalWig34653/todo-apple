import XCTest

/// Card F23E453D (Chat 10b App): the assistant against the real backend and the real todo-runner (only the model is replaced
/// by `scripts/assistant-fake-claude.py`). One fresh backend per method:
/// `TODO_UITEST_SEEDS=CHAT TODO_UITEST_RUNNER_BIN=<todo-runner> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/AssistantUITests/testStatesLight`
/// With `TODO_TOUR_OUT=<dir>` pictures are written with a line "Hier prüfen: …" (mock-ups apple-iphone-assistent / apple-mac-assistent r3).
@MainActor
final class AssistantUITests: XCTestCase {
    private var app: XCUIApplication!
    private var look = "hell"
    private var textSize: String?
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var server = "", proxy = "", control = "", token = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"],
              let control = env["TODO_UITEST_RUNNER"], !control.isEmpty else { throw XCTSkip("needs TODO_UITEST_RUNNER_BIN (scripts/ui-tests.sh)") }
        (self.server, self.token, self.proxy, self.control) = (server, token, proxy, control)
        XCUIDevice.shared.orientation = pad ? .landscapeLeft : .portrait
    }

    override func tearDown() async throws {
        if let run = testRun, run.totalFailureCount > 0, app != nil { shot("fehlerbild", "Fehlerbild") }
        app?.terminate()
        _ = try? await call(proxy, "POST", "/__control", body: [:])
        _ = try? await call(control, "GET", "/stop")
    }

    func testStatesLight() async throws { try await states("hell") }
    func testStatesDark() async throws { try await states("dunkel") }

    /// Loading, load error, empty, no runner, answer, working, failed, runner offline: each appears and disappears again.
    private func states(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        try await call(proxy, "POST", "/__control", body: ["assistant-status": ["hold": true]])
        launch()
        openProject("Todolino")
        openAssistant()

        let loading = element("assistant.loading")
        XCTAssertTrue(loading.waitForExistence(timeout: 15), "loading state while the server has not answered")
        shot("1-laedt", "Assistent beim Öffnen: „Der Assistent wird geladen …“.")
        try await call(proxy, "POST", "/__control", body: [:])
        let empty = element("assistant.empty")
        XCTAssertTrue(empty.waitForExistence(timeout: 20), "empty conversation")
        XCTAssertFalse(loading.exists)
        closeAssistant()

        try await call(proxy, "POST", "/__control", body: ["assistant-status": ["status": 500, "body": [:]]])
        openAssistant()
        let broken = element("assistant.statusFailed")
        XCTAssertTrue(broken.waitForExistence(timeout: 20), "load error")
        shot("2-ladefehler", "Der Server antwortet nicht: „Der Assistent ist gerade nicht erreichbar.“ mit „Neu laden“.")
        try await call(proxy, "POST", "/__control", body: [:])
        app.buttons["Neu laden"].tap()
        XCTAssertTrue(empty.waitForExistence(timeout: 20))
        XCTAssertFalse(broken.exists)

        XCTAssertTrue(app.staticTexts["Frag deinen Assistenten."].exists)
        XCTAssertTrue(app.staticTexts["Projekt Todolino"].exists, "the open project is the context")
        XCTAssertTrue(app.staticTexts["Nur du siehst dieses Gespräch."].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "assistant.suggestion").count, 3)
        shot("3-leer", "Leeres Gespräch: Erklärung und drei Fragen zum Antippen, oben „Bezieht sich auf: Projekt Todolino“.")

        // Never paired: the question is kept and says so.
        app.buttons["Was braucht mich heute?"].tap()
        let away = element("assistant.runnerOffline")
        XCTAssertTrue(away.waitForExistence(timeout: 20), "waiting without a runner")
        XCTAssertTrue(app.staticTexts["Noch kein Runner für dein Konto."].exists)
        XCTAssertFalse(empty.exists)
        shot("4-ohne-runner", "Noch kein Runner gekoppelt: die Frage ist gespeichert und wartet.")

        // Lino's state on 8.12. (card ECBA4F15): a Mac is paired but reports only "sprache".
        let unfit = try await pairVoiceOnlyDevice("Linos MacBook Pro")
        closeAssistant()
        openAssistant()
        XCTAssertTrue(app.staticTexts["Dein Runner kann den Assistenten noch nicht."].waitForExistence(timeout: 30), "paired but unfit")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "„Linos MacBook Pro“ ist gekoppelt, meldet den Assistenten aber nicht.")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Noch kein Runner für dein Konto."].exists)
        shot("4b-runner-ungeeignet", "Mac ist gekoppelt, kann den Assistenten aber nicht: der Kasten nennt das Gerät und was zu tun ist.")
        try await call(server, "DELETE", "/v1/agents/devices/\(unfit)", body: [:], token: token)

        try await startRunner()
        let answer = element("assistant.answer")
        XCTAssertTrue(answer.waitForExistence(timeout: 60), "the runner answers the stored question")
        XCTAssertTrue(away.waitForNonExistence(timeout: 10), "the box is gone with the answer")
        XCTAssertTrue(app.buttons.matching(identifier: "assistant.source").firstMatch.exists, "the answer names its source")
        shot("5-antwort", "Antwort (Testmodell über den echten Runner) mit „Quellen:“ zum Antippen; der Hinweis zum Runner ist weg.")

        ask("Bitte langsam alles prüfen")
        let working = element("assistant.working")
        XCTAssertTrue(working.waitForExistence(timeout: 20), "working state")
        shot("6-arbeitet", "Der Assistent arbeitet: was er liest, ein Balken und „Abbrechen“.")
        app.buttons["assistant.cancel"].tap()
        XCTAssertTrue(working.waitForNonExistence(timeout: 15), "withdrawn question leaves the conversation")

        ask("Das ist kaputt")
        let failed = element("assistant.failed")
        XCTAssertTrue(failed.waitForExistence(timeout: 60), "the runner could not answer")
        shot("7-fehler", "Die Antwort ist nicht angekommen: „Noch einmal senden“.")
        app.buttons["assistant.retry"].tap()
        XCTAssertTrue(failed.waitForNonExistence(timeout: 60), "the error goes away")
        XCTAssertTrue(waitForCount(app.descendants(matching: .any).matching(identifier: "assistant.answer"), atLeast: 2), "answered on the second try")

        // The subscription of the runner is used up: said as such, the question is kept.
        ask("Ist das Abo voll?")
        let limit = element("assistant.limit")
        XCTAssertTrue(limit.waitForExistence(timeout: 60), "subscription limit")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Die Claude-Abos sind gerade ausgelastet.")).firstMatch.exists)
        shot("10-abo", "Abo ausgelastet: wann es weitergeht, die Frage ist gespeichert, „Frage zurückziehen“.")
        app.buttons["assistant.withdraw"].tap()
        XCTAssertTrue(limit.waitForNonExistence(timeout: 15))

        // Paired, but gone: the server counts it as offline 90 s after its last sign of life.
        try await call(control, "GET", "/stop")
        try await waitForRunnerOffline()
        // The server says "notify" only with APNs and a registered device, which the test backend has not: its own status
        // with that one flag set.
        var reachable = try await call(server, "GET", "/v1/assistant/status", token: token)
        reachable["notify"] = true
        try await call(proxy, "POST", "/__control", body: ["assistant-status": ["body": reachable]])
        ask("Noch eine Frage")
        XCTAssertTrue(away.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Runner nicht erreichbar."].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Du bekommst dann eine Mitteilung.")).firstMatch.waitForExistence(timeout: 40), "the box says that a notification will come")
        shot("8-runner-aus", "Runner aus: „Runner nicht erreichbar.“, „Frage zurückziehen“ und „Zum Projekt-Chat“.")
        app.buttons["assistant.withdraw"].tap()
        XCTAssertTrue(away.waitForNonExistence(timeout: 15))
        try await call(proxy, "POST", "/__control", body: [:])

        app.buttons["assistant.history"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "assistant.conversation.row").firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons["assistant.history"].label, "‹ Zurück zum Gespräch")
        // Next to the long way back the bar has no room for "Assistent"; it was cut to "Assi…". The page has its own heading.
        if UIDevice.current.userInterfaceIdiom == .phone { XCTAssertFalse(app.navigationBars.staticTexts["Assistent"].exists, "no cut-off title") }
        shot("9-gespraeche", "Frühere Gespräche: erste Frage, Datum, Bezug, Zahl der Nachrichten, „Löschen“ je Gespräch.")
        app.buttons["assistant.history"].tap()
        XCTAssertTrue(element("assistant.answer").waitForExistence(timeout: 15), "back in the conversation")
        XCTAssertFalse(app.buttons.matching(identifier: "assistant.conversation.row").firstMatch.exists)
        shot("11-zurueck", "Nach „‹ Zurück zum Gespräch“: wieder das Gespräch, in dem man war.")
        app.buttons["assistant.history"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "assistant.conversation.row").firstMatch.waitForExistence(timeout: 15))
        app.buttons["Neues Gespräch"].tap()
        XCTAssertTrue(empty.waitForExistence(timeout: 15))
        closeAssistant()
        XCTAssertTrue(empty.waitForNonExistence(timeout: 10))
    }

    // MARK: Comment and order to the brain (card 94781A2B, concept §10.5)

    func testActionsLight() async throws { try await actions("hell") }
    func testActionsDark() async throws { try await actions("dunkel") }

    /// Nothing leaves the app without the tap: comment (change, lost send, sent), discard, order, withdraw; then an account
    /// that may only read (no send button) and, with the right to comment, whose order goes out with one tap.
    private func actions(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        try await startRunner()
        launch()
        openProject("Todolino")
        openAssistant()

        ask("Schreib an die Karte, dass ich die Farben am Montag prüfe.")
        let card = actionCard(1)
        XCTAssertTrue(card.waitForExistence(timeout: 60), "the proposal")
        assertTitle(card, "Kommentar · noch nicht gesendet")
        XCTAssertFalse(element("assistant.answer").exists, "a proposal alone has no empty bubble above it")
        let conversation = try await newestConversation(token)
        let taskID = (conversation.action["taskID"] as? String) ?? ""
        let taskTitle = (conversation.action["taskTitle"] as? String) ?? ""
        let before = try await comments(taskID)
        XCTAssertTrue(card.staticTexts["„Ich prüfe die Farben am Montag.“"].exists)
        XCTAssertTrue(card.staticTexts["Sichtbar für alle Beteiligten · in deinem Namen"].exists)
        XCTAssertTrue(target(card).label.contains(taskTitle), "the card stands on its own: \(target(card).label)")
        shot("a1-kommentar-vorschlag", "Der Kommentar steht im Wortlaut mit Karte da; noch ist nichts gesendet.")

        card.buttons["assistant.action.edit"].tap()
        let input = card.textFields["assistant.action.field"].exists ? card.textFields["assistant.action.field"] : card.textViews["assistant.action.field"]
        XCTAssertTrue(input.waitForExistence(timeout: 10), "the wording can be changed")
        input.tap()
        input.typeText(" Ab 14 Uhr.")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(card.buttons["assistant.action.send"].isHittable, "the keyboard and the question field leave the send button free")
        XCTAssertFalse(card.buttons["assistant.action.discard"].exists, "while editing there is only „Abbrechen“")
        shot("a2a-kommentar-aendern", "Wortlaut ändern: Feld, „Kommentar senden“ und „Abbrechen“ bleiben über der Tastatur erreichbar.")
        try await call(proxy, "POST", "/__control", body: ["assistant-action": ["drop": true]])
        card.buttons["assistant.action.send"].tap()
        let failed = card.staticTexts["assistant.action.failed"]
        XCTAssertTrue(failed.waitForExistence(timeout: 30), "a lost send says so")
        XCTAssertTrue((input.value as? String)?.contains("Ab 14 Uhr.") == true, "the text stays")
        let untouched = try await comments(taskID)
        XCTAssertEqual(untouched.count, before.count)
        shot("a2-kommentar-fehler", "Senden hat nicht geklappt: Meldung in Rot, dein geänderter Text bleibt im Feld.")

        try await call(proxy, "POST", "/__control", body: [:])
        card.buttons["assistant.action.send"].tap()
        assertTitle(card, "✓ Kommentar gesendet")
        XCTAssertFalse(failed.exists)
        let sent = try await comments(taskID)
        XCTAssertEqual(sent.count, before.count + 1)
        XCTAssertTrue(sent.last?.contains("Ab 14 Uhr.") == true, "the shown wording went out: \(sent.last ?? "")")
        shot("a3-kommentar-gesendet", "Nach dem Tipp: „✓ Kommentar gesendet“, mit „Karte öffnen“ und „Zurückziehen“.")

        ask("Gib dem Brain den Auftrag, die Mockups fürs Handy zu ergänzen.")
        let order = actionCard(2)
        XCTAssertTrue(order.waitForExistence(timeout: 60))
        assertTitle(order, "Auftrag ans Brain · noch nicht gesendet")
        // The assistant chose the colour card: the person sees it and corrects it before sending.
        order.buttons["assistant.action.otherCard"].tap()
        let pick = order.buttons.matching(NSPredicate(format: "identifier == 'assistant.action.card' AND label == 'Chat sichtbar machen'")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 20), "the cards of the project")
        shot("a3a-andere-karte", "Der Assistent hat die falsche Karte gewählt: „Andere Karte“ zeigt die Karten des Projekts.")
        pick.tap()
        XCTAssertTrue(order.buttons["assistant.action.send"].waitForExistence(timeout: 20))
        XCTAssertTrue(target(order).label.contains("Chat sichtbar machen"), target(order).label)
        let orderTaskID = (try await newestConversation(token)).action["taskID"] as? String ?? ""
        shot("a4-auftrag-vorschlag", "Der Auftrag ans Brain wartet auf „An das Brain senden“.")
        order.buttons["An das Brain senden"].tap()
        assertTitle(order, "✓ Auftrag ans Brain gesendet")
        let ordered = try await comments(orderTaskID)
        XCTAssertEqual(ordered.last, "Auftrag ans Brain: Mockups für den Chat am Handy ergänzen")
        shot("a5-auftrag-gesendet", "Gesendet: Das Brain meldet sich im Gespräch an der Karte.")
        order.buttons["assistant.action.withdraw"].tap()
        assertTitle(order, "Zurückgezogen")
        let ordersAfter = try await comments(orderTaskID)
        XCTAssertEqual(ordersAfter.last, "Auftrag ans Brain zurückgezogen: Mockups für den Chat am Handy ergänzen")
        let withdrawn = try await comments(taskID)
        shot("a6-auftrag-zurueckgezogen", "„Zurückziehen“ schreibt an die Karte, dass der Auftrag nicht mehr gilt.")

        ask("Schreib noch einmal an die Karte.")
        let third = actionCard(3)
        XCTAssertTrue(third.waitForExistence(timeout: 60))
        third.buttons["assistant.action.discard"].tap()
        assertTitle(third, "Verworfen")
        XCTAssertFalse(third.buttons["assistant.action.send"].exists)
        let kept = try await comments(taskID)
        XCTAssertEqual(kept.count, withdrawn.count, "nothing was sent")
        shot("a7-verworfen", "„Verwerfen“: nichts wurde gesendet.")

        card.buttons["assistant.action.open"].tap()
        XCTAssertTrue(element("task.title").waitForExistence(timeout: 20), "the card opens")
        XCTAssertEqual(element("task.title").value as? String, taskTitle, "the card of the comment")

        // A second account (like Vaty): reading is not enough, commenting is, and the order needs no approval.
        app.terminate()
        let second = try await call(control, "GET", "/account?name=Vaty")["token"] as? String ?? ""
        let me = try await call(server, "GET", "/v1/me", token: second)
        let secondID = me["id"] as? String ?? (me["user"] as? [String: Any])?["id"] as? String ?? ""
        try await call(server, "PUT", "/v1/admin/assistant-access/accounts/\(secondID)", token: token)
        let overview = try await call(server, "GET", "/v1/admin/assistant-access", token: token)
        let runnerID = ((overview["runners"] as? [[String: Any]])?.first?["deviceID"] as? String) ?? ""
        try await call(server, "PUT", "/v1/admin/assistant-access/runners/\(runnerID)", token: token)
        let projectID = (conversation.action["projectID"] as? String) ?? ""
        func grant(_ role: String) async throws {
            try await call(server, "PUT", "/v1/projects/\(projectID)/grants", body: ["principalType": "person", "principalID": secondID, "role": role], token: token)
        }
        try await grant("read")
        launch(token: second)
        openProject("Todolino")
        openAssistant()
        ask("Gib dem Brain den Auftrag, die Farben fürs Handy zu prüfen.")
        let denied = actionCard(1)
        XCTAssertTrue(denied.waitForExistence(timeout: 60))
        assertTitle(denied, "Auftrag ans Brain · du darfst dort nicht schreiben")
        XCTAssertFalse(denied.buttons["assistant.action.send"].exists)
        shot("a8-ohne-recht", "Nur Leserecht: kein Sendeknopf, dafür „Rolle ‚Kommentieren‘ anfragen“.")
        denied.buttons["assistant.action.role"].tap()
        XCTAssertTrue(denied.staticTexts["assistant.action.roleAsked"].waitForExistence(timeout: 20), "the request is confirmed")
        XCTAssertFalse(denied.buttons["assistant.action.role"].exists)
        shot("a9-rolle-angefragt", "Nach dem Tipp: die Anfrage ist raus, die Verwaltung des Projekts sieht sie.")

        app.terminate()
        try await grant("comment")
        launch(token: second)
        openProject("Todolino")
        openAssistant()
        let allowed = actionCard(1)
        XCTAssertTrue(allowed.buttons["assistant.action.send"].waitForExistence(timeout: 30), "with the right to comment")
        allowed.buttons["assistant.action.send"].tap()
        assertTitle(allowed, "✓ Auftrag ans Brain gesendet")
    }

    /// The n-th proposal of the conversation (from 1).
    private func actionCard(_ n: Int) -> XCUIElement {
        app.otherElements.matching(identifier: "assistant.action").element(boundBy: n - 1)
    }

    private func target(_ card: XCUIElement) -> XCUIElement {
        card.descendants(matching: .any).matching(identifier: "assistant.action.target").firstMatch
    }

    private func assertTitle(_ card: XCUIElement, _ title: String) {
        XCTAssertTrue(card.staticTexts[title].waitForExistence(timeout: 20), "title „\(title)“")
    }

    private func newestConversation(_ token: String) async throws -> (id: String, action: [String: Any]) {
        let list = try await array("/v1/assistant/conversations", token: token)
        let id = list.first?["id"] as? String ?? ""
        let detail = try await call(server, "GET", "/v1/assistant/conversations/\(id)", token: token)
        let action = (detail["messages"] as? [[String: Any]])?.last?["action"] as? [String: Any] ?? [:]
        return (id, action)
    }

    private func comments(_ taskID: String) async throws -> [String] {
        try await array("/v1/tasks/\(taskID)/comments", token: token).compactMap { $0["body"] as? String }
    }

    private func array(_ path: String, token: String) async throws -> [[String: Any]] {
        var request = URLRequest(url: URL(string: server + path)!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
    }

    func testDeleteAsksFirstLight() async throws { try await deleting("hell") }
    func testDeleteAsksFirstDark() async throws { try await deleting("dunkel") }

    /// "Löschen" removes a conversation for good, so it asks first; backing out keeps it.
    private func deleting(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        _ = try await ask(api: "Die ältere Frage zum Konzept", token: token)
        _ = try await ask(api: "Was fehlt noch für die Mockups?", token: token)
        launch()
        openProject("Todolino")
        openAssistant()
        app.buttons["assistant.history"].tap()
        let rows = app.buttons.matching(identifier: "assistant.conversation.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(rows.count, 2)
        shot("loeschen-1-vorher", "Zwei frühere Gespräche, „Löschen“ je Zeile.")

        let delete = app.buttons["Gespräch „Die ältere Frage zum Konzept“ löschen"]
        delete.tap()
        let confirm = app.buttons["Gespräch löschen"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "asks before it deletes")
        shot("loeschen-2-rueckfrage", "Nach „Löschen“ kommt erst die Rückfrage; gelöscht ist noch nichts.")
        let cancel = app.buttons["assistant.history.cancel"]
        XCTAssertTrue(cancel.exists, "the way back is a visible button, not a tap beside a popover")
        cancel.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 10))
        XCTAssertEqual(rows.count, 2, "backing out keeps the conversation")

        delete.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 15))
        XCTAssertEqual(rows.count, 1)
        var request = URLRequest(url: URL(string: server + "/v1/assistant/conversations")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((try JSONSerialization.jsonObject(with: data) as? [Any])?.count, 1, "gone on the server too")
        shot("loeschen-3-nachher", "Bestätigt: das Gespräch ist weg, das andere bleibt.")
    }

    /// 7B4DCABF / §10.10: the tap on "Deine Antwort ist da." opens exactly that conversation, not the newest one.
    func testPushOpensItsConversation() async throws {
        try await grantAccess()
        let older = try await ask(api: "Die ältere Frage zum Konzept", token: token)
        try await startRunner()
        _ = try await ask(api: "Die neueste Frage", token: token)
        // A notification in the server's payload format, shown and tapped like a push (see `PushOpenUITests`).
        let payload: [String: Any] = ["kind": "assistant", "subjectID": UUID().uuidString,
            "aps": ["category": "TODO_ASSISTANT", "thread-id": older, "alert": ["title": "Assistent", "body": "Deine Antwort ist da."]]]
        launch(extra: ["TODO_DEBUG_LOCAL_PUSH": json(payload), "TODO_DEBUG_LOCAL_PUSH_DELAY": "60"])
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = NSPredicate(format: "label IN %@", ["Erlauben", "Allow"])
        for _ in 0..<8 {
            if springboard.buttons.matching(allow).firstMatch.exists { springboard.buttons.matching(allow).firstMatch.tap(); break }
            if app.buttons.matching(allow).firstMatch.exists { app.buttons.matching(allow).firstMatch.tap(); break }
            sleep(1)
        }
        openProject("Todolino")
        openAssistant()
        XCTAssertTrue(app.staticTexts["Die neueste Frage"].waitForExistence(timeout: 20), "the assistant shows the newest conversation")
        shot("push-1-vorher", "Vor der Mitteilung: der Assistent zeigt das neueste Gespräch („Die neueste Frage“).")
        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Deine Antwort ist da.")).firstMatch
        if !banner.waitForExistence(timeout: 70) {
            // This simulator presents no banners (see `PushOpenUITests`): pull down the notification list instead.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.001))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)))
        }
        XCTAssertTrue(banner.waitForExistence(timeout: 20), "the notification is shown")
        shot("push-2-mitteilung", "Die Mitteilung „Deine Antwort ist da.“ gehört zum ÄLTEREN Gespräch. Antippen.")
        banner.tap()
        XCTAssertTrue(app.staticTexts["Die ältere Frage zum Konzept"].waitForExistence(timeout: 30), "with the conversation of the push")
        XCTAssertFalse(app.staticTexts["Die neueste Frage"].exists)
        shot("push-3-nachher", "Nach dem Tipp: genau das ältere Gespräch, nicht das neueste (Antwort vom Testmodell).")
    }

    /// 7B4DCABF: the request is seen and decided in the app; the other account asks in the app.
    func testRequestAndApproval() async throws {
        try await grantAccess()
        let mara = try await call(control, "GET", "/account?name=Mara")["token"] as? String ?? ""
        launch(token: mara)
        openAssistant()
        let blocked = element("assistant.blocked")
        XCTAssertTrue(blocked.waitForExistence(timeout: 60))
        XCTAssertTrue(app.staticTexts["Der Assistent ist vorerst nur für Lino und Vaty da."].exists)
        shot("a-nicht-frei", "Ein anderes Konto: für wen der Assistent da ist, „Bei Lino anfragen“, „Zum Projekt-Chat“.")
        app.buttons["Bei Lino anfragen"].tap()
        XCTAssertTrue(element("assistant.asked").waitForExistence(timeout: 60))
        XCTAssertFalse(app.buttons["Bei Lino anfragen"].exists)
        shot("b-angefragt", "Nach dem Tipp steht statt des Knopfes „Angefragt · Die Anfrage liegt bei Lino“.")
        app.terminate()

        let requests = try await call(server, "GET", "/v1/admin/assistant-access", token: token)["requests"] as? [[String: Any]] ?? []
        let request = requests.first?["id"] as? String ?? ""
        launch(extra: ["TODO_DEBUG_DELIVER_DELAY": "3", "TODO_DEBUG_DELIVER_RESPONSE": json([
            "kind": "assistant", "subjectID": request,
            "aps": ["category": "TODO_ASSISTANT", "alert": ["title": "Assistent angefragt", "body": "Mara möchte den Assistenten nutzen."]],
        ])])
        let card = element("assistant.ask")
        XCTAssertTrue(card.waitForExistence(timeout: 40), "the tap on the request opens „Für dich“ with the request")
        XCTAssertTrue(app.staticTexts["Mara möchte den Assistenten nutzen"].exists)
        XCTAssertFalse(element("forMe.empty").exists, "something waits: no „Nichts wartet auf dich“ beside the request")
        XCTAssertFalse(element("assistant.panel").exists)
        shot("c-anfrage", "„Für dich“ beim Administrator: die Anfrage mit „Freigeben“ und „Ablehnen“.")
        app.buttons["assistant.ask.approve"].tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 60), "decided requests leave the feed")
        let status = try await call(server, "GET", "/v1/assistant/status", token: mara)
        XCTAssertEqual(status["available"] as? Bool, true)
    }

    func testMarkdownLight() async throws { try await markdown("hell") }
    func testMarkdownDark() async throws { try await markdown("dunkel") }

    /// Card F5347950: the answer comes through server and runner as Markdown and is shown formatted, not raw.
    private func markdown(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        // The chat seed finishes this card, and the assistant gets only open cards to name.
        try await reopen("Akzentfarbe je Nutzer")
        try await startRunner()
        launch()
        openProject("Todolino")
        openAssistant()
        XCTAssertTrue(element("assistant.empty").waitForExistence(timeout: 20))
        shot("markdown-0-vorher", "Vorher: leeres Gespräch, gleich wird gefragt.")
        ask("Zeig mir die Woche langsam als Markdown")
        XCTAssertTrue(element("assistant.working").waitForExistence(timeout: 20))
        shot("markdown-1-arbeitet", "Während: der Assistent arbeitet an der Antwort.")
        XCTAssertTrue(element("assistant.answer").waitForExistence(timeout: 60), "the runner answers")
        XCTAssertTrue(element("assistant.working").waitForNonExistence(timeout: 10))
        app.swipeDown()   // away with the keyboard
        let shown = app.staticTexts
        func containing(_ part: String) -> XCUIElement { shown.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }

        XCTAssertTrue(shown["Diese Woche"].waitForExistence(timeout: 15), "heading without #")
        XCTAssertTrue(containing("Drei Dinge sind in Arbeit, eines ist fast fertig.").exists, "bold and italic without stars")
        XCTAssertTrue(shown["Mockups fürs Handy zeichnen"].exists, "list item without dash")
        XCTAssertTrue(element("markdown.table").exists, "the table is a table")
        XCTAssertTrue(shown["Nächster Schritt"].exists, "table head is its own cell")
        XCTAssertTrue(element("markdown.code").exists, "code block")
        for raw in ["**", "```", "|---", "## ", "](https", "](javascript"] {
            XCTAssertFalse(containing(raw).exists, "raw Markdown left: \(raw)")
        }
        XCTAssertTrue(app.links.matching(NSPredicate(format: "label CONTAINS %@", "Todolino-Hilfe")).firstMatch.exists, "web link is a link")
        XCTAssertFalse(app.links.matching(NSPredicate(format: "label CONTAINS %@", "Skript")).firstMatch.exists, "a script link is plain text")
        XCTAssertTrue(containing("<b>kein HTML</b>").exists, "HTML stays text")
        // The title arrives with the card, which is loaded after the answer.
        XCTAssertTrue(containing("„Akzentfarbe je Nutzer“").waitForExistence(timeout: 30), "a card named in the answer shows its title")
        XCTAssertTrue(element("assistant.source").exists, "and a chip under „Quellen“ that opens it")

        // The conversation opens at its end; the pictures go from the top of the answer down.
        for _ in 0..<6 where !shown["Diese Woche"].isHittable { app.swipeDown() }
        shot("markdown-2-anfang", "Antwort des Assistenten: Überschrift, fett und kursiv, Listen, Link und eine genannte Karte mit ihrem Titel, ohne Sternchen und Striche.")
        // `isHittable` is already true behind the see-through question field, so the frames decide.
        let last = containing("<b>kein HTML</b>")
        func lastIsFree() -> Bool { last.frame.maxY < element("assistant.field").frame.minY }
        for _ in 0..<6 where !lastIsFree() { app.swipeUp() }
        XCTAssertTrue(lastIsFree(), "the end of the answer can be reached")
        shot("markdown-3-ende", "Weiter unten: Tabelle, Codeblock und Zitat; ganz unten bleiben Skript-Link und HTML einfacher Text.")
    }

    /// The largest everyday text sizes: the table does not fit any more and is scrolled sideways, nothing is cut off.
    func testMarkdownLargeText() async throws {
        textSize = "UICTContentSizeCategoryAccessibilityL"
        try await grantAccess()
        try await startRunner()
        launch()
        openProject("Todolino")
        openAssistant()
        ask("Zeig mir die Woche als Markdown")
        XCTAssertTrue(element("assistant.answer").waitForExistence(timeout: 60), "the runner answers")
        app.swipeDown()   // away with the keyboard
        let table = element("markdown.table")
        let head = app.staticTexts["Karte"]
        func drag(from: CGPoint, by: CGVector) {
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: from.x, dy: from.y))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(by), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        // In small steps until the head of the table stands in the upper half: a swipe jumps past it at this text size.
        let middle = app.frame.midY
        for _ in 0..<30 {
            let y = table.exists ? table.frame.minY : 0
            if y > middle - 170, y < middle { break }
            drag(from: CGPoint(x: app.frame.midX, y: middle), by: CGVector(dx: 0, dy: y < middle ? 120 : -120))
        }
        XCTAssertTrue(head.isHittable && head.frame.maxY < element("assistant.field").frame.minY, "the table starts with its first column")
        shot("markdown-4-gross-tabelle", "Sehr große Schrift: die Tabelle bleibt lesbar, rechts geht sie weiter (seitlich wischen).")
        let last = app.staticTexts["Nächster Schritt"]
        func lastIsShown() -> Bool { last.exists && last.frame.maxX <= app.frame.maxX }
        for _ in 0..<5 where !lastIsShown() { drag(from: CGPoint(x: app.frame.maxX - 60, y: head.frame.midY), by: CGVector(dx: -260, dy: 0)) }
        XCTAssertTrue(lastIsShown(), "the last column can be reached")
        shot("markdown-5-gross-tabelle-rechts", "Sehr große Schrift, nach dem Wischen: die letzte Spalte „Nächster Schritt“.")
    }

    /// The same way with the real `claude` CLI (`TODO_UITEST_CLAUDE=~/.local/bin/claude TODO_UITEST_REAL_CLAUDE=1`).
    func testRealAnswer() async throws {
        guard ProcessInfo.processInfo.environment["TODO_UITEST_REAL_CLAUDE"] == "1" else { throw XCTSkip("real claude only on request") }
        try await grantAccess()
        try await startRunner()
        launch()
        openProject("Todolino")
        openAssistant()
        XCTAssertTrue(element("assistant.empty").waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Welche Karten sind in diesem Projekt offen? Antworte in höchstens drei kurzen Zeilen.")
        shot("echt-1-frage", "Echter Ablauf, Schritt 1: die Frage im Projekt Todolino.")
        app.buttons["assistant.send"].tap()
        XCTAssertTrue(element("assistant.working").waitForExistence(timeout: 20))
        shot("echt-2-arbeitet", "Echter Ablauf, Schritt 2: der Runner hat die Frage abgeholt.")
        XCTAssertTrue(element("assistant.answer").waitForExistence(timeout: 180), "claude answers through the runner")
        shot("echt-3-antwort", "Echter Ablauf, Schritt 3: die Antwort von Claude über den Runner, mit Quellen.")
    }

    // MARK: App

    private var field: XCUIElement { app.descendants(matching: .any).matching(identifier: "assistant.field").firstMatch }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func launch(token override: String? = nil, extra: [String: String] = [:]) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = override ?? token
        for (key, value) in extra { app.launchEnvironment[key] = value }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
    }

    func testCardSuggestionsLight() async throws { try await cardSuggestions("hell") }
    func testCardSuggestionsDark() async throws { try await cardSuggestions("dunkel") }

    /// Card 67DE135B: `#` in the assistant field offers cards; the picked one arrives in the message as a reference.
    private func cardSuggestions(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        launch()
        openProject("Todolino")
        openAssistant()
        XCTAssertTrue(element("assistant.empty").waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Wie weit ist #")
        let title = "Akzentfarbe je Nutzer"
        // By identifier: the card list behind the sheet has a button with the same title.
        let pick = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chat.pick.card.' AND label == %@", title)).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 15), "# offers the cards of the project")
        XCTAssertTrue(app.staticTexts["Karte wählen"].exists, "the list says what it offers")
        let compact = element("chat.suggestions")
        XCTAssertLessThan(compact.frame.height, 190, "few cards give a short list, not a full-height box")
        shot("karten-1-liste", "Assistent: nach „#“ stehen die Karten des Projekts über dem Eingabefeld.")
        pick.tap()
        let shown = (field.value as? String) ?? ""
        XCTAssertEqual(shown.trimmingCharacters(in: .whitespaces), "Wie weit ist #\(title)", "the field shows the title only")
        XCTAssertFalse(shown.contains("task:"), "no card id in the field")
        XCTAssertTrue(pick.waitForNonExistence(timeout: 5), "the list closes after the pick")
        shot("karten-2-gewaehlt", "Karte gewählt: im Feld steht nur der Kartentitel mit #, keine Kennung.")
        app.buttons["assistant.send"].tap()
        let chip = app.buttons["chat.ref.card"].firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 20), "the sent message shows the reference")
        XCTAssertEqual(chip.label, title)
        shot("karten-3-gesendet", "Gesendet: die gewählte Karte steht als Verweis mit # in deiner Nachricht.")
    }

    func testPunctuationAndSameTitlesLight() async throws { try await punctuation("hell") }
    func testPunctuationAndSameTitlesDark() async throws { try await punctuation("dunkel") }

    /// Card 67DE135B: a "?" right behind the picked title keeps the reference; two cards with one title stay apart.
    private func punctuation(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        let project = try await array("/v1/projects", token: token).first { ($0["name"] as? String) == "Todolino" }
        let projectID = try XCTUnwrap(project?["id"] as? String)
        var ids: [String] = []
        for _ in 1...2 {
            let task = try await call(server, "POST", "/v1/tasks", body: ["projectID": projectID, "title": "Doppelkarte"], token: token)
            ids.append(try XCTUnwrap(task["id"] as? String))
        }
        launch()
        openProject("Todolino")
        openAssistant()
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Stand von #Doppelkarte")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chat.pick.card.' AND label == 'Doppelkarte'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(rows.count, 2, "both cards with the same title are offered")
        let firstID = rows.element(boundBy: 0).identifier
        rows.element(boundBy: 0).tap()
        field.typeText("und #Doppel")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        let other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chat.pick.card.' AND identifier != %@ AND label == 'Doppelkarte'", firstID)).firstMatch
        XCTAssertTrue(other.exists, "the other card with this title is offered")
        other.tap()
        XCTAssertTrue(((field.value as? String) ?? "").contains("#Doppelkarte (2)"), "the second one is told apart in the field")
        field.typeText(XCUIKeyboardKey.delete.rawValue + "?")  // the pick adds a blank; remove it
        let shown = (field.value as? String) ?? ""
        XCTAssertFalse(shown.contains("task:"), "no card id in the field")
        XCTAssertTrue(shown.hasSuffix("?"), "the question mark sits right behind the title")
        shot("karten-7-fragezeichen", "Zwei Karten mit gleichem Titel gewählt, direkt dahinter ein Fragezeichen.")
        app.buttons["assistant.send"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "chat.ref.card").firstMatch.waitForExistence(timeout: 20))
        let chips = app.buttons.matching(NSPredicate(format: "identifier == 'chat.ref.card' AND label == 'Doppelkarte'"))
        XCTAssertEqual(chips.count, 2, "both references arrive, also with the question mark")
        shot("karten-8-fragezeichen-gesendet", "Gesendet: beide Karten stehen als Verweis in der Nachricht, auch die vor dem Fragezeichen.")
        let conversations = try await array("/v1/assistant/conversations", token: token)
        let id = try XCTUnwrap(conversations.first?["id"] as? String)
        let detail = try await call(server, "GET", "/v1/assistant/conversations/\(id)", token: token)
        let sent = json(["messages": detail["messages"] ?? []])
        for taskID in ids { XCTAssertTrue(sent.lowercased().contains(taskID.lowercased()), "the message points at both cards: \(taskID) in \(sent.prefix(600))") }
        XCTAssertTrue(sent.contains(")?"), "the question mark follows the second reference directly")
    }

    func testManyCardsAndNoMatchLight() async throws { try await manyCards("hell") }
    func testManyCardsAndNoMatchDark() async throws { try await manyCards("dunkel") }

    /// Card 67DE135B: a list of eight cards scrolls above the keyboard and leaves the field in reach; no match says so.
    private func manyCards(_ look: String) async throws {
        self.look = look
        try await grantAccess()
        let project = try await array("/v1/projects", token: token).first { ($0["name"] as? String) == "Todolino" }
        let projectID = try XCTUnwrap(project?["id"] as? String)
        for n in 1...9 { try await call(server, "POST", "/v1/tasks", body: ["projectID": projectID, "title": "Testkarte \(n)"], token: token) }
        launch()
        openProject("Todolino")
        openAssistant()
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Frage zu #Testkarte")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chat.pick.card.'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(rows.count, 8, "at most eight cards are offered")
        let list = element("chat.suggestions")
        XCTAssertLessThan(list.frame.height, 8 * 44, "the list is capped and scrolls")
        XCTAssertLessThan(list.frame.maxY, field.frame.minY + 1, "the list sits above the field")
        XCTAssertTrue(field.isHittable, "the field stays in reach")
        shot("karten-4-viele", "Acht Vorschläge: die Liste scrollt über der Tastatur, das Feld bleibt erreichbar.")
        let last = rows.element(boundBy: 7)
        for _ in 0..<4 where !(last.isHittable && last.frame.maxY <= list.frame.maxY) { list.swipeUp() }
        XCTAssertTrue(last.isHittable && last.frame.maxY <= list.frame.maxY, "the last card can be reached")
        shot("karten-5-ende", "Liste ganz nach unten gescrollt: auch die letzte Karte ist erreichbar.")
        field.typeText(" zzz")
        let none = element("chat.pick.none")
        XCTAssertTrue(none.waitForExistence(timeout: 10), "no match is said")
        XCTAssertTrue(app.staticTexts["Keine passende Karte"].exists)
        XCTAssertEqual(rows.count, 0)
        shot("karten-6-kein-treffer", "Nichts passt: „Keine passende Karte“ statt einer verschwundenen Liste.")
    }

    private func openProject(_ name: String) {
        if !pad {
            XCTAssertTrue(app.tabBars.buttons["Projekte"].waitForExistence(timeout: 30), "app is signed in")
            app.tabBars.buttons["Projekte"].tap()
        }
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 90), "project \(name) is listed")
        if pad { _ = app.staticTexts["Meine Projekte"].waitForExistence(timeout: 10) }
        // At large text sizes the row can lie under the call bar, where a tap goes to the bar.
        let bar = element("phone.entry")
        for _ in 0..<4 where !pad && bar.exists && rows.firstMatch.frame.maxY > bar.frame.minY { app.swipeUp(velocity: .slow) }
        (pad ? rows.element(boundBy: max(rows.count - 1, 0)) : rows.firstMatch).tap()
        XCTAssertTrue(app.buttons["project.tab.chat"].waitForExistence(timeout: 20))
    }

    private func openAssistant() {
        let button = app.buttons["assistant.open"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "the button „Assistent“ is in the bar")
        button.tap()
    }

    private func closeAssistant() {
        if pad { app.buttons["assistant.open"].firstMatch.tap() } else { app.buttons["assistant.done"].tap() }
    }

    private func ask(_ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        // A slow Mac reports no keyboard focus while the keyboard is still coming up.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 30) { field.tap() }
        field.typeText(text)
        app.buttons["assistant.send"].tap()
    }

    private func waitForCount(_ query: XCUIElementQuery, atLeast count: Int) -> Bool {
        let end = Date().addingTimeInterval(30)
        while Date() < end {
            if query.count >= count { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    // MARK: Backend

    @discardableResult
    private func call(_ base: String, _ method: String, _ path: String, body: [String: Any]? = nil, token: String? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: base + path)!)
        request.httpMethod = method
        request.timeoutInterval = 90
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertLessThan(status, 300, "\(method) \(path): \(status) \(String(decoding: data, as: UTF8.self))")
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private func reopen(_ title: String) async throws {
        let cards = try await array("/v1/tasks", token: token)
        let card = try XCTUnwrap(cards.first { $0["title"] as? String == title })
        let id = try XCTUnwrap(card["id"] as? String)
        try await call(server, "PATCH", "/v1/tasks/\(id)",
                       body: ["version": try XCTUnwrap(card["version"] as? Int), "status": "open"], token: token)
    }

    private func grantAccess() async throws {
        let me = try await call(server, "GET", "/v1/me", token: token)
        let id = me["id"] as? String ?? (me["user"] as? [String: Any])?["id"] as? String ?? ""
        try await call(server, "PUT", "/v1/admin/assistant-access/accounts/\(id)", token: token)
    }

    /// A paired device that beats like an old runner: voice only. Returns its id.
    private func pairVoiceOnlyDevice(_ label: String) async throws -> String {
        let pairing = try await call(server, "POST", "/v1/agents/devices", body: ["label": label], token: token)
        let paired = try await call(server, "POST", "/v1/runner/pair", body: ["code": pairing["code"] as? String ?? ""])
        try await call(server, "POST", "/v1/runner/voice/heartbeat", body: ["capabilities": ["sprache"]], token: paired["token"] as? String ?? "")
        return paired["deviceID"] as? String ?? ""
    }

    private func startRunner() async throws {
        let pairing = try await call(server, "POST", "/v1/agents/devices", body: ["label": "UI-Test-Runner"], token: token)
        let code = pairing["code"] as? String ?? ""
        let url = server.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? server
        try await call(control, "GET", "/start?server=\(url)&code=\(code)")
        try await wait(seconds: 60, "runner online") { try await self.call(self.server, "GET", "/v1/assistant/status", token: self.token)["runner"] as? String == "online" }
    }

    private func waitForRunnerOffline() async throws {
        try await wait(seconds: 150, "runner offline") { try await self.call(self.server, "GET", "/v1/assistant/status", token: self.token)["runner"] as? String == "offline" }
    }

    private func wait(seconds: Double, _ what: String, _ condition: () async throws -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if try await condition() { return }
            try await Task.sleep(for: .seconds(2))
        }
        XCTFail("timeout: \(what)")
    }

    private func ask(api text: String, token: String) async throws -> String {
        let sent = try await call(server, "POST", "/v1/assistant/messages", body: ["text": text, "clientUUID": UUID().uuidString], token: token)
        return sent["conversationID"] as? String ?? ""
    }

    private func json(_ object: [String: Any]) -> String {
        String(decoding: (try? JSONSerialization.data(withJSONObject: object)) ?? Data(), as: UTF8.self)
    }

    // MARK: Pictures

    private func shot(_ name: String, _ caption: String) {
        let full = "assistent-\(pad ? "ipad" : "iphone")-\(look)-\(name)"
        Thread.sleep(forTimeInterval: 1)
        let screen = XCUIScreen.main.screenshot().image
        let width = screen.size.width
        let text = NSAttributedString(string: "\(pad ? "iPad" : "iPhone") · \(look) · Hier prüfen: \(caption)",
                                      attributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: UIColor.black])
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
