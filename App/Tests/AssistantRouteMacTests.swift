import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// The assistant column and the route picker on the Mac, rendered offscreen with sample data (card 152C59C9).
/// With `TODO_TOUR_OUT=<dir>` the pictures are written there; they are attached either way.
@MainActor
final class AssistantRouteMacTests: XCTestCase {
    func testTheNoRightTextSpeaksToTheReader() {
        let block = AssistantAPIBlock.noAccountRight
        XCTAssertNotEqual(String(localized: block.explanation(isAdmin: true)), String(localized: block.explanation(isAdmin: false)))
    }

    /// The server answers late (here: never). The question sent in between takes the tapped way, not the old one.
    func testAQuestionSentBeforeTheChoiceIsStoredTakesTheTappedWay() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SilentAppProtocol.self]
        let app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://slow.invalid"
        app.assistant.status = AssistantStatus(available: true, paired: true, route: .runner)
        let arrived = expectation(description: "the choice is on the way")
        arrived.assertForOverFulfill = false
        SilentAppProtocol.started = { arrived.fulfill() }
        defer { SilentAppProtocol.started = nil }
        let storing = Task { await app.assistant.choose(.api, app) }
        await fulfillment(of: [arrived], timeout: 5)
        app.assistant.send("Schaffen wir Freitag?", context: app.assistantViewContext, app)
        for _ in 0..<100 where app.assistant.outgoing == nil { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(app.assistant.outgoing?.ask.route, .api)
        storing.cancel()
    }

    func testPictures() async throws {
        for dark in [false, true] {
            for (state, check) in [
                ("answers", "Jede Antwort nennt ihren Weg (API oder Runner)."),
                ("blocked", "Grund am Feld, Knopf zur Freigabe, Zeile darunter verspricht nichts."),
                ("limit", "Datum, „Auf Runner wechseln“ und „Limit ändern“."),
                ("noRight", "Wer freigibt und „Konto freigeben“."),
                ("writing", "Die Frage an die API wird gerade beantwortet."),
                ("failed", "Die API hat nicht geantwortet: noch einmal oder Runner."),
                ("loading", "Das Gespräch wird geladen."),
                ("loadFailed", "Laden gescheitert, mit neuem Versuch."),
                ("empty", "Leeres Gespräch mit Vorschlägen.")
            ] {
                try await shot(AssistantSampleScreen(state: state), dark, state, check, width: 900)
            }
            let status = AssistantStatus(available: true, runner: "offline", paired: true, route: .runner)
            var withBudget = status
            withBudget.budget = AssistantBudget(spentUSD: 12, limitUSD: 200)
            try await shot(AssistantRouteMenu(status: withBudget) { _ in }, dark, "picker",
                           "Zwei Wege mit je einem Satz, Verbrauch bei der API, Grund beim Runner.", width: 360, height: 320)
        }
    }

    private func shot(_ content: some View, _ dark: Bool, _ name: String, _ check: String,
                      width: CGFloat, height: CGFloat = 640) async throws {
        let view = VStack(spacing: 0) {
            Text(verbatim: "Mac · Hier prüfen: \(check)").font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Color(red: 1, green: 0.93, blue: 0.55))
            content
        }
        .environment(TaskMeta()).tint(.brand)
        .environment(\.colorScheme, dark ? .dark : .light)
        .environment(\.locale, Locale(identifier: "de_DE"))
        .background(Color.canvas)
        .frame(width: width, height: height)
        let size = NSSize(width: width, height: height)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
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
        let full = "assistant-route-mac-\(name)-\(dark ? "dark" : "light")"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = full; attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: "\(out)/\(full).png"))
        }
        XCTAssertGreaterThan(rep.pixelsWide, 100)
    }
}
