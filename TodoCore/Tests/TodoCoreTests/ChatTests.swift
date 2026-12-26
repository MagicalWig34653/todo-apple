import XCTest
@testable import TodoCore

/// Reiter „Chat“ im Projekt (Baukarte 10a, Vertrag `contracts/chat.yaml` der PWA, Konzept §10): Gesprächsliste, „n neu“,
/// Verweise `#[Titel](task:id)` und `@[Name](user:id)`, Rollen. Dieselben Regeln wie `web/src/lib/chat.ts` und `chatRefs.ts`.
final class ChatTests: XCTestCase {
    private let taskID = "6F1D9B7A-1111-4222-8333-444455556666"
    private let userID = "0A0B0C0D-1111-4222-8333-444455556666"

    // MARK: Server format

    func testThreadsDecodeFromTheContract() throws {
        let json = """
        {"projectID":"6F1D9B7A-1111-4222-8333-444455556666","role":"comment","canWriteProjectChat":false,"canWriteCards":true,
         "unreadTotal":2,"notifyProjectChat":false,"threads":[
          {"key":"project","kind":"project","title":"Todolino","unread":0,"openQuestions":0,"openQuestionForMe":false,"canWrite":false,
           "lastMessage":{"authorName":"Vaty","authorKind":"person","body":"Kann ich die neuen Farben schon sehen?","createdAt":"2026-12-05T10:00:00Z"}},
          {"key":"task:6F1D9B7A-1111-4222-8333-444455556666","kind":"card","taskID":"6F1D9B7A-1111-4222-8333-444455556666","title":"Chat sichtbar machen",
           "unread":2,"openQuestions":1,"openQuestionForMe":true,"canWrite":true,"lastMessage":null}]}
        """
        let value = try APIClient.decoder.decode(ChatThreads.self, from: Data(json.utf8))
        XCTAssertEqual(value.role, .comment)
        XCTAssertFalse(value.canWriteProjectChat)
        XCTAssertEqual(value.unreadTotal, 2)
        XCTAssertEqual(value.threads.count, 2)
        XCTAssertEqual(value.threads[0].lastMessage?.authorName, "Vaty")
        XCTAssertNotNil(value.threads[0].lastMessage?.createdAt)
        XCTAssertEqual(value.threads[1].taskID, UUID(uuidString: taskID))
        XCTAssertNil(value.threads[1].lastMessage)
        XCTAssertTrue(value.threads[1].openQuestionForMe)
    }

    func testUnreadAnswerDecodes() throws {
        let json = """
        {"total":3,"projects":[{"projectID":"\(taskID)","unread":3}],"forYou":[
          {"projectID":"\(taskID)","projectName":"Todolino","key":"project","title":"Todolino","unread":1,"reason":"mention"}]}
        """
        let value = try APIClient.decoder.decode(ChatUnread.self, from: Data(json.utf8))
        XCTAssertEqual(value.total, 3)
        XCTAssertEqual(value.forYou.first?.reason, .mention)
        XCTAssertEqual(value.unread(forProject: UUID(uuidString: taskID)!), 3)
        XCTAssertEqual(value.unread(forProject: UUID()), 0)
    }

    // MARK: Words on the screen

    func testNewLabel() {
        XCTAssertEqual(ChatWording.newLabel(2), "2 neu")
        XCTAssertNil(ChatWording.newLabel(0))
    }

    func testQuestionLabel() {
        XCTAssertNil(ChatWording.questionLabel(0))
        XCTAssertEqual(ChatWording.questionLabel(1), "1 Rückfrage offen")
        XCTAssertEqual(ChatWording.questionLabel(3), "3 Rückfragen offen")
    }

    func testLastLineNamesWhoSpoke() {
        func preview(_ name: String?, _ kind: String?, _ body: String) -> ChatMessagePreview {
            ChatMessagePreview(authorName: name, authorKind: kind, body: body, createdAt: Date())
        }
        XCTAssertEqual(ChatWording.lastLine(preview("Vaty", "person", "Danke, passt.")), "Vaty: Danke, passt.")
        XCTAssertEqual(ChatWording.lastLine(preview("Claude", "agent", "Die Mockups sind fertig.")), "Claude (Agent): Die Mockups sind fertig.")
        XCTAssertEqual(ChatWording.lastLine(preview(nil, "agent", "Fertig.")), "Agent: Fertig.")
        XCTAssertEqual(ChatWording.lastLine(preview(nil, "person", "Hallo")), "Jemand: Hallo")
        // The row shows references as `#Titel`, never as tokens or ids.
        XCTAssertEqual(ChatWording.lastLine(preview("Lino", "person", "Siehe #[Deploy](task:\(taskID))")), "Lino: Siehe #Deploy")
        XCTAssertNil(ChatWording.lastLine(nil))
    }

