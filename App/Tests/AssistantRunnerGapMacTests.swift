import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card ECBA4F15: the assistant column with a waiting question, drawn by the real `AssistantPanel` in a window that is never
/// shown. Before: no device at all. During: a device that cannot answer. After: the answer, the box is gone. No server.
/// With `TODO_TOUR_OUT=<dir>` the pictures are written there; they are attached either way.
@MainActor
final class AssistantRunnerGapMacTests: XCTestCase {
    private let size = NSSize(width: 420, height: 640)

    func testStatesLight() async throws { try await run(dark: false) }
    func testStatesDark() async throws { try await run(dark: true) }

    private func run(dark: Bool) async throws {
        let conversation = UUID()
        func message(_ role: AssistantMessage.Role, _ text: String, _ state: AssistantMessage.State) -> AssistantMessage {
            AssistantMessage(id: UUID(), conversationID: conversation, role: role, text: text, createdAt: Date(), state: state,
                             waitReason: nil, retryAt: nil, progress: nil, error: nil, sources: nil)
        }
        let waiting = [message(.user, "Was braucht mich heute?", .waiting)]
        try await shot(dark, "1-kein-runner", "Noch kein Gerät gekoppelt: die Frage ist gespeichert und wartet.",
                       AssistantStatus(available: true), waiting)
        var unfit = AssistantStatus(available: true)
        unfit.gap = RunnerGap(name: "Linos MacBook Pro", disabled: false)
        try await shot(dark, "2-runner-kann-nicht", "Gekoppelt, kann den Assistenten nicht: der Kasten nennt das Gerät und was zu tun ist.", unfit, waiting)
        var off = AssistantStatus(available: true)
        off.gap = RunnerGap(name: "Linos MacBook Pro", disabled: true)
        try await shot(dark, "2b-abgeschaltet", "Assistent für das Gerät abgeschaltet: der Kasten sagt, wo man es wieder einschaltet.", off, waiting)
        try await shot(dark, "3-antwort", "Runner kann wieder: die Antwort steht da, der Kasten ist weg.",
                       AssistantStatus(available: true, runner: "online", paired: true),
                       [message(.user, "Was braucht mich heute?", .answered), message(.assistant, "Heute wartet eine Rückfrage auf dich.", .answered)])
    }

    private func shot(_ dark: Bool, _ name: String, _ check: String, _ status: AssistantStatus, _ messages: [AssistantMessage]) async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = ""
        app.assistant.status = status
        app.assistant.messages = messages
        let view = VStack(spacing: 0) {
            Text(verbatim: "Hier prüfen: \(check)").font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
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
        try await Task.sleep(for: .milliseconds(1200))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), "no picture")
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let full = "assistent-mac-\(dark ? "dunkel" : "hell")-\(name)"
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
