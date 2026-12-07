import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card 10a: the states of the chat conversation (empty, loading, load error, not sent, no connection, read-only roles,
/// sent hint, open question) drawn by the real `ChatConversationView` in a window that is never shown, light and dark.
/// With `TODO_TOUR_OUT=<dir>` the pictures are written there, each with a line "Hier prüfen: …"; they are attached either way.
@MainActor
final class ChatStatesMacTests: XCTestCase {
    private let project = UUID(), card = UUID(), me = UUID(), bob = UUID()
    private let size = NSSize(width: 640, height: 640)

    private func app() throws -> AppModel {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = ""
        app.user = try JSONDecoder().decode(User.self, from: Data(#"{"id":"\#(me)","displayName":"Alice","isAdmin":false}"#.utf8))
        return app
    }

    private func thread(card isCard: Bool, canWrite: Bool, questions: Int = 0) -> ChatThread {
        ChatThread(key: isCard ? ChatThread.cardKey(card) : ChatThread.projectKey, kind: isCard ? .card : .project, taskID: isCard ? card : nil,
                   title: isCard ? "Chat sichtbar machen" : "Todolino", lastMessage: nil, unread: 0, openQuestions: questions,
                   openQuestionForMe: questions > 0, canWrite: canWrite)
    }

    private func chat(role: ShareRole, _ t: ChatThread) -> ProjectChatModel {
        let m = ProjectChatModel(projectID: project)
        m.threads = ChatThreads(projectID: project, role: role, canWriteProjectChat: role >= .edit, canWriteCards: role >= .comment, unreadTotal: 0, notifyProjectChat: false, threads: [t])
        m.loaded = true
        return m
    }

    private func message(_ from: UUID, _ name: String, _ body: String, minutesAgo: Int) -> ChatMessage {
        ChatMessage(id: UUID(), authorID: from, authorName: name, isAgent: false, agentName: nil, body: body, createdAt: Date().addingTimeInterval(TimeInterval(-60 * minutesAgo)))
    }

    private func question() throws -> Question {
        let json = #"{"id":"\#(UUID())","taskID":"\#(card)","askedByType":"Run","askedByLabel":"Claude","prompt":"Soll der Chat auch auf dem Mac im Reiter liegen?","options":["Ja","Nein"],"blocking":false,"state":"open","version":1}"#
        return try JSONDecoder().decode(Question.self, from: Data(json.utf8))
    }

    private func convo(_ t: ChatThread, loaded: Bool = true, failed: Bool = false, messages: [ChatMessage] = [], outbox: [ChatOutgoing] = [], questions: [Question] = [], sent: Date? = nil, offline: Bool = false) -> ChatConversationModel {
        let m = ChatConversationModel(projectID: project, key: t.key)
        m.loaded = loaded; m.loadFailed = failed; m.messages = messages; m.outbox = outbox; m.questions = questions; m.lastSent = sent; m.offline = offline
        return m
    }

    func testStatesLight() async throws { try await run(dark: false) }
    func testStatesDark() async throws { try await run(dark: true) }

    private func run(dark: Bool) async throws {
        let app = try app()
        let proj = thread(card: false, canWrite: true), projRead = thread(card: false, canWrite: false), projComment = thread(card: false, canWrite: false)
        let cardW = thread(card: true, canWrite: true, questions: 1), cardR = thread(card: true, canWrite: false, questions: 1)
        let token = ChatRefs.cardToken(title: "Akzentfarbe je Nutzer", id: UUID())
        let talk = [message(bob, "Bob (Testkonto)", "Kann ich die neuen Farben schon sehen? Siehe \(token).", minutesAgo: 90),
                    message(me, "Alice", "Ja, ist auf \(token) beschrieben.", minutesAgo: 20)]

        try await shot(app, dark, "1-leer", "Leerer Projekt-Chat: ein Satz, der sagt, was hier passiert, und das Feld zum Schreiben.", chat(role: .edit, proj), proj, convo(proj))
        try await shot(app, dark, "2-laden", "Nachrichten werden geladen: Ladeanzeige statt leerer Fläche.", chat(role: .edit, proj), proj, convo(proj, loaded: false))
        try await shot(app, dark, "3-ladefehler", "Laden fehlgeschlagen: Meldung und „Erneut versuchen“.", chat(role: .edit, proj), proj, convo(proj, loaded: false, failed: true))
        try await shot(app, dark, "4-keine-verbindung", "Keine Verbindung: Hinweis oben, die Nachricht steht mit „Wartet auf Verbindung · wird von selbst gesendet“ da.", chat(role: .edit, proj), proj,
                       convo(proj, messages: talk, outbox: [ChatOutgoing(id: UUID(), text: "Ich schaue morgen drauf.", state: .failed)], offline: true))
        try await shot(app, dark, "10-kein-netz-lesen", "Kein Netz beim Lesen: Hinweis „Keine Verbindung …“ oben, die Nachrichten bleiben stehen, das Feld bleibt zum Weiterschreiben da.", chat(role: .edit, proj), proj,
                       convo(proj, messages: talk, offline: true))
        try await shot(app, dark, "5-nicht-gesendet", "Nicht gesendet: der Grund steht da, dazu „Erneut senden“ und „Verwerfen“.", chat(role: .edit, proj), proj,
                       convo(proj, messages: talk, outbox: [ChatOutgoing(id: UUID(), text: "Ich schaue morgen drauf.", state: .rejected(String(localized: "chat.rejected.forbidden")))]))
        try await shot(app, dark, "6-lesen-projekt", "Rolle Lesen im Projekt-Chat: nur mitlesen, kein Feld; der Satz sagt, was fehlt, der Knopf „Rolle ‚Bearbeiten‘ anfragen“ ist der Weg dahin.", chat(role: .read, projRead), projRead, convo(projRead, messages: talk))
        try await shot(app, dark, "7-kommentieren-projekt", "Rolle Kommentieren im Projekt-Chat: mitlesen; der Satz verweist auf die Gespräche an Karten, dazu „Rolle ‚Bearbeiten‘ anfragen“.", chat(role: .comment, projComment), projComment, convo(projComment, messages: talk))
        try await shot(app, dark, "8-lesen-karte", "Rolle Lesen am Kartengespräch: die Rückfrage „wartet auf eine Entscheidung“ (nicht auf deine) und nennt, wer antworten kann; darunter „Du kannst hier mitlesen …“ und „Rolle ‚Kommentieren‘ anfragen“.", chat(role: .read, cardR), cardR,
                       convo(cardR, messages: talk, questions: [try question()]))
        let asked = chat(role: .read, cardR); asked.roleAsked = .comment
        try await shot(app, dark, "11-angefragt", "Nach „Rolle ‚Kommentieren‘ anfragen“: „Angefragt: Rolle ‚Kommentieren‘. Die Verwaltung des Projekts sieht deine Anfrage.“ statt des Knopfes.", asked, cardR,
                       convo(cardR, messages: talk, questions: [try question()]))
        let already = chat(role: .read, cardR); already.roleAlreadyThere = true
        try await shot(app, dark, "12-rolle-schon-da", "Antwort 409 „Rolle schon da“: kein roter „konnte nicht gesendet werden“, sondern „Diese Rolle hast du schon. Die Ansicht wird aktualisiert.“ (danach lädt die Liste neu und das Feld erscheint).", already, cardR,
                       convo(cardR, messages: talk, questions: [try question()]))
        try await shot(app, dark, "9-mac-kartengespraech", "Mac, Kartengespräch: Rückfrage von „Claude (Agent)“ mit „An der Karte beantworten“, Verweise als Chips, nach dem Senden „Gesendet HH:MM · Der Agent liest das …“.", chat(role: .edit, cardW), cardW,
                       convo(cardW, messages: talk, questions: [try question()], sent: Date().addingTimeInterval(-30)))
    }

    private func shot(_ app: AppModel, _ dark: Bool, _ name: String, _ check: String, _ chat: ProjectChatModel, _ thread: ChatThread, _ model: ChatConversationModel) async throws {
        let look = dark ? "dunkel" : "hell"
        let view = VStack(spacing: 0) {
            Text(verbatim: "Hier prüfen: \(check)").font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Color(red: 1, green: 0.93, blue: 0.55))
            ChatConversationView(chat: chat, thread: thread, showBack: false, model: model).background(Color.canvas)
        }
        .environment(app).environment(TaskMeta()).tint(.brand)
        .environment(\.colorScheme, dark ? .dark : .light)
        .frame(width: size.width, height: size.height)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(900))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), "no picture")
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let full = "chat-zustand-\(look)-\(name)"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = full; attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: "\(out)/\(full).png"))
        }
        XCTAssertGreaterThan(rep.pixelsWide, 100)
    }
}
