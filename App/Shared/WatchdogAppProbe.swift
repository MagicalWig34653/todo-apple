#if DEBUG && os(macOS)
import AppKit
import SwiftUI
import TodoCore

/// The sandboxed test build (`de.linolaske.todo.ipctest`) against a real menu bar app, without any window on screen.
/// Driven by scripts/mac-watchdog-e2e.py.
@MainActor
enum WatchdogAppProbe {
    static func run(_ arguments: [String]) async -> Never {
        guard arguments.count >= 2 else { exit(64) }
        let fixture = URL(fileURLWithPath: arguments[1])
        do {
            _ = try Data(contentsOf: fixture)
            fputs("Sandbox allowed direct fixture access\n", stderr)
            exit(77)
        } catch {
            guard (error as NSError).code == NSFileReadNoPermissionError else {
                fputs("Unexpected direct fixture error: \(error)\n", stderr)
                exit(77)
            }
        }

        switch (arguments[0], arguments.count) {
        case ("state", 2):
            let model = ThisMacModel()
            await model.loadMac()
            guard let s = model.snapshot, model.menu == .ready else {
                print("unavailable")
                exit(75)
            }
            print("disk=\(s.diskLevel) free=\(s.diskFreeGB ?? -1) paired=\(s.runner?.paired == true) runnerError=\(s.runnerError ?? "-")")
        case ("setup", 5):
            await setUp(server: arguments[2], token: arguments[3], folder: arguments[4])
        case ("cancel", 4):
            await cancel(server: arguments[2], token: arguments[3])
        case ("remove", 4):
            await tearDown(server: arguments[2], token: arguments[3])
        default:
            exit(64)
        }
        exit(0)
    }

    private static func connect(_ server: String, _ token: String) async -> (AppModel, APIClient) {
        setbuf(stdout, nil)
        _ = NSApplication.shared
        let store = InMemoryTokenStore(token: token)
        let app = AppModel(tokenStoreForServer: { _ in store })
        app.serverURL = server
        guard let client = app.client, let projects = try? await client.projects() else { fail("no client") }
        app.projects = projects
        return (app, client)
    }

    /// A Mac without runner, set up by clicking the real page: install the runner, pair, choose the folder, approve it.
    private static func setUp(server: String, token: String, folder: String) async {
        let (app, _) = await connect(server, token)
        let model = ThisMacModel()
        clickable()
        let window = open(ThisMacView(model: model, chooseDirectory: { folder }), app: app)

        await wait("Seite bietet „Runner installieren“ an") {
            model.menu == .ready && model.status.banner == .installRunner && !model.offline
        }
        await render("echt-runner-fehlt", app: app, model: model)
        await press("thismac.banner.action", in: window)
        await wait("Runner ist installiert, die Seite bietet „Mac koppeln“ an") { model.showsSetup && !model.busy }
        guard model.status.banner == nil else { fail("setup page shows a fault: \(String(describing: model.status.banner))") }
        await render("echt-einrichten", app: app, model: model)
        await press("thismac.setup.pair", in: window)
        await wait("Mac ist gekoppelt") { model.snapshot?.runner?.paired == true && model.device != nil && !model.busy }
        await render("echt-gekoppelt", app: app, model: model)
        await press("thismac.setup.folder", in: window)
        await press("thismac.folder.confirm", in: window)
        await wait("Ordner ist freigegeben und mit dem Projekt verbunden") {
            model.added != nil && model.snapshot?.bindings?.isEmpty == false && !model.busy
        }
        await render("echt-ordner", app: app, model: model, tab: .folders)
        window.close()
    }

    /// „Freigabe entfernen“ and „Entkoppeln“, both by clicking.
    private static func tearDown(server: String, token: String) async {
        let (app, _) = await connect(server, token)
        let model = ThisMacModel()
        clickable()
        let folders = open(ThisMacView(model: model, tab: .folders), app: app)
        await wait("Ordnerliste zeigt die Freigabe") {
            model.menu == .ready && model.device != nil && model.snapshot?.bindings?.isEmpty == false
        }
        guard let binding = model.snapshot?.bindings?.first else { fail("no folder") }
        await press("thismac.folder.change.\(binding.id.uuidString)", in: folders)
        await press("thismac.folder.remove", in: folders)
        await press("thismac.folder.removeConfirm", in: folders)
        await wait("Freigabe ist entfernt", { model.snapshot?.bindings?.isEmpty == true && !model.busy }, detail: {
            "; menu \(model.menu), busy \(model.busy), error \(model.errorKey ?? "-") \(model.errorDetail ?? ""), "
                + "folders \(String(describing: model.snapshot?.bindings))"
        })
        await render("echt-entfernt", app: app, model: model, tab: .folders)
        folders.close()

        let settings = open(ThisMacView(model: model, tab: .settings), app: app)
        await wait("Einstellungen bieten „Entkoppeln“ an") { model.device != nil && !model.busy }
        await press("thismac.unpair", in: settings)
        await confirmAlert(of: settings)
        await wait("Mac ist entkoppelt") { model.snapshot?.runner?.paired == false && !model.busy }
        await render("echt-entkoppelt", app: app, model: model)
        settings.close()
    }

