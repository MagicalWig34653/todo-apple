import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card 08ACA0F2 (L2) on the Mac: "Für dich" lists `ChatUnread.forYou` as "Neue Nachrichten an dich"; "Gespräch öffnen" asks
/// for exactly that conversation. The real `FeedView` against a stub server, in a window that is never shown.
/// `TODO_TOUR_OUT=<folder>` writes the pictures as PNG.
@MainActor
final class ChatForYouMacTests: XCTestCase {
    private let pid = UUID(), card = UUID()
    private var app: AppModel!
    private var windows: [NSWindow] = []

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://foryou.invalid"
        app.projects = [Project(id: pid, parentID: nil, name: "Gartenfest", version: 1)]
        DeployStub.answer("feed", #"{"generatedAt":"2026-12-16T09:00:00Z","mode":"all","needsYou":[],"needsYouTotal":0,"confirmations":[],"confirmationBundles":[],"posts":[]}"#)
        DeployStub.answer("for-me", #"{"generatedAt":"2026-12-16T09:00:00Z","tasks":[],"questions":[],"reviews":[],"truncated":false}"#)
        DeployStub.answer("command-center", #"{"generatedAt":"2026-12-16T09:00:00Z","scope":"account","view":"kanban","summary":{"running":0,"question":0,"review":0,"ready":0,"blocked":0,"done":0,"backlog":0,"openQuestions":0,"pendingReviews":0,"features":0,"activeAgents":0},"lanes":[],"updates":[],"builds":[]}"#)
    }

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        DeployStub.reset()
    }

    private func unread(_ entries: Bool) {
        let at = "2026-12-16T08:31:00Z"
        let list = !entries ? "" : """
        {"projectID":"\(pid)","projectName":"Gartenfest","key":"project","title":"Gartenfest","unread":1,"reason":"mention",
         "lastMessage":{"authorName":"Bob","authorKind":"person","body":"@Alice bringst du die Bierbänke mit?","createdAt":"\(at)"}},
        {"projectID":"\(pid)","projectName":"Gartenfest","key":"task:\(card.uuidString)","taskID":"\(card)","title":"Kuchen bestellen","unread":2,"reason":"reply",
         "lastMessage":{"authorName":"Bob","authorKind":"person","body":"Der Bäcker braucht die Anzahl bis Freitag.","createdAt":"\(at)"}}
        """
        DeployStub.answer("unread", #"{"total":\#(entries ? 3 : 0),"projects":[],"forYou":[\#(list)]}"#)
    }

    func testSectionListsTheConversationsLight() async throws { try await listed(dark: false) }
    func testSectionListsTheConversationsDark() async throws { try await listed(dark: true) }

    private func listed(dark: Bool) async throws {
        unread(true)
        let host = open(dark: dark, check: "„Für dich“ mit „Neue Nachrichten an dich“: je Gespräch Projekt, Grund, letzte Zeile und „Gespräch öffnen“.")
        try await waitUntil("section") { self.shows(host, "Neue Nachrichten an dich") }
        for text in ["Hier stehen Gespräche, in denen dich jemand genannt hat oder in denen du dabei bist.", "Projekt-Chat",
                     "Kuchen bestellen", "in Gartenfest · Du wurdest genannt", "in Gartenfest · Antwort in deinem Gespräch",
                     "Der Bäcker braucht die Anzahl bis Freitag.", "2 neu",
                     "Gespräch öffnen: Projekt-Chat in Gartenfest", "Gespräch öffnen: Kuchen bestellen in Gartenfest"] {
            XCTAssertTrue(shows(host, text), "\(text) missing: \(texts(host))")
        }
        XCTAssertFalse(shows(host, "Alles ruhig"), "no empty state next to new messages")
        XCTAssertFalse(shows(host, "Nichts wartet auf dich"), "nothing contradicts the new messages")
        try shot(host, "liste", dark)
    }

    func testSectionIsGoneWithoutNewMessages() async throws {
        unread(true)
        let host = open(dark: false, check: "Ohne neue Nachrichten ist der Abschnitt „Neue Nachrichten an dich“ weg.")
        try await waitUntil("section") { self.shows(host, "Neue Nachrichten an dich") }
        unread(false)
        await app.refreshChatUnread()
        try await waitUntil("section gone") { !self.shows(host, "Neue Nachrichten an dich") }
        try shot(host, "ohne", false)
    }

    /// A reload that fails or is aborted keeps what was last known; the next good answer without news removes the section.
    func testSectionStaysWhenReloadingFailsAndGoesWithTheNextGoodAnswer() async throws {
        unread(true)
        let host = open(dark: false)
        try await waitUntil("section") { self.shows(host, "Neue Nachrichten an dich") }

        DeployStub.answer("unread", "{}", status: 500)
        await app.refreshChatUnread()

        unread(false)
        DeployStub.hold("unread")
        let reload = Task { await app.refreshChatUnread() }
        try await waitUntil("reload under way") { DeployStub.asked("unread") }
        reload.cancel()
        await reload.value

        XCTAssertEqual(app.chatUnread?.forYou.count, 2, "failed and aborted reloads keep the entries")
        XCTAssertTrue(shows(host, "Neue Nachrichten an dich"), "still on screen: \(texts(host))")
        XCTAssertTrue(shows(host, "Kuchen bestellen"))

        DeployStub.release()
        await app.refreshChatUnread()
        try await waitUntil("section gone") { !self.shows(host, "Neue Nachrichten an dich") }
    }

    func testOpenAsksForTheConversationAtTheCard() async throws {
        unread(true)
        let host = open(dark: false)
        try await waitUntil("section") { self.shows(host, "Neue Nachrichten an dich") }
        try press(host, label: "Gespräch öffnen: Kuchen bestellen in Gartenfest")
        XCTAssertEqual(app.selection, .project(pid))
        XCTAssertEqual(app.projectChatRequest, pid, "chat tab")
        XCTAssertEqual(app.chatConversationRequest, ChatConversationRequest(projectID: pid, key: ChatThread.cardKey(card)))
    }

    func testOpenForAProjectThatIsGoneSaysSo() async throws {
        unread(true)
        app.projects = []
        let host = open(dark: false)
        try await waitUntil("section") { self.shows(host, "Neue Nachrichten an dich") }
        try press(host, label: "Gespräch öffnen: Projekt-Chat in Gartenfest")
        XCTAssertEqual(app.noticeKey, "notice.chatPushMissing")
        XCTAssertNil(app.chatConversationRequest)
    }

    // MARK: Window

    private func open(dark: Bool, check: String = "") -> NSHostingView<AnyView> {
        let view = AnyView(VStack(spacing: 0) {
            if !check.isEmpty {
                Text(verbatim: "Hier prüfen (Mac, \(dark ? "dunkel" : "hell")): \(check)").font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Color(red: 1, green: 0.93, blue: 0.55))
            }
            FeedView()
        }
        .environment(app).environment(TaskMeta()).tint(.brand).environment(\.locale, Locale(identifier: "de_DE"))
        .frame(width: 700, height: 900).background(Color.canvas))
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 700, height: 900),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        // SwiftUI builds its accessibility tree only for an assistive client and a window that is in the window list.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        windows.append(window)
        return host
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            windows.last?.contentView?.layoutSubtreeIfNeeded()
            if condition() { try await Task.sleep(for: .milliseconds(500)); return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("waited for \(what); texts: \(windows.last?.contentView.map(texts) ?? [])", file: file, line: line)
        throw CancellationError()
    }

    private func nodes(_ root: NSObject) -> [NSObject] {
        var found: [NSObject] = [], seen: Set<ObjectIdentifier> = []
        func walk(_ object: NSObject, _ depth: Int) {
            guard depth < 60, seen.insert(ObjectIdentifier(object)).inserted else { return }
            found.append(object)
            for child in (value(object, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
            for child in (object as? NSView)?.subviews ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found
    }

    private func value(_ object: NSObject, _ name: String) -> Any? {
        object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil
    }

    private func texts(_ view: NSView) -> [String] {
        nodes(view).flatMap { node in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value(node, $0) as? String } }
            .filter { !$0.isEmpty && !$0.hasPrefix("Hier prüfen") }   // the caption of the picture is not the app
    }

    private func shows(_ view: NSView, _ text: String) -> Bool { texts(view).contains { $0.contains(text) } }

    private func press(_ view: NSView, label: String) throws {
        let button = try XCTUnwrap(nodes(view).first {
            value($0, "accessibilityRole") as? String == "AXButton"
                && (value($0, "accessibilityLabel") as? String == label || value($0, "accessibilityTitle") as? String == label)
        }, "button \(label) not found; texts: \(texts(view))")
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
    }

    private func shot(_ host: NSView, _ name: String, _ dark: Bool) throws {
        let look = dark ? "dunkel" : "hell"
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = "chat-fuer-dich-mac-\(name)-\(look)"
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: "\(out)/chat-fuer-dich-mac-\(name)-\(look).png"))
    }
}
