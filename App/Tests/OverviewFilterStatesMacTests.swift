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
    private var popUp: (Method, IMP)?
    private var tracking: NSObjectProtocol?
    /// The menu AppKit was about to show; see `menu(_:_:)`.
    nonisolated(unsafe) private static var poppedUp: NSMenu?
    private static let popUpSelector = Selector(("_popUpMenuRelativeToRect:inView:width:flags:selectedItemIndexProvider:"))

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
        DeployStub.answer("filters", filters())
        DeployStub.answer("visibility", visibility("edit"))
        DeployStub.answer("assignees", "[]")
        // Keep every menu of this test off the screen: AppKit's pop-up call only hands the menu to the test.
        let method = try XCTUnwrap(class_getInstanceMethod(NSMenu.self, Self.popUpSelector), "AppKit shows menus differently now")
        let capture: @convention(block) (NSMenu) -> Bool = { menu in Self.poppedUp = menu; return false }
        popUp = (method, method_setImplementation(method, imp_implementationWithBlock(capture)))
        tracking = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            nonisolated(unsafe) let menu = note.object as? NSMenu
            RunLoop.main.add(Timer(timeInterval: 0.02, repeats: false) { _ in MainActor.assumeIsolated { menu?.cancelTrackingWithoutAnimation() } }, forMode: .common)
        }
        DeployStub.answer("command-center", center(truncated: false))
        DeployStub.answer("milestones", milestones)
    }

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        if let popUp { method_setImplementation(popUp.0, popUp.1) }
        Self.poppedUp = nil
        if let tracking { NotificationCenter.default.removeObserver(tracking) }
        UserDefaults.standard.set(mode, forKey: CommandCenterModel.modeKey)
        DeployStub.reset()
    }

    func testMilestoneLoadingAndFailureLight() async throws { try await milestoneStates(dark: false) }
    func testMilestoneLoadingAndFailureDark() async throws { try await milestoneStates(dark: true) }
    func testHintAboutUnsearchedCardsLight() async throws { try await hint(dark: false) }
    func testHintAboutUnsearchedCardsDark() async throws { try await hint(dark: true) }
    func testNoHitAndResetLight() async throws { try await noHit(dark: false) }
    func testNoHitAndResetDark() async throws { try await noHit(dark: true) }

    func testSavedFiltersLoadingAndFailureLight() async throws { try await savedStates(dark: false) }
    func testSavedFiltersLoadingAndFailureDark() async throws { try await savedStates(dark: true) }
    func testPeopleLoadingLight() async throws { try await peopleLoading(dark: false) }
    func testPeopleLoadingDark() async throws { try await peopleLoading(dark: true) }
    func testPeopleFailureLight() async throws { try await peopleFailure(dark: false) }
    func testPeopleFailureDark() async throws { try await peopleFailure(dark: true) }
    func testPeopleWithoutRightToAssign() async throws {
        DeployStub.answer("visibility", visibility("read"))
        let host = open(dark: false)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        try await waitUntil("asked") { DeployStub.asked("visibility") }
        let who = try await titles(host, "Zuständig")
        XCTAssertTrue(who.contains("Mir"), "\(who)")
        for text in [peopleAreLoading, peopleFailed, retry] { XCTAssertFalse(who.contains(text), "\(who)") }
    }

    private let noneSaved = "Noch keine gespeicherten Filter"
    private let savedAreLoading = "Gespeicherte Filter werden geladen …"
    private let savedFailed = "Gespeicherte Filter konnten nicht geladen werden"
    private let peopleAreLoading = "Personen werden geladen …"
    private let peopleFailed = "Personen konnten nicht geladen werden"

    private func savedStates(dark: Bool) async throws {
        // Loading: before (menu closed), while (held), after (the saved filter).
        DeployStub.hold("filters")
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        try shot(host, "gespeichert-laden-1-vorher", dark, "Vorher: Überblick steht, Menü „Gespeichert“ noch zu")
        var saved = try await titles(host, "Gespeichert")
        XCTAssertTrue(saved.contains(savedAreLoading), "\(saved)")
        XCTAssertFalse(saved.contains(noneSaved), "\(saved)")
        try await menuShot(host, "Gespeichert", "gespeichert-laden-2-waehrend", dark, "Während: „\(savedAreLoading)“, kein „\(noneSaved)“")

        DeployStub.answer("filters", filters("Nur Offenes"))
        DeployStub.release()
        try await waitUntil("loaded") { (try? await self.titles(host, "Gespeichert").contains("Nur Offenes")) == true }
        saved = try await titles(host, "Gespeichert")
        for text in [savedAreLoading, savedFailed, noneSaved] { XCTAssertFalse(saved.contains(text), "\(saved)") }
        try await menuShot(host, "Gespeichert", "gespeichert-laden-3-nachher", dark, "Nachher: Ladezeile weg, der gespeicherte Filter steht da")

        // Failure: before (loading), while (message with retry), after "Erneut versuchen" (message gone).
        DeployStub.answer("filters", #"{"error":true}"#, status: 500)
        DeployStub.hold("filters")
        show(host)
        try await waitUntil("loading again") { (try? await self.titles(host, "Gespeichert").contains(self.savedAreLoading)) == true }
        try await menuShot(host, "Gespeichert", "gespeichert-fehler-1-vorher", dark, "Vorher: lädt noch, keine Fehlermeldung")
        DeployStub.release()
        try await waitUntil("failed") { (try? await self.titles(host, "Gespeichert").contains(self.savedFailed)) == true }
        saved = try await titles(host, "Gespeichert")
        XCTAssertTrue(saved.contains(retry), "\(saved)")
        for text in [savedAreLoading, noneSaved] { XCTAssertFalse(saved.contains(text), "\(saved)") }
        try await menuShot(host, "Gespeichert", "gespeichert-fehler-2-waehrend", dark, "Während: „\(savedFailed)“ mit „\(retry)“, kein „\(noneSaved)“")

        DeployStub.answer("filters", filters("Nur Offenes"))
        try await choose(host, "Gespeichert", retry)
        try await waitUntil("recovered") { (try? await self.titles(host, "Gespeichert").contains("Nur Offenes")) == true }
        saved = try await titles(host, "Gespeichert")
        for text in [savedAreLoading, savedFailed, retry, noneSaved] { XCTAssertFalse(saved.contains(text), "\(saved)") }
        try await menuShot(host, "Gespeichert", "gespeichert-fehler-3-nachher", dark, "Nachher „\(retry)“: Meldung und Knopf weg, der Filter steht da")

        // Only a successfully loaded, empty list says that there are none.
        DeployStub.answer("filters", filters())
        show(host)
        try await waitUntil("none") { (try? await self.titles(host, "Gespeichert").contains(self.noneSaved)) == true }
    }

    private func peopleLoading(dark: Bool) async throws {
        DeployStub.hold("assignees")
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        try shot(host, "personen-laden-1-vorher", dark, "Vorher: Überblick steht, Menü „Zuständig“ noch zu")
        var who = try await titles(host, "Zuständig")
        XCTAssertTrue(who.contains(peopleAreLoading), "\(who)")
        XCTAssertFalse(who.contains("Alex Beispiel"), "\(who)")
        try await menuShot(host, "Zuständig", "personen-laden-2-waehrend", dark, "Während: „\(peopleAreLoading)“")

        DeployStub.answer("assignees", assignees)
        DeployStub.release()
        try await waitUntil("loaded") { (try? await self.titles(host, "Zuständig").contains("Alex Beispiel")) == true }
        who = try await titles(host, "Zuständig")
        XCTAssertFalse(who.contains(peopleAreLoading), "\(who)")
        try await menuShot(host, "Zuständig", "personen-laden-3-nachher", dark, "Nachher: Ladezeile weg, Abschnitt „Personen“ steht da")
    }

    private func peopleFailure(dark: Bool) async throws {
        DeployStub.answer("assignees", #"{"error":true}"#, status: 500)
        DeployStub.hold("assignees")
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        try await menuShot(host, "Zuständig", "personen-fehler-1-vorher", dark, "Vorher: lädt noch, keine Fehlermeldung")
        DeployStub.release()
        try await waitUntil("failed") { (try? await self.titles(host, "Zuständig").contains(self.peopleFailed)) == true }
        var who = try await titles(host, "Zuständig")
        XCTAssertTrue(who.contains(retry), "\(who)")
        XCTAssertFalse(who.contains(peopleAreLoading), "\(who)")
        try await menuShot(host, "Zuständig", "personen-fehler-2-waehrend", dark, "Während: „\(peopleFailed)“ mit „\(retry)“")

        DeployStub.answer("assignees", assignees)
        try await choose(host, "Zuständig", retry)
        try await waitUntil("recovered") { (try? await self.titles(host, "Zuständig").contains("Alex Beispiel")) == true }
        who = try await titles(host, "Zuständig")
        for text in [peopleAreLoading, peopleFailed, retry] { XCTAssertFalse(who.contains(text), "\(who)") }
        try await menuShot(host, "Zuständig", "personen-fehler-3-nachher", dark, "Nachher „\(retry)“: Meldung und Knopf weg, „Personen“ steht da")
    }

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

    /// Pictures for card 5B836055 (Mac keeps all menus in one row; the phone's "Filter" button does not exist here).
    func testFilterSetAndEmptyLight() async throws { try await setAndEmpty(dark: false) }
    func testFilterSetAndEmptyDark() async throws { try await setAndEmpty(dark: true) }

    private func setAndEmpty(dark: Bool) async throws {
        let host = open(dark: dark)
        try await waitUntil("cards") { self.shows(host, "Startseite bauen") }
        app.overviewFilters[pid] = OverviewFilter(status: "open", text: "Startseite")
        try await waitUntil("hit") { self.shows(host, "1 Treffer") }
        XCTAssertFalse(shows(host, "Impressum prüfen"))
        try shot(host, "filter-gesetzt", dark, "Status „Offen“ und Suche „Startseite“ gesetzt: „1 Treffer“, „Alle zurücksetzen“, nur die passende Karte; alle Menüs stehen am Mac in einer Zeile")
        app.overviewFilters[pid] = OverviewFilter(text: "gibt es nicht")
        try await waitUntil("empty") { self.shows(host, "Keine Karte passt") }
        try shot(host, "filter-leer", dark, "Suche ohne Treffer: „0 Treffer“, „Keine Karte passt“ mit Erklärung und „Alle zurücksetzen“")
    }

    // MARK: Data

    private var milestones: String {
        #"[{"milestone":{"id":"\#(milestone)","projectID":"\#(pid)","title":"Livegang"},"tasks":[{"id":"\#(card)","projectID":"\#(pid)","title":"Startseite bauen","description":"","status":"open","version":1,"boardPosition":0}]}]"#
    }

    private func filters(_ names: String...) -> String {
        let items = names.map { #"{"id":"\#(UUID())","name":"\#($0)","version":1,"criteria":{"status":"open"}}"# }
        return #"{"items":[\#(items.joined(separator: ","))]}"#
    }

    private func visibility(_ role: String) -> String {
        #"{"projectID":"\#(pid)","role":"\#(role)","canTransferOwnership":false,"canDelete":false,"canManageTeam":false,"canStartAgent":false,"inherits":false,"userID":"\#(UUID())"}"#
    }

    private var assignees: String {
        #"[{"userID":"\#(UUID())","displayName":"Alex Beispiel","assignableTo":["task"],"isMe":false}]"#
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
            .environment(app).environment(TaskMeta()).tint(.brandText).environment(\.locale, Locale(identifier: "de_DE"))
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

    private func waitUntil(_ what: String, _ condition: () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            windows.last?.contentView?.layoutSubtreeIfNeeded()
            if await condition() { try await Task.sleep(for: .milliseconds(500)); return }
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

    // MARK: Menus

    private struct NoMenu: Error { let chip: String }

    /// The real menu of a filter chip, as AppKit would show it (it never reaches the screen).
    private func menu(_ view: NSView, _ chip: String) async throws -> NSMenu {
        let id = ["Gespeichert": "ofilter.saved", "Zuständig": "ofilter.who"][chip]
        // No XCTUnwrap here: the waiting loops ask before the chip exists, and that is no failure.
        guard let button = nodes(view).first(where: {
            value($0, "accessibilityRole") as? String == "AXMenuButton" && value($0, "accessibilityIdentifier") as? String == id
        }) else { throw NoMenu(chip: chip) }
        Self.poppedUp = nil
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
        // SwiftUI shows the menu a moment later; never leave before that, or it would reach the screen.
        for _ in 0..<100 where Self.poppedUp == nil { try await Task.sleep(for: .milliseconds(20)) }
        guard let menu = Self.poppedUp else { throw NoMenu(chip: chip) }
        return menu
    }

    private func titles(_ view: NSView, _ chip: String) async throws -> [String] { try await menu(view, chip).items.map(\.title) }

    private func choose(_ view: NSView, _ chip: String, _ title: String) async throws {
        let menu = try await menu(view, chip)
        let index = menu.indexOfItem(withTitle: title)
        XCTAssertGreaterThanOrEqual(index, 0, "\(title) not in \(menu.items.map(\.title))")
        if index >= 0 { menu.performActionForItem(at: index) }
    }

    /// AppKit draws menus only on screen, so the picture lists the entries read from the real menu.
    private func menuShot(_ view: NSView, _ chip: String, _ name: String, _ dark: Bool, _ check: String) async throws {
        let items = try await menu(view, chip).items
        let list = NSHostingView(rootView: VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Menü „\(chip)“: Einträge aus dem echten NSMenu, nachgezeichnet (nichts am Bildschirm geöffnet)").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                if item.isSeparatorItem { Divider() }
                else {
                    Text(verbatim: (item.state == .on ? "✓ " : "    ") + item.title)
                        .foregroundStyle(item.isEnabled ? .primary : .secondary)
                }
            }
        }.padding(14).frame(width: 440, alignment: .leading).background(Color.canvasRaised)
            .environment(\.colorScheme, dark ? .dark : .light))
        list.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        list.frame = NSRect(origin: .zero, size: list.fittingSize)
        try shot(list, name, dark, check)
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