    // MARK: List and roles

    private func thread(_ key: String, unread: Int = 0, canWrite: Bool = true) -> ChatThread {
        ChatThread(key: key, kind: key == "project" ? .project : .card, taskID: nil, title: key, lastMessage: nil, unread: unread,
                   openQuestions: 0, openQuestionForMe: false, canWrite: canWrite)
    }

    func testUnreadFilterKeepsTheProjectChat() {
        let all = [thread("project"), thread("task:a", unread: 2), thread("task:b")]
        XCTAssertEqual(ChatThreadFilter.all.apply(all).map(\.key), ["project", "task:a", "task:b"])
        XCTAssertEqual(ChatThreadFilter.unread.apply(all).map(\.key), ["project", "task:a"])
    }

    func testComposerHintByRole() {
        // Project chat: writing starts at "edit"; commenters and readers only read along (ADR 0050).
        XCTAssertNil(ChatWording.readOnlyHint(role: .edit, thread: thread("project")))
        XCTAssertNil(ChatWording.readOnlyHint(role: .manage, thread: thread("project")))
        XCTAssertEqual(ChatWording.readOnlyHint(role: .comment, thread: thread("project", canWrite: false)),
                       "Im Projekt-Chat liest du mit. Hier schreibt, wer die Rolle ‚Bearbeiten‘ hat. In den Gesprächen an Karten kannst du weiterschreiben.")
        XCTAssertEqual(ChatWording.readOnlyHint(role: .read, thread: thread("project", canWrite: false)),
                       "Du kannst hier mitlesen. Zum Schreiben brauchst du die Rolle ‚Bearbeiten‘.")
        XCTAssertEqual(ChatWording.readOnlyHint(role: .read, thread: thread("task:a", canWrite: false)),
                       "Du kannst hier mitlesen. Zum Schreiben an Karten brauchst du die Rolle ‚Kommentieren‘.")
        XCTAssertNil(ChatWording.readOnlyHint(role: .comment, thread: thread("task:a")))
    }

    func testThreadKeyHelpers() {
        XCTAssertEqual(ChatThread.cardKey(UUID(uuidString: taskID)!), "task:\(taskID)")
        XCTAssertEqual(thread("task:\(taskID)").taskIDFromKey, UUID(uuidString: taskID))
        XCTAssertNil(thread("project").taskIDFromKey)
    }

    // MARK: Messages of both kinds in one list

    func testMessagesAreMergedByAuthorKind() {
        let me = UUID(), other = UUID()
        let a = ChatMessage(id: UUID(), authorID: me, authorName: "Lino", isAgent: false, agentName: nil, body: "x", createdAt: Date())
        let b = ChatMessage(id: UUID(), authorID: me, authorName: "Lino", isAgent: true, agentName: "Claude", body: "y", createdAt: Date())
        let c = ChatMessage(id: UUID(), authorID: other, authorName: "Vaty", isAgent: false, agentName: nil, body: "z", createdAt: Date())
        XCTAssertEqual(a.sender(me: me), .me)
        XCTAssertEqual(b.sender(me: me), .agent("Claude"), "an agent writing with the person's token is still the agent")
        XCTAssertEqual(c.sender(me: me), .person("Vaty"))
    }

    /// An upload of a card is a message too: the chat keeps its files and the file name (shown when the file is gone).
    func testUploadEntryKeepsItsFiles() throws {
        let json = """
        [{"id":"\(UUID())","taskID":"\(taskID)","authorID":"\(userID)","body":"entwurf.png","version":1,"kind":"attachment",
          "attachments":[{"id":"\(UUID())","filename":"entwurf.png","mediaType":"image/png","size":2048}]},
         {"id":"\(UUID())","taskID":"\(taskID)","authorID":"\(userID)","body":"weg.pdf","version":1,"kind":"attachment"},
         {"id":"\(UUID())","taskID":"\(taskID)","authorID":"\(userID)","body":"Hallo","version":1}]
        """
        let messages = try JSONDecoder().decode([Comment].self, from: Data(json.utf8)).map(ChatMessage.init)
        XCTAssertEqual(messages.map(\.body), ["entwurf.png", "weg.pdf", "Hallo"])
        XCTAssertEqual(messages[0].files?.map(\.filename), ["entwurf.png"])
        XCTAssertEqual(messages[1].files, [], "deleted file: still an upload entry")
        XCTAssertNil(messages[2].files)
    }

