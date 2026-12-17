import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card 135EF4F8 on the Mac: the number at "Für dich" and at the project sits in the sidebar. The real `SidebarList` against
/// a stub server, rendered off screen. `TODO_TOUR_OUT=<folder>` writes the pictures as PNG.
@MainActor
final class ChatCountSidebarMacTests: XCTestCase {
    private let pid = UUID(), card = UUID()
    private var app: AppModel!
    private var windows: [NSWindow] = []

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://count.invalid"
        app.projects = [Project(id: pid, parentID: nil, name: "Gartenfest", version: 1)]
        app.selection = .tasks
    }

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        DeployStub.reset()
    }

    private func unread(_ entries: Bool) {
        let at = "2026-12-16T08:31:00Z"
        let list = !entries ? "" : """
        {"projectID":"\(pid)","projectName":"Gartenfest","key":"project","title":"Gartenfest","unread":1,"reason":"mention",
         "lastMessage":{"authorName":"Bob","authorKind":"person","body":"a","createdAt":"\(at)"}},
        {"projectID":"\(pid)","projectName":"Gartenfest","key":"task:\(card.uuidString)","taskID":"\(card)","title":"Kuchen bestellen","unread":2,"reason":"reply",
         "lastMessage":{"authorName":"Bob","authorKind":"person","body":"b","createdAt":"\(at)"}}
        """
        let projects = entries ? #"{"projectID":"\#(pid)","unread":3}"# : ""
        DeployStub.answer("unread", #"{"total":\#(entries ? 3 : 0),"projects":[\#(projects)],"forYou":[\#(list)]}"#)
    }

    func testSidebarCountsLight() async throws { try await counted(dark: false) }
    func testSidebarCountsDark() async throws { try await counted(dark: true) }

    private func counted(dark: Bool) async throws {
        unread(false)
        let host = open(dark: dark)
        await app.refreshChatUnread()
        try await settle()
        XCTAssertEqual(app.attentionMark.count, 0)
        try shot(host, "1-ohne", dark, "Mac-Seitenleiste ohne neue Nachrichten: keine Zahl bei „Für dich“ und „Gartenfest“.")

        unread(true)
        await app.refreshChatUnread()
        try await settle()
        XCTAssertEqual(app.attentionMark.count, 2, "two conversations concern me")
        XCTAssertEqual(app.chatUnread?.unread(forProject: pid), 3)
        try shot(host, "2-mit-zahl", dark, "Zwei Gespräche für dich: „2“ bei „Für dich“, „3 neu“ beim Projekt „Gartenfest“.")

        // A failed and an aborted reload keep the numbers.
        DeployStub.answer("unread", "{}", status: 500)
        await app.refreshChatUnread()
        unread(false)
        DeployStub.hold("unread")
        let reload = Task { await app.refreshChatUnread() }
        while !DeployStub.asked("unread") { try await Task.sleep(for: .milliseconds(20)) }
        reload.cancel()
        await reload.value
        XCTAssertEqual(app.attentionMark.count, 2, "failed and aborted reloads keep the number")
        XCTAssertEqual(app.chatUnread?.tabBadge, "3")

        // The next good answer with nothing new removes them.
        DeployStub.release()
        await app.refreshChatUnread()
        try await settle()
        XCTAssertEqual(app.attentionMark.count, 0)
        XCTAssertNil(app.chatUnread?.tabBadge)
        try shot(host, "3-wieder-weg", dark, "Alles gelesen: beide Zahlen sind wieder weg.")
    }

    private func open(dark: Bool) -> NSHostingView<AnyView> {
        let view = AnyView(SidebarList(linking: false)
            .environment(app).environment(TaskMeta()).tint(.brand).environment(\.locale, Locale(identifier: "de_DE"))
            .frame(width: 290, height: 700).background(Color.canvasRaised))
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 290, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.orderBack(nil)
        windows.append(window)
        return host
    }

    private func settle() async throws {
        try await Task.sleep(for: .seconds(1))
        windows.last?.contentView?.layoutSubtreeIfNeeded()
    }

    private func shot(_ host: NSView, _ name: String, _ dark: Bool, _ caption: String) throws {
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: "\(out)/seitenleiste-mac-\(name)-\(dark ? "dunkel" : "hell").png"))
        try Data(caption.utf8).write(to: URL(fileURLWithPath: "\(out)/seitenleiste-mac-\(name).txt"))
    }
}
