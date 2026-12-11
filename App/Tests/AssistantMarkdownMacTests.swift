import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card F5347950: a Markdown answer in the assistant column, drawn by the real `AssistantPanel` in a window that is never
/// shown. No server. With `TODO_TOUR_OUT=<dir>` the pictures are written there; they are attached either way.
@MainActor
final class AssistantMarkdownMacTests: XCTestCase {
    private let size = NSSize(width: 440, height: 1040)

    private static let answer = """
    ## Diese Woche
    Drei Dinge sind **in Arbeit**, eines ist *fast fertig*. Prüf zuerst `sichtbar()`.

    **In Arbeit**
    - Mockups fürs Handy zeichnen
      - Farben hell und dunkel
    - Anleitung lesen: [Todolino-Hilfe](https://example.com/hilfe)
    - Offen ist **noch #[Akzentfarbe festlegen](task:11111111-2222-3333-4444-555555555555) für dich**.

    **Nächste Schritte**
    1. Mockups ansehen
    2. Farben freigeben

    | Karte | Stand | Nächster Schritt |
    |---|---|---|
    | Mockups | in Arbeit | Bilder fürs Handy ergänzen |
    | Akzentfarbe | in Prüfung | du entscheidest |

    So fragst du den Runner:

    ```
    todo-runner status
      assistent: bereit
    ```

    > Nur du siehst dieses Gespräch.

    Kein Link: [Skript](javascript:alert(1)) <b>kein HTML</b>
    """

    /// In a line with a card chip every word is its own view; the gap between two words has to look like a space.
    func testWordsBesideACardChipAreSpacedLikeNormalText() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        func width(_ view: some View) -> CGFloat { NSHostingView(rootView: view.fixedSize().environment(app)).fittingSize.width }
        let words = "Offen ist noch in dieser Woche für dich und auch für mich"
        let chip = "#[Akzentfarbe](task:11111111-2222-3333-4444-555555555555)"
        let line = width(ChatRefText(raw: "\(words) \(chip)", markdown: true))
        let normal = width(Text(verbatim: "\(words) x").font(.subheadline)) - width(Text(verbatim: "x").font(.subheadline))
        let gaps = CGFloat(words.split(separator: " ").count)
        XCTAssertEqual((line - width(ChatRefText(raw: chip, markdown: true)) - normal) / gaps, 0, accuracy: 0.5,
                       "extra points per word compared with normal text")
    }

    func testAnswerLight() async throws { try await story(dark: false) }
    func testAnswerDark() async throws { try await story(dark: true) }

    /// The same conversation before the question, while the assistant works and with its answer.
    private func story(dark: Bool) async throws {
        let conversation = UUID()
        func message(_ role: AssistantMessage.Role, _ text: String, _ state: AssistantMessage.State = .answered) -> AssistantMessage {
            AssistantMessage(id: UUID(), conversationID: conversation, role: role, text: text, createdAt: Date(), state: state,
                             waitReason: nil, retryAt: nil, progress: nil, error: nil, sources: nil)
        }
        let earlier = [message(.user, "Ist heute etwas fällig?"), message(.assistant, "Nein, heute ist **nichts** fällig.")]
        try await shot(dark: dark, name: "0-vorher", messages: earlier,
                       caption: "Ausgangslage im Assistenz-Chat, vor der neuen Frage.")
        try await shot(dark: dark, name: "1-arbeitet", messages: earlier + [message(.user, "Was ist diese Woche los?", .answering)],
                       caption: "die Frage ist gestellt, der Assistent arbeitet noch.")
        try await shot(dark: dark, name: "2-antwort",
                       messages: earlier + [message(.user, "Was ist diese Woche los?"), message(.assistant, Self.answer)],
                       caption: "die Antwort ist formatiert (Überschrift, Listen, Karten-Verweis, Tabelle, Code), ohne Sternchen und Striche.")
    }

    private func shot(dark: Bool, name stage: String, messages: [AssistantMessage], caption: String) async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = ""
        app.assistant.status = AssistantStatus(available: true, runner: "online", paired: true)
        app.assistant.messages = messages
        let view = VStack(spacing: 0) {
            Text(verbatim: "Mac · \(dark ? "dunkel" : "hell") · Hier prüfen: \(caption)")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Color(red: 1, green: 0.93, blue: 0.55))
            AssistantPanel(style: .column)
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
        try await Task.sleep(for: .milliseconds(1500))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), "no picture")
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let name = "assistent-mac-\(dark ? "dunkel" : "hell")-markdown-\(stage)"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
        }
        XCTAssertGreaterThan(rep.pixelsWide, 100)
    }
}
