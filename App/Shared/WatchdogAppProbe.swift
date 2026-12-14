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
        case ("cancel", 4):
            await cancel(server: arguments[2], token: arguments[3])
        default:
            exit(64)
        }
        exit(0)
    }

    /// „Dieser Mac“ with the real server, menu bar and runner: wait for the running job, cancel it, pause and resume.
    private static func cancel(server: String, token: String) async {
        setbuf(stdout, nil)
        _ = NSApplication.shared
        let store = InMemoryTokenStore(token: token)
        let app = AppModel(tokenStoreForServer: { _ in store })
        app.serverURL = server
        guard let client = app.client else { fail("no client") }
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

        await load(until: "Seite zeigt den laufenden Auftrag mit dem ausgeführten Befehl") {
            model.board.running.first?.steps.contains { $0.text.contains("Befehl") } == true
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
    private static func render(_ name: String, app: AppModel, model: ThisMacModel, selected: UUID? = nil) async {
        for dark in [false, true] {
            let size = NSSize(width: 900, height: 620)
            let view = NavigationStack { ThisMacView(model: model, selected: selected, live: false) }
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