    // MARK: Verweise

    func testHasReferences() {
        XCTAssertTrue(ChatRefs.hasReferences("Siehe #[Deploy](task:\(taskID))."))
        XCTAssertTrue(ChatRefs.hasReferences("@[Vaty](user:\(userID))"))
        XCTAssertFalse(ChatRefs.hasReferences("# Überschrift, #[x](task:kurz), [Link](https://example.com)"))
        XCTAssertFalse(ChatRefs.hasReferences(""))
    }

    func testParseCardAndUserTokens() {
        let body = "Zu #[Akzentfarbe je Nutzer](task:\(taskID)) fragt @[Vaty](user:\(userID)) nach."
        XCTAssertEqual(ChatRefs.parse(body), [
            .text("Zu "), .card(title: "Akzentfarbe je Nutzer", id: taskID), .text(" fragt "), .user(name: "Vaty", id: userID), .text(" nach."),
        ])
    }

    func testWrongMarkOrBrokenTokenStaysText() {
        let swapped = "#[Vaty](user:\(userID))"
        XCTAssertEqual(ChatRefs.parse(swapped), [.text(swapped)], "`#` belongs to cards, `@` to people")
        XCTAssertEqual(ChatRefs.parse("#[](task:\(taskID))"), [.text("#[](task:\(taskID))")])
        XCTAssertEqual(ChatRefs.parse("#[x](task:kurz)"), [.text("#[x](task:kurz)")])
        XCTAssertEqual(ChatRefs.parse(""), [])
    }

    func testPlainTextShowsMarkAndTitle() {
        XCTAssertEqual(ChatRefs.plainText("Zu #[Deploy](task:\(taskID)) @[Vaty](user:\(userID)): ok"), "Zu #Deploy @Vaty: ok")
    }

    func testTokensCleanTheLabel() {
        let id = UUID(uuidString: taskID)!
        XCTAssertEqual(ChatRefs.cardToken(title: "Fix [a]\nb", id: id), "#[Fix a b](task:\(taskID))")
        XCTAssertEqual(ChatRefs.userToken(name: "  ", id: id), "@[Person](user:\(taskID))")
        // What the composer writes can be read back.
        XCTAssertEqual(ChatRefs.parse(ChatRefs.cardToken(title: "Deploy", id: id)), [.card(title: "Deploy", id: taskID)])
    }

    // MARK: Eingabe: # und @

    func testActiveTriggerAtTheEnd() {
        XCTAssertEqual(ChatRefs.activeTrigger(in: "Zu #Akz")?.kind, .card)
        XCTAssertEqual(ChatRefs.activeTrigger(in: "Zu #Akz")?.query, "Akz")
        XCTAssertEqual(ChatRefs.activeTrigger(in: "@Va")?.kind, .user)
        XCTAssertEqual(ChatRefs.activeTrigger(in: "@")?.query, "")
        XCTAssertNil(ChatRefs.activeTrigger(in: "mail@example"), "a mark inside a word is no trigger")
        XCTAssertNil(ChatRefs.activeTrigger(in: "#Karte\nZeile"), "a line break ends the trigger")
        XCTAssertNil(ChatRefs.activeTrigger(in: "kein Zeichen"))
        XCTAssertNil(ChatRefs.activeTrigger(in: "#[x](task:\(taskID))"))
    }

    func testApplyPickReplacesTheTypedPart() {
        let trigger = ChatRefs.activeTrigger(in: "Zu #Akz")!
        let token = ChatRefs.cardToken(title: "Akzentfarbe", id: UUID(uuidString: taskID)!)
        XCTAssertEqual(ChatRefs.applyPick(to: "Zu #Akz", trigger: trigger, token: token), "Zu \(token) ")
    }

    // MARK: A picked reference shows its title in the field and sends the token

