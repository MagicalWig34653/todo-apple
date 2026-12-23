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
        let states: [(String, OfficeModel, String)] = [
            ("buero", OfficeModel(response: try Self.sample(), now: now), "office.figure.Claude 1"),
            ("klick", selected, "office.openChat"),
            ("leer", OfficeModel(response: try Self.sample(seats: free), now: now), "office.nobody"),
            ("veraltet", OfficeModel(response: try Self.sample(stale: true), now: now), "office.banner"),
            ("keine-meldung", OfficeModel(response: try SeatsResponse.decode(Data(#"{"serverTime":"2026-12-23T13:12:00Z","snapshot":null}"#.utf8)), now: now), "office.message"),
            ("fehler", OfficeModel(failure: .unreachable, now: now), "office.message"),
            ("ohne-rechte", OfficeModel(failure: .forbidden, now: now), "office.message"),
            ("abgemeldet", OfficeModel(failure: .signedOut, now: now), "office.message"),
        ]
        for dark in [false, true] {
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
        XCTAssertEqual(label, "Codex 2, Torwache, DNS-Prüfung beim Servernamen, hängt · 22 Min")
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

    func testSpritesComeFromTheAtlas() {
        let image = OfficeSprites.image(look: 7, frame: 0)
        XCTAssertEqual(image.width, 32)
        let rep = NSBitmapImageRep(cgImage: image)
        var opaque = 0
        for x in 0..<32 { for y in 0..<32 where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 { opaque += 1 } }
        XCTAssertGreaterThan(opaque, 100, "an empty atlas would draw nothing")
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