    // MARK: Clicking without a window on screen

    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    /// SwiftUI builds its accessibility tree only for assistive clients.
    private static func clickable() {
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
    }

    private static func open(_ view: ThisMacView, app: AppModel) -> NSWindow {
        let size = NSSize(width: 900, height: 660)
        let window = KeyWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: NavigationStack { view }.environment(app)
            .environment(\.locale, Locale(identifier: "de_DE")).frame(width: size.width, height: size.height))
        window.orderBack(nil)
        return window
    }

    private static func wait(_ what: String, _ done: () -> Bool, detail: () -> String = { "" }) async {
        for _ in 0..<600 {
            if done() { return note(what) }
            try? await Task.sleep(for: .milliseconds(100))
        }
        fail("timeout: \(what)\(detail())")
    }

    private static func find(_ identifier: String, in element: AnyObject, depth: Int = 0) -> AnyObject? {
        if (element.accessibilityIdentifier?() ?? "") == identifier { return element }
        guard depth < 40 else { return nil }
        for child in element.accessibilityChildren?() ?? [] {
            if let hit = find(identifier, in: child as AnyObject, depth: depth + 1) { return hit }
        }
        return nil
    }

    /// The control on the page or on its sheet, once it is there and enabled.
    private static func press(_ identifier: String, in window: NSWindow) async {
        for _ in 0..<100 {
            if let view = (window.attachedSheet ?? window).contentView, let element = find(identifier, in: view),
               element.isAccessibilityEnabled?() != false {
                _ = element.accessibilityPerformPress?()
                try? await Task.sleep(for: .milliseconds(600))
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        fail("not found: \(identifier)")
    }

    /// The destructive button of the confirmation alert.
    private static func confirmAlert(of window: NSWindow) async {
        func button(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.hasDestructiveAction { return button }
            return view.subviews.lazy.compactMap(button(in:)).first
        }
        for _ in 0..<100 {
            if let view = window.attachedSheet?.contentView, let found = button(in: view) {
                found.performClick(nil)
                try? await Task.sleep(for: .milliseconds(600))
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        fail("no confirmation alert")
    }

    /// „Dieser Mac“ with the real server, menu bar and runner: wait for the running job, cancel it, pause and resume.
    private static func cancel(server: String, token: String) async {
        let (app, client) = await connect(server, token)
        let model = ThisMacModel()

        func load(until what: String, _ done: () -> Bool) async {
            let deadline = ContinuousClock().now + .seconds(90)
            repeat {
                await model.load(app)
                if done() { return note(what) }
                try? await Task.sleep(for: .seconds(1))
            } while ContinuousClock().now < deadline
            fail("timeout: \(what); menu \(model.menu), board \(model.board), runner \(String(describing: model.snapshot?.runner))")
        }

        await load(until: "Seite zeigt den laufenden Auftrag mit dem Testlauf") {
            model.board.running.first?.steps.contains { $0.text == "Tests laufen" } == true
        }
        guard let row = model.board.running.first else { fail("no row") }
        note("„\(row.title)“, Schritte: \(row.steps.map(\.text).joined(separator: " → "))")
        await render("echt-auftraege", app: app, model: model)
        await render("echt-detail", app: app, model: model, selected: row.id)

        note("Auftrag abbrechen")
        await model.cancel(row) { try await client.stopAgentJob($0) }
        await render("echt-abbruch-laeuft", app: app, model: model, selected: row.id)
        await load(until: "Server und Runner bestätigen: abgebrochen, kein offener Lauf") {
            model.board.row(row.id)?.cancel == .confirmed
        }
        await render("echt-abgebrochen", app: app, model: model, selected: row.id)

        await model.perform(.pause)
        guard model.snapshot?.pausedSince != nil else { fail("pause had no effect") }
        note("Annahme angehalten")
        await render("echt-angehalten", app: app, model: model)
        await model.perform(.resume)
        guard model.snapshot?.pausedSince == nil else { fail("resume had no effect") }
        note("Annahme läuft wieder")
    }

    private static func note(_ text: String) {
        print("\(Date().formatted(date: .omitted, time: .standard))  \(text)")
    }

    private static func fail(_ text: String) -> Never {
        fputs("Probe: \(text)\n", stderr)
        exit(65)
    }

    /// The pictures leave the sandbox over standard output.
    private static func render(_ name: String, app: AppModel, model: ThisMacModel, tab: ThisMacTab = .jobs,
                               selected: UUID? = nil) async {
        for dark in [false, true] {
            let size = NSSize(width: 900, height: 620)
            let view = NavigationStack { ThisMacView(model: model, tab: tab, selected: selected, live: false) }
                .environment(app)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.controlActiveState, .key)
                .frame(width: size.width, height: size.height)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            window.orderBack(nil)
            try? await Task.sleep(for: .milliseconds(400))
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    print("PNG \(dark ? "dunkel" : "hell")-\(name) \(png.base64EncodedString())")
                }
            }
            window.close()
        }
    }
}
#endif