    func testPickedReferenceShowsOnlyItsTitleAndSendsTheToken() {
        let token = ChatRefs.cardToken(title: "Akzentfarbe je Nutzer", id: UUID(uuidString: taskID)!)
        let shown = ChatRefs.shown(.card, label: "Akzentfarbe je Nutzer")
        XCTAssertEqual(shown, "#Akzentfarbe je Nutzer")
        let text = ChatRefs.applyPick(to: "Zu #Akz", trigger: ChatRefs.activeTrigger(in: "Zu #Akz")!, token: shown)
        XCTAssertEqual(text, "Zu #Akzentfarbe je Nutzer ")
        XCTAssertNil(ChatRefs.activeTrigger(in: text, picked: [shown]), "a finished pick does not open the list again")
        XCTAssertNil(ChatRefs.activeTrigger(in: text + "und mehr", picked: [shown]))
        XCTAssertEqual(ChatRefs.activeTrigger(in: text + "#Dep", picked: [shown])?.query, "Dep", "a new # after it does")
        XCTAssertEqual(ChatRefs.expand(text + "bitte", picks: [shown: token]), "Zu \(token) bitte")
        XCTAssertEqual(ChatRefs.expand(text.trimmingCharacters(in: .whitespaces), picks: [shown: token]), "Zu \(token)")
    }

    func testPickedTitleWithAMarkInsideStaysOneReference() {
        let shown = ChatRefs.shown(.card, label: "Fix #12")
        let token = ChatRefs.cardToken(title: "Fix #12", id: UUID(uuidString: taskID)!)
        XCTAssertNil(ChatRefs.activeTrigger(in: "\(shown) ", picked: [shown]))
        XCTAssertEqual(ChatRefs.expand("\(shown) ok", picks: [shown: token]), "\(token) ok")
    }

    func testEditedReferenceIsPlainTextAgain() {
        let shown = ChatRefs.shown(.card, label: "Akzentfarbe je Nutzer")
        let token = ChatRefs.cardToken(title: "Akzentfarbe je Nutzer", id: UUID(uuidString: taskID)!)
        XCTAssertEqual(ChatRefs.expand("#Akzentfarbe je", picks: [shown: token]), "#Akzentfarbe je")
        XCTAssertEqual(ChatRefs.expand("x#Akzentfarbe je Nutzer", picks: [shown: token]), "x#Akzentfarbe je Nutzer", "inside a word")
    }

    func testPunctuationNextToAPickedReferenceKeepsIt() {
        let shown = ChatRefs.shown(.card, label: "Akzentfarbe je Nutzer")
        let token = ChatRefs.cardToken(title: "Akzentfarbe je Nutzer", id: UUID(uuidString: taskID)!)
        for (typed, sent) in [("Wie weit ist \(shown)?", "Wie weit ist \(token)?"), ("\(shown).", "\(token)."), ("\(shown), ok", "\(token), ok"),
                              ("(\(shown))", "(\(token))"), ("„\(shown)“", "„\(token)“"), ("\(shown)\nzweite Zeile", "\(token)\nzweite Zeile")] {
            XCTAssertEqual(ChatRefs.expand(typed, picks: [shown: token]), sent)
            XCTAssertNil(ChatRefs.activeTrigger(in: typed, picked: [shown]), "finished: \(typed)")
        }
        XCTAssertEqual(ChatRefs.expand("\(shown)s", picks: [shown: token]), "\(shown)s", "a longer word is not the reference")
        XCTAssertEqual(ChatRefs.expand("\(shown)2", picks: [shown: token]), "\(shown)2")
    }

