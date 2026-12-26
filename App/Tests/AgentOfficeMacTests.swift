import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Agent office (card 7BBD6482). Every window is off screen and the host app runs with activation policy `.prohibited`.
/// Pictures are kept as attachments of the result bundle (the sandboxed host cannot write elsewhere).
/// `testRealReportFromARunningServer` needs `TODO_OFFICE_SERVER` and `TODO_OFFICE_TOKEN` (scripts/mac-office-e2e.sh).
@MainActor
final class AgentOfficeMacTests: XCTestCase {
    private var windows: [NSWindow] = []
    private let now = ISO8601DateFormatter().date(from: "2026-12-23T13:12:00Z")!
    private let size = NSSize(width: 1120, height: 720)

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        windows = []
    }

    static func sample(stale: Bool = false, seats: [[String: Any]]? = nil) throws -> SeatsResponse {
        func seat(_ id: String, _ state: String, _ extra: [String: Any] = [:]) -> [String: Any] {
            var s: [String: Any] = ["id": id, "kind": id.hasPrefix("codex") ? "codex" : "claude", "state": state]
            s.merge(extra) { _, new in new }
            return s
        }
        func busy(_ id: String, _ project: String, _ card: String, _ verdict: String, _ since: String,
                  _ extra: [String: Any] = [:]) -> [String: Any] {
            var s: [String: Any] = ["project": project, "card": card, "job": "job-" + id, "since": since,
                                    "lastSign": "2026-12-23T13:10:00Z", "verdict": ["kind": verdict]]
            s.merge(extra) { _, new in new }
            return seat(id, "running", s)
        }
        let all: [[String: Any]] = seats ?? [
            busy("claude-1", "Newsletter", "Passkey im Safari-Autofill anbieten", "working", "2026-12-23T13:00:00Z"),
            busy("claude-2", "Newsletter", "Abgemeldete Adressen wieder anmelden", "working", "2026-12-23T12:38:00Z",
                 ["activity": "Die Tests laufen.", "deadline": "2026-12-23T09:00:00Z",
                  "taskID": "11111111-1111-1111-1111-111111111111", "projectID": "22222222-2222-2222-2222-222222222222"]),
            busy("codex-1", "Newsletter", "Bilder im Versand verkleinern", "waiting", "2026-12-23T12:50:00Z",
                 ["waitingFor": ["person": "Lino", "kind": "question", "text": "Welche Breite sollen die Bilder haben?"]]),
            busy("claude-3", "Torwache", "Verwaltungs-Oberfläche bauen", "working", "2026-12-23T12:21:00Z"),
            busy("codex-2", "Torwache", "DNS-Prüfung beim Servernamen", "stuck", "2026-12-23T12:50:00Z"),
            busy("claude-4", "PulseDeck", "Neural Engine im Leistungstab", "working", "2026-12-23T13:04:00Z"),
            seat("claude-6", "free"), seat("codex-4", "free"),
            seat("codex-3", "blocked", ["blockReason": "Wochenziel erreicht"]),
        ]
        let json: [String: Any] = ["serverTime": "2026-12-23T13:12:00Z",
                                   "snapshot": ["updatedAt": stale ? "2026-12-23T12:40:00Z" : "2026-12-23T13:11:00Z",
                                                "stale": stale, "header": [String: Any](), "seats": all]]
        return try SeatsResponse.decode(JSONSerialization.data(withJSONObject: json))
    }

    // MARK: States in light and dark

    func testPicturesOfEveryState() async throws {
        let free: [[String: Any]] = [["id": "claude-6", "kind": "claude", "state": "free"], ["id": "codex-4", "kind": "codex", "state": "free"]]
        let selected = OfficeModel(response: try Self.sample(), now: now)
        selected.selected = "claude-2"
        var states: [(String, OfficeModel, String)] = [
            ("buero", OfficeModel(response: try Self.sample(), now: now), "office.figure.Claude 1"),
            ("klick", selected, "office.openChat"),
            ("leer", OfficeModel(response: try Self.sample(seats: free), now: now), "office.nobody"),
            ("veraltet", OfficeModel(response: try Self.sample(stale: true), now: now), "office.banner"),
            ("keine-meldung", OfficeModel(response: try SeatsResponse.decode(Data(#"{"serverTime":"2026-12-23T13:12:00Z","snapshot":null}"#.utf8)), now: now), "office.message"),
            ("fehler", OfficeModel(failure: .unreachable, now: now), "office.message"),
            ("ohne-rechte", OfficeModel(failure: .forbidden, now: now), "office.message"),
            ("abgemeldet", OfficeModel(failure: .signedOut, now: now), "office.message"),
        ]
        let stuck = OfficeModel(response: try Self.sample(), now: now)
        stuck.selected = "codex-2"
        let blocked = OfficeModel(response: try Self.sample(), now: now)
        blocked.selected = "codex-3"
        let offline = OfficeModel(now: now)
        let report = try Self.sample()
        await offline.load { report }
        await offline.load { throw APIError.transport("down") }
        states += [("klick-haengt", stuck, "office.detail.close"), ("klick-gesperrt", blocked, "office.detail.close"),
                   ("keine-verbindung", offline, "office.banner")]
        for dark in [false, true] {
            let small = open(OfficeView(model: OfficeModel(response: try Self.sample(), now: now), reload: {}, open: { _ in }),
                             size: NSSize(width: 620, height: 440), dark: dark)
            try await waitUntil("small window") { self.element(small, "office.figure.Claude 1") != nil }
            try shot(small, "klein", dark)
            for (name, model, expected) in states {
                let host = open(OfficeView(model: model, reload: {}, open: { _ in }), size: size, dark: dark)
                try await waitUntil("\(name): \(expected)") { self.element(host, expected) != nil }
                try shot(host, name, dark)
            }
            let loading = open(OfficeView(model: OfficeModel(now: now), reload: {}, open: { _ in }), size: size, dark: dark)
            try await Task.sleep(for: .milliseconds(300))
            try shot(loading, "laden", dark)
        }
    }

    func testClickingAFigureShowsItsFactsAndOpensCardAndChat() async throws {
        var opened: [PushLink] = []
        let model = OfficeModel(response: try Self.sample(), now: now)
        let host = open(OfficeView(model: model, reload: {}, open: { opened.append($0) }), size: size, dark: false)
        try await waitUntil("figures") { self.element(host, "office.figure.Claude 2") != nil }
        XCTAssertNil(element(host, "office.detail.close"))

        try press(host, "office.figure.Claude 2")
        try await waitUntil("detail") { self.element(host, "office.openCard") != nil }
        for fact in ["Newsletter", "Abgemeldete Adressen wieder anmelden", "Die Tests laufen.", "vor 2 Min"] {
            XCTAssertTrue(texts(host).contains { $0.contains(fact) }, fact)
        }
        try press(host, "office.openCard")
        try press(host, "office.openChat")
        let task = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let project = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        XCTAssertEqual(opened, [.task(taskID: task, projectID: project), .card(taskID: task, projectID: project, focus: .chat)])

        try press(host, "office.detail.close")
        try await waitUntil("closed") { self.element(host, "office.openCard") == nil }
        // Without a card there is nothing to open.
        try press(host, "office.figure.Claude 6")
        try await waitUntil("free detail") { self.element(host, "office.detail.close") != nil }
        XCTAssertNil(element(host, "office.openCard"))
    }

    func testEveryFigureIsReadWithNameProjectCardAndState() async throws {
        let host = open(OfficeView(model: OfficeModel(response: try Self.sample(), now: now), reload: {}, open: { _ in }), size: size, dark: false)
        try await waitUntil("figures") { self.element(host, "office.figure.Codex 2") != nil }
        let label = value(try XCTUnwrap(element(host, "office.figure.Codex 2")), "accessibilityLabel") as? String
        XCTAssertEqual(label, "Codex 2, Torwache, DNS-Prüfung beim Servernamen, hängt · 2 Min")
    }

    func testModelKeepsTheLastReportWhenReloadingFails() async throws {
        let model = OfficeModel(now: now)
        let report = try Self.sample()
        await model.load { report }
        XCTAssertNil(model.failure)
        await model.load { throw APIError.transport("down") }
        XCTAssertEqual(model.failure, .unreachable)
        XCTAssertEqual(model.office?.figures.count, 9)
        await model.load { throw APIError.forbidden(reason: nil) }
        XCTAssertEqual(model.failure, .forbidden)
        XCTAssertNil(model.office, "no right to read: nothing old stays visible")
        await model.load(nil)
        XCTAssertEqual(model.failure, .signedOut)
    }

    func testThisMacLeadsToTheOffice() async throws {
        let host = open(NavigationStack { ThisMacView(model: ThisMacPreviewData.model(), live: false) }.environment(AppModel()),
                        size: NSSize(width: 900, height: 660), dark: false)
        try await waitUntil("button") { self.element(host, "thismac.office") != nil }
        try shot(host, "dieser-mac", false)
        let dark = open(NavigationStack { ThisMacView(model: ThisMacPreviewData.model(), live: false) }.environment(AppModel()),
                        size: NSSize(width: 900, height: 660), dark: true)
        try await waitUntil("button") { self.element(dark, "thismac.office") != nil }
        try shot(dark, "dieser-mac", true)
    }

    /// The window opens from the app, and "Karte öffnen" and "Chat der Karte öffnen" arrive in the app model that the
    /// main window shows. Every window that orders in is made transparent first, so nothing appears on the screen.
    func testTheWindowOpensAndLeadsIntoTheMainWindow() async throws {
        let restore = keepWindowsInvisible()
        let before = NSApp.windows
        defer {
            NSApp.windows.filter { window in !before.contains(window) }.forEach { $0.close() }
            restore()
        }
        func officeWindows() -> [NSWindow] { NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix(OfficeWindow.id) == true && $0.isVisible } }

        func menuItem(_ menu: NSMenu) -> (NSMenu, Int)? {
            menu.update()
            for (index, item) in menu.items.enumerated() {
                if item.title == String(localized: "office.title"), item.submenu == nil { return (menu, index) }
                if let found = item.submenu.flatMap(menuItem) { return found }
            }
            return nil
        }
        let (menu, index) = try XCTUnwrap(NSApp.mainMenu.flatMap(menuItem), "no menu entry for the office")
        menu.performActionForItem(at: index)
        try await waitUntil("office window from the menu") { !officeWindows().isEmpty }
        officeWindows().forEach { $0.close() }
        try await waitUntil("closed") { officeWindows().isEmpty }

        NSApp.delegate?.application?(NSApp, open: [OfficeLink.url])
        try await waitUntil("office window from todolino://office") { !officeWindows().isEmpty }
        officeWindows().forEach { $0.close() }
        try await waitUntil("closed again") { officeWindows().isEmpty }

        let task = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let project = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        DeployStub.reset()
        defer { DeployStub.reset() }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        let app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://office.invalid"
        app.projects = [Project(id: project, parentID: nil, name: "Newsletter", version: 1)]
        app.phase = .signedIn
        DeployStub.answer("seats", """
            {"serverTime":"2026-12-23T13:12:00Z","snapshot":{"updatedAt":"2026-12-23T13:11:00Z","stale":false,"header":{},
            "seats":[{"id":"claude-2","kind":"claude","state":"running","project":"Newsletter","card":"Passkey","taskID":"\(task)","projectID":"\(project)"}]}}
            """)
        let previous = PushCoordinator.shared.model
        PushCoordinator.shared.model = app
        defer { PushCoordinator.shared.model = previous }

        let host = open(OfficeWindow().environment(app), size: size, dark: false)
        try await waitUntil("figure from the server") { self.element(host, "office.figure.Claude 2") != nil }
        try press(host, "office.figure.Claude 2")
        try await waitUntil("detail") { self.element(host, "office.openCard") != nil }
        try press(host, "office.openCard")
        try await waitUntil("card in the main window") { app.path.map(\.id) == [task] }
        XCTAssertEqual(app.selection, .project(project))
        app.path = []
        try press(host, "office.openChat")
        try await waitUntil("chat of the card") { app.path.map(\.id) == [task] && app.cardFocus?.focus == .chat }
        XCTAssertEqual(NSApp.activationPolicy(), .prohibited)
        XCTAssertFalse(NSApp.isActive)
    }

    /// Every way AppKit orders a window in sets it transparent first. Returns the undo.
    private func keepWindowsInvisible() -> () -> Void {
        func hide(_ window: NSWindow) { window.alphaValue = 0; window.ignoresMouseEvents = true; window.animationBehavior = .none }
        var undo: [(Method, IMP)] = []
        func replace(_ name: String, _ make: (IMP, Selector) -> Any) {
            let selector = NSSelectorFromString(name)
            guard let method = class_getInstanceMethod(NSWindow.self, selector) else { return XCTFail("no \(name)") }
            let original = method_getImplementation(method)
            undo.append((method, original))
            method_setImplementation(method, imp_implementationWithBlock(make(original, selector)))
        }
        for name in ["makeKeyAndOrderFront:", "orderFront:"] {
            replace(name) { original, selector in
                let call = unsafeBitCast(original, to: (@convention(c) (NSWindow, Selector, AnyObject?) -> Void).self)
                let block: @convention(block) (NSWindow, AnyObject?) -> Void = { window, sender in hide(window); call(window, selector, sender) }
                return block
            }
        }
        replace("orderFrontRegardless") { original, selector in
            let call = unsafeBitCast(original, to: (@convention(c) (NSWindow, Selector) -> Void).self)
            let block: @convention(block) (NSWindow) -> Void = { window in hide(window); call(window, selector) }
            return block
        }
        replace("orderWindow:relativeTo:") { original, selector in
            let call = unsafeBitCast(original, to: (@convention(c) (NSWindow, Selector, Int, Int) -> Void).self)
            let block: @convention(block) (NSWindow, Int, Int) -> Void = { window, place, other in
                if place != 0 { hide(window) }
                call(window, selector, place, other)
            }
            return block
        }
        return { undo.forEach { method_setImplementation($0.0, $0.1) } }
    }

    func testBlockReasonsAreWordsNotKeys() {
        for category in ["weeklyGoal", "timeWindow", "machineLoad", "disk", "quota", "other", "new"] {
            XCTAssertFalse(OfficeWords.block(category).hasPrefix("office."), category)
        }
    }

    /// The note about seats without a figure names them by the same counts as the header, never a second total.
    func testHiddenSeatsAreNamedWithTheNumbersOfTheHeader() throws {
        let response = try SeatsResponse.decode(Data(#"{"serverTime":"2026-12-23T13:12:00Z","snapshot":{"updatedAt":"2026-12-23T13:11:00Z","stale":false,"header":{"hiddenRunning":13,"hiddenFree":2},"seats":[]}}"#.utf8))
        let note = try XCTUnwrap(OfficeWords.hidden(Office(response, now: now)))
        XCTAssertTrue(note.contains("13 weitere belegt, 2 frei"), note)
        XCTAssertFalse(note.contains("15"), note)
        XCTAssertNil(OfficeWords.hidden(Office(try Self.sample(), now: now)))
    }

    func testSpritesComeFromTheAtlas() {
        let image = OfficeSprites.image(look: 7, frame: 0)
        XCTAssertEqual(image.width, 32)
        let rep = NSBitmapImageRep(cgImage: image)
        var opaque = 0
        for x in 0..<32 { for y in 0..<32 where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 { opaque += 1 } }
        XCTAssertGreaterThan(opaque, 100, "an empty atlas would draw nothing")
    }

    /// Card C8F91EFD: with many seats the rooms use the whole window, and the facts never cover the clicked figure.
    func testManySeatsFillTheWidthAndTheFactsKeepTheFigureVisible() async throws {
        let seats: [[String: Any]] = ["Newsletter", "Torwache", "PulseDeck", "Lagerliste"].enumerated().flatMap { p, project in
            (0..<5).map { n -> [String: Any] in
                ["id": "claude-\(p * 5 + n + 1)", "kind": "claude", "state": "running", "project": project, "card": "Card \(n)",
                 "since": "2026-12-23T13:04:00Z", "lastSign": "2026-12-23T13:10:00Z", "verdict": ["kind": "working"]]
            }
        }
        let model = OfficeModel(response: try Self.sample(seats: seats), now: now)
        let host = open(OfficeView(model: model, reload: {}, open: { _ in }), size: size, dark: false)
        try await waitUntil("figures") { self.element(host, "office.figure.Claude 1") != nil }
        let names = (1...20).map { "office.figure.Claude \($0)" }
        let frames = try names.map { try frame(host, $0) }
        let window = try XCTUnwrap(host.window).frame
        XCTAssertGreaterThan(frames.map(\.maxX).max() ?? 0, window.minX + size.width * 0.85, "the right half stays empty")
        let rightmost = try XCTUnwrap(names.indices.max { frames[$0].maxX < frames[$1].maxX })
        try press(host, names[rightmost])
        try await waitUntil("detail") { self.element(host, "office.detail.close") != nil }
        try await Task.sleep(for: .milliseconds(300))
        let close = try frame(host, "office.detail.close")
        XCTAssertLessThan(close.maxX, try frame(host, names[rightmost]).minX, "the facts cover the clicked figure")
    }

    func testNoAccessSaysWhoCanChangeIt() async throws {
        let host = open(OfficeView(model: OfficeModel(failure: .forbidden, now: now), reload: {}, open: { _ in }), size: size, dark: false)
        try await waitUntil("message") { self.element(host, "office.message") != nil }
        XCTAssertTrue(texts(host).contains { $0.contains("Administrator") }, "\(texts(host))")
    }

    // MARK: Real run: the report of the Brain through a running Todolino server

    func testRealReportFromARunningServer() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_OFFICE_SERVER"].flatMap(URL.init(string:)), let token = env["TODO_OFFICE_TOKEN"] else {
            throw XCTSkip("scripts/mac-office-e2e.sh")
        }
        let client = APIClient(baseURL: server, tokenStore: InMemoryTokenStore(token: token))
        let model = OfficeModel()
        await model.load { try await client.seats() }
        XCTAssertNil(model.failure)
        let office = try XCTUnwrap(model.office)
        XCTAssertFalse(office.figures.isEmpty, "the report has seats")
        let expected = Int(env["TODO_OFFICE_SEATS"] ?? "")
        if let expected { XCTAssertEqual(office.figures.count, expected) }
        for dark in [false, true] {
            let live = OfficeModel()
            await live.load { try await client.seats() }
            var opened: [PushLink] = []
            let host = open(OfficeView(model: live, reload: {}, open: { opened.append($0) }), size: size, dark: dark)
            let first = try XCTUnwrap(office.figures.first { $0.taskID != nil } ?? office.figures.first)
            try await waitUntil("figure") { self.element(host, "office.figure.\(first.name)") != nil }
            try shot(host, "echt-buero", dark)
            try press(host, "office.figure.\(first.name)")
            try await waitUntil("detail") { self.element(host, "office.detail.close") != nil }
            try shot(host, "echt-klick", dark)
            // A waiting figure, clicked: its facts carry the report's reason and since when it waits.
            if let waiting = office.figures.first(where: { $0.state == .waiting }) {
                live.selected = nil
                let clicked = open(OfficeView(model: live, reload: {}, open: { _ in }), size: size, dark: dark)
                try await waitUntil("waiting figure") { self.element(clicked, "office.figure.\(waiting.name)") != nil }
                try press(clicked, "office.figure.\(waiting.name)")
                try await waitUntil("waiting detail") { self.element(clicked, "office.detail.close") != nil }
                let why = try XCTUnwrap(waiting.reason ?? waiting.doing, "a waiting seat says why")
                XCTAssertNotNil(waiting.since, "a waiting seat says since when")
                XCTAssertTrue(texts(clicked).contains { $0.contains(why) }, why)
                try shot(clicked, "echt-wartet", dark)
                live.selected = nil
            }
            // The whole floor, down to the blocked seats, and a hanging figure's facts.
            let whole = open(OfficeView(model: live, reload: {}, open: { _ in }), size: NSSize(width: 1120, height: 2000), dark: dark)
            live.selected = office.figures.first { $0.state == .stuck }?.id
            try await waitUntil("whole floor") { self.element(whole, "office.figure.\(first.name)") != nil }
            try shot(whole, "echt-ganz", dark)
            if let taskID = first.taskID {
                try press(host, "office.openCard")
                XCTAssertEqual(opened, [.task(taskID: taskID, projectID: first.projectID)])
            }
        }
        XCTAssertEqual(NSApp.activationPolicy(), .prohibited)
        XCTAssertFalse(NSApp.isActive)
    }

    // MARK: Off-screen window and accessibility tree (as in DeployCompareMacTests)

    private func open(_ content: some View, size: NSSize, dark: Bool) -> NSView {
        let view = content
            .environment(\.locale, Locale(identifier: "de_DE"))
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
            .frame(width: size.width, height: size.height)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view)
        window.contentView = host
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        windows.append(window)
        return host
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            windows.last?.contentView?.layoutSubtreeIfNeeded()
            if condition() { try await Task.sleep(for: .milliseconds(300)); return }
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
            .filter { !$0.isEmpty }
    }

    private func element(_ view: NSView, _ identifier: String) -> NSObject? {
        nodes(view).first { value($0, "accessibilityIdentifier") as? String == identifier }
    }

    /// Screen frame of an element.
    private func frame(_ view: NSView, _ identifier: String) throws -> NSRect {
        let node = try XCTUnwrap(element(view, identifier), "\(identifier) not found")
        return try XCTUnwrap(node.value(forKey: "accessibilityFrame") as? NSValue, "\(identifier) has no frame").rectValue
    }

    private func press(_ view: NSView, _ identifier: String) throws {
        let matches = nodes(view).filter { value($0, "accessibilityIdentifier") as? String == identifier }
        let control = try XCTUnwrap(matches.first { value($0, "accessibilityRole") as? String == "AXButton" } ?? matches.first,
                                    "\(identifier) not found")
        _ = control.perform(NSSelectorFromString("accessibilityPerformPress"))
    }

    private func shot(_ view: NSView, _ name: String, _ dark: Bool) throws {
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds), "no picture")
        view.cacheDisplay(in: view.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let file = "\(name)-\(dark ? "dunkel" : "hell")"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = file
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
