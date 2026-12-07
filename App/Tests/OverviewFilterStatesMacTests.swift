import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// The Mac side of the overview filter's states: the real project overview against a stub server. Each state is checked
/// before, while and after it is shown, light and dark. `TODO_TOUR_OUT=<folder>` writes the pictures as PNG.
@MainActor
final class OverviewFilterStatesMacTests: XCTestCase {
    private let pid = UUID(), card = UUID(), other = UUID(), milestone = UUID()
    private var app: AppModel!
    private var windows: [NSWindow] = []
    private var mode: String?

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://overview.invalid"
        let project = ##"{"id":"\##(pid)","name":"Website-Relaunch","version":1,"color":"#246FE0"}"##
        app.projects = [try JSONDecoder().decode(Project.self, from: Data(project.utf8))]
        mode = UserDefaults.standard.string(forKey: CommandCenterModel.modeKey)
        UserDefaults.standard.set(CommandCenterModel.Mode.kanban.rawValue, forKey: CommandCenterModel.modeKey)
        DeployStub.answer("questions", "[]")
        DeployStub.answer("filters", "[]")
        DeployStub.answer("command-center", center(truncated: false))
        DeployStub.answer("milestones", milestones)
    }

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        UserDefaults.standard.set(mode, forKey: CommandCenterModel.modeKey)
        DeployStub.reset()
    }

    func testMilestoneLoadingAndFailureLight() async throws { try await milestoneStates(dark: false) }
    func testMilestoneLoadingAndFailureDark() async throws { try await milestoneStates(dark: true) }
    func testHintAboutUnsearchedCardsLight() async throws { try await hint(dark: false) }
    func testHintAboutUnsearchedCardsDark() async throws { try await hint(dark: true) }
    func testNoHitAndResetLight() async throws { try await noHit(dark: false) }
    func testNoHitAndResetDark() async throws { try await noHit(dark: true) }

    private let loading = "Meilensteine werden geladen …"
    private let failed = "Meilensteine konnten nicht geladen werden"
    private let retry = "Erneut versuchen"
    private let incomplete = "Das Projekt ist sehr groß: Der Filter durchsucht nur die geladenen Karten, nicht alle."

    private func milestoneStates(dark: Bool) async throws {
        // Loading: before (no milestone chosen), while (held), after (cards of the milestone).
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") && self.shows(host, "Impressum prüfen") }
        XCTAssertFalse(shows(host, loading))
        try shot(host, "laden-1-vorher", dark, "Vorher: kein Meilenstein gewählt, beide Karten, keine Ladeanzeige")

        DeployStub.hold("milestones")
        app.overviewFilters[pid] = OverviewFilter(milestoneID: milestone)
        show(host)
        try await waitUntil("loading") { self.shows(host, self.loading) }
        XCTAssertFalse(shows(host, "Startseite bauen"))
        XCTAssertFalse(shows(host, "Keine Karte passt"))
        try shot(host, "laden-2-waehrend", dark, "Während: Ladeanzeige „\(loading)“, keine Trefferzahl, kein „Keine Karte passt“")

        DeployStub.release()
        try await waitUntil("loaded") { !self.shows(host, self.loading) && self.shows(host, "Startseite bauen") }
        XCTAssertFalse(shows(host, "Impressum prüfen"))
        try shot(host, "laden-3-nachher", dark, "Nachher: Ladeanzeige weg, nur die Karte des Meilensteins, 1 Treffer")

        // Failure: before (loading), while (message with retry), after "Erneut versuchen" (message gone).
        DeployStub.answer("milestones", #"{"error":true}"#, status: 500)
        DeployStub.hold("milestones")
        show(host)
        try await waitUntil("loading again") { self.shows(host, self.loading) }
        XCTAssertFalse(shows(host, failed))
        try shot(host, "fehler-1-vorher", dark, "Vorher: Meilensteine laden noch, keine Fehlermeldung")

        DeployStub.release()
        try await waitUntil("failed") { self.shows(host, self.failed) && self.shows(host, self.retry) }
        XCTAssertFalse(shows(host, loading))
        try shot(host, "fehler-2-waehrend", dark, "Während: „\(failed)“ mit Knopf „\(retry)“")

        DeployStub.answer("milestones", milestones)
        try press(host, label: retry)
        try await waitUntil("recovered") { !self.shows(host, self.failed) && self.shows(host, "Startseite bauen") }
        XCTAssertFalse(shows(host, retry))
        try shot(host, "fehler-3-nachher", dark, "Nachher „\(retry)“: Meldung und Knopf weg, die Karte des Meilensteins steht da")
    }

    private func hint(dark: Bool) async throws {
        app.overviewFilters[pid] = OverviewFilter(status: "open")
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        XCTAssertFalse(shows(host, incomplete))
        try shot(host, "hinweis-1-vorher", dark, "Vorher: höchstens 200 Karten, kein Hinweis")

        // The server cuts a lane off at 200 cards; opening the overview again fetches that.
        DeployStub.answer("command-center", center(truncated: true))
        show(host)
        try await waitUntil("hint") { self.shows(host, self.incomplete) }
        try shot(host, "hinweis-2-waehrend", dark, "Während: mehr als 200 Karten, Hinweis unter der Filterleiste")

        DeployStub.answer("command-center", center(truncated: false))
        show(host)
        try await waitUntil("hint gone") { !self.shows(host, self.incomplete) && self.shows(host, "Startseite bauen") }
        try shot(host, "hinweis-3-nachher", dark, "Nachher: wieder höchstens 200 Karten, Hinweis weg")
    }

    private func noHit(dark: Bool) async throws {
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        XCTAssertFalse(shows(host, "Keine Karte passt"))
        try shot(host, "leer-1-vorher", dark, "Vorher: kein Filter, beide Karten")

        app.overviewFilters[pid] = OverviewFilter(text: "gibt es nicht")
        try await waitUntil("empty") { self.shows(host, "Keine Karte passt") }
        XCTAssertFalse(shows(host, "Startseite bauen"))
        try shot(host, "leer-2-waehrend", dark, "Während: Suche ohne Treffer, „Keine Karte passt“ mit „Alle zurücksetzen“")

        try press(host, label: "Alle zurücksetzen")
        try await waitUntil("reset") { !self.shows(host, "Keine Karte passt") && self.shows(host, "Startseite bauen") }
        XCTAssertTrue(shows(host, "Impressum prüfen"))
        try shot(host, "leer-3-nachher", dark, "Nachher „Alle zurücksetzen“: Leerzustand weg, beide Karten wieder da")
    }

    // MARK: Data

    private var milestones: String {
        #"[{"milestone":{"id":"\#(milestone)","projectID":"\#(pid)","title":"Livegang"},"tasks":[{"id":"\#(card)","projectID":"\#(pid)","title":"Startseite bauen","description":"","status":"open","version":1,"boardPosition":0}]}]"#
    }

    private func center(truncated: Bool) -> String {
        func entry(_ id: UUID, _ title: String) -> String {
            ##"{"task":{"id":"\##(id)","title":"\##(title)","status":"open","version":1},"project":{"id":"\##(pid)","name":"Website-Relaunch","color":"#246FE0"},"kind":"task","isFeature":false,"lane":"ready","progress":{"percent":0,"source":"none","subtasksDone":0,"subtasksTotal":0,"criteriaDone":0,"criteriaTotal":0},"openQuestionCount":0,"questions":[],"blockedBy":[],"builds":[],"buildCount":0,"priority":4,"subtasks":[]}"##
        }
        let count = truncated ? 240 : 2
        return #"{"generatedAt":"2026-12-07T09:00:00Z","scope":"project","projectID":"\#(pid)","view":"kanban","summary":{"running":0,"question":0,"review":0,"ready":\#(count),"blocked":0,"done":0,"backlog":0,"openQuestions":0,"pendingReviews":0,"features":0,"activeAgents":0},"lanes":[{"key":"ready","title":"Bereit","count":\#(count),"truncated":\#(truncated),"cards":[\#(entry(card, "Startseite bauen")),\#(entry(other, "Impressum prüfen"))]}],"updates":[],"builds":[]}"#
    }

    // MARK: Window

    /// A fresh overview, as after opening the project's overview again (new model, loads on appear).
    private func screen() -> AnyView {
        AnyView(CommandCenterView(projectID: pid).id(UUID())
            .environment(app).environment(TaskMeta()).tint(.brand).environment(\.locale, Locale(identifier: "de_DE"))
            .frame(width: 900, height: 620).background(Color.canvas))
    }

    private func open(dark: Bool) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: screen())
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 900, height: 620),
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

    private func show(_ host: NSHostingView<AnyView>) {
        host.rootView = screen()
        host.layoutSubtreeIfNeeded()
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
            .filter { !$0.isEmpty }
    }

    private func shows(_ view: NSView, _ text: String) -> Bool { texts(view).contains { $0.contains(text) } }

    private func press(_ view: NSView, label: String) throws {
        let button = try XCTUnwrap(nodes(view).first {
            value($0, "accessibilityRole") as? String == "AXButton"
                && (value($0, "accessibilityLabel") as? String == label || value($0, "accessibilityTitle") as? String == label)
        }, "button \(label) not found; texts: \(texts(view))")
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
    }

    /// The view as drawn, below a line that says what to check on it.
    private func shot(_ view: NSView, _ name: String, _ dark: Bool, _ check: String) throws {
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds), "no picture")
        view.cacheDisplay(in: view.bounds, to: rep)
        let screen = NSImage(size: view.bounds.size)
        screen.addRepresentation(rep)
        let page = NSHostingView(rootView: VStack(spacing: 0) {
            Text(verbatim: "Hier prüfen (Mac, \(dark ? "dunkel" : "hell")): \(check)")
                .font(.headline).foregroundStyle(.black).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Color.yellow)
            Image(nsImage: screen)
        }.frame(width: view.bounds.width))
        page.frame = NSRect(origin: .zero, size: page.fittingSize)
        page.layoutSubtreeIfNeeded()
        let full = try XCTUnwrap(page.bitmapImageRepForCachingDisplay(in: page.bounds), "no picture")
        page.cacheDisplay(in: page.bounds, to: full)
        let png = try XCTUnwrap(full.representation(using: .png, properties: [:]), "no picture")
        let file = "mac-\(name)-\(dark ? "dunkel" : "hell")"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = file
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try png.write(to: URL(fileURLWithPath: out).appendingPathComponent(file + ".png"))
        }
    }
}