    func testTwoCardsWithTheSameTitleStayApart() {
        let a = ChatRefs.cardToken(title: "Doppelt", id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
        let b = ChatRefs.cardToken(title: "Doppelt", id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
        let c = ChatRefs.cardToken(title: "Doppelt", id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)
        var picks: [String: String] = [:]
        let first = ChatRefs.uniqueShown(ChatRefs.shown(.card, label: "Doppelt"), token: a, in: picks); picks[first] = a
        XCTAssertEqual(first, "#Doppelt")
        XCTAssertEqual(ChatRefs.uniqueShown("#Doppelt", token: a, in: picks), "#Doppelt", "the same card again keeps its text")
        let second = ChatRefs.uniqueShown("#Doppelt", token: b, in: picks); picks[second] = b
        let third = ChatRefs.uniqueShown("#Doppelt", token: c, in: picks); picks[third] = c
        XCTAssertEqual([second, third], ["#Doppelt (2)", "#Doppelt (3)"])
        XCTAssertEqual(ChatRefs.expand("\(first) und \(second) und \(third)", picks: picks), "\(a) und \(b) und \(c)")
        let back = ChatRefs.collapse("\(a) \(b)")
        XCTAssertEqual(back.text, "#Doppelt #Doppelt (2)")
        XCTAssertEqual(ChatRefs.expand(back.text, picks: back.picks), "\(a) \(b)")
    }

    func testCollapseShowsTokensByTitleAndKeepsThem() {
        let token = ChatRefs.cardToken(title: "Akzentfarbe je Nutzer", id: UUID(uuidString: taskID)!)
        let person = ChatRefs.userToken(name: "Vaty", id: UUID(uuidString: taskID)!)
        let back = ChatRefs.collapse("Zu \(token) und \(person) ok")
        XCTAssertEqual(back.text, "Zu #Akzentfarbe je Nutzer und @Vaty ok")
        XCTAssertEqual(ChatRefs.expand(back.text, picks: back.picks), "Zu \(token) und \(person) ok")
    }

    func testFiltersMatchTitleAndNameCaseInsensitive() {
        struct Card: Equatable { let id: UUID; let title: String }
        let cards = ["Akzentfarbe je Nutzer", "Deploy: Vergleich", "Zeitleiste"].map { Card(id: UUID(), title: $0) }
        XCTAssertEqual(ChatRefs.filterCards(cards, query: "dep", title: \.title).map(\.title), ["Deploy: Vergleich"])
        XCTAssertEqual(ChatRefs.filterCards(cards, query: "", title: \.title, limit: 2).count, 2)
        XCTAssertEqual(ChatRefs.filterCards(cards, query: "  ZEIT ", title: \.title).map(\.title), ["Zeitleiste"])
    }

    // Nachforderung Abnahme f-b258a679: Wortlaut wie PWA (de-chat.ts), Uhrzeit statt Dauer.

    func testAskerNameMarksAgentsAndKeepsPeople() {
        XCTAssertEqual(ChatWording.askerName(type: "Run", label: "Claude", name: nil), "Claude (Agent)")
        XCTAssertEqual(ChatWording.askerName(type: "Integration", label: nil, name: nil), "Agent")
        XCTAssertEqual(ChatWording.askerName(type: "Run", label: "Claude (Agent)", name: nil), "Claude (Agent)")
        XCTAssertEqual(ChatWording.askerName(type: "Person", label: nil, name: "Vaty"), "Vaty")
        XCTAssertEqual(ChatWording.askerName(type: "Person", label: nil, name: nil), "Jemand")
    }

    func testClockShowsTimeToday() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 20, minute: 0))!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 19, minute: 42))!
        let earlier = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 9, minute: 5))!
        XCTAssertEqual(ChatWording.clock(today, now: now, calendar: cal), "19:42")
        XCTAssertEqual(ChatWording.clock(earlier, now: now, calendar: cal), "04.12. 09:05")
    }

    func testSentHintAndQuestionRole() {
        XCTAssertEqual(ChatWording.sentHint(kind: .card, time: "19:42"), "Gesendet 19:42 · Der Agent liest das bei seinem nächsten Schritt.")
        XCTAssertEqual(ChatWording.sentHint(kind: .project, time: "19:42"), "Gesendet 19:42")
        XCTAssertEqual(ChatWording.questionNeedsRole, "Beantworten kann, wer die Rolle ‚Kommentieren‘ hat.")
        XCTAssertEqual(ChatWording.waiting, "Wartet auf Verbindung · wird von selbst gesendet")
        XCTAssertEqual(ChatWording.offline, "Keine Verbindung. Du kannst weiterschreiben. Nachrichten werden gesendet, sobald du wieder online bist.")
    }

    /// The iPhone reads times like the web app (`chatTime` in chat.ts).
    func testWebTimeReadsLikeTheWebApp() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }
        let now = date(6, 20, 0)
        XCTAssertEqual(ChatWording.webTime(date(6, 19, 42), now: now, calendar: cal), "Heute, 19:42")
        XCTAssertEqual(ChatWording.webTime(date(5, 16, 5), now: now, calendar: cal), "Gestern, 16:05")
        XCTAssertEqual(ChatWording.webTime(date(4, 9, 5), now: now, calendar: cal), "Fr., 4.12.")
    }
}
