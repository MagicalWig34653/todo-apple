import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

@MainActor
final class ThisMacPageMacTests: XCTestCase {
    private final class Menu {
        var actions: [ThisMacAction] = []
        var answer: ThisMacSnapshot?

        func exchange(_ action: ThisMacAction?) async throws -> ThisMacSnapshot {
            if let action { actions.append(action) }
            guard let answer else { throw WatchdogConnection.ConnectionError.unavailable }
            return answer
        }
    }

    private func model(_ menu: Menu, agents: AgentsModel? = nil, installation: WatchdogInstallation = .running) -> ThisMacModel {
        ThisMacModel(agents: agents ?? ThisMacPreviewData.agents(), installation: { installation },
                     exchange: { try await menu.exchange($0) })
    }

    func testOnlyMenuBarsWithTheNewProtocolCount() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        func bundle(_ version: Int) throws -> URL {
            let url = root.appendingPathComponent("\(version).app")
            try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
            let info: [String: Any] = ["CFBundleIdentifier": "de.linolaske.waechter", "WatchdogProtocolVersion": version]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: url.appendingPathComponent("Contents/Info.plist"))
            return url
        }
        let old = try bundle(2), new = try bundle(3)
        XCTAssertEqual(WatchdogInstallation.classify(url: nil, running: false), .missing)
        XCTAssertEqual(WatchdogInstallation.classify(url: old, running: true), .outdated)
        XCTAssertEqual(WatchdogInstallation.classify(url: new, running: false), .stopped(new))
        XCTAssertEqual(WatchdogInstallation.classify(url: new, running: true), .running)
    }

    func testActionsMatchTheMenuBarsFormat() throws {
        func json(_ action: ThisMacAction) throws -> [String: String] {
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(action))
            return (try XCTUnwrap(object as? [String: Any])).mapValues { "\($0)" }
        }
        XCTAssertEqual(try json(.pause), ["action": "pause"])
        XCTAssertEqual(try json(.cancel(ThisMacPreviewData.run)), ["action": "cancel", "runID": ThisMacPreviewData.run.uuidString])
        XCTAssertEqual(try json(.pCores(4)), ["action": "pCores", "value": "4"])
        XCTAssertEqual(try json(.signIn("https://example.test")), ["action": "signIn", "server": "https://example.test"])
    }

    func testCancelStopsTheJobAndEndsTheRunOnThisMac() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let row = try XCTUnwrap(model.board.row(ThisMacPreviewData.running))
        XCTAssertTrue(row.canCancel)

        var stopped: [UUID] = []
        await model.cancel(row) { stopped.append($0) }

        XCTAssertEqual(stopped, [ThisMacPreviewData.running])
        XCTAssertEqual(menu.actions, [.cancel(ThisMacPreviewData.run)])
        XCTAssertEqual(model.board.row(row.id)?.cancel, .cancelling)
    }

    func testCancelWithoutServerStillEndsTheLocalRun() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let row = try XCTUnwrap(model.board.row(ThisMacPreviewData.running))

        await model.cancel(row) { _ in throw APIError.transport("offline") }

        XCTAssertEqual(menu.actions, [.cancel(ThisMacPreviewData.run)])
        XCTAssertNil(model.errorKey)
        XCTAssertEqual(model.board.row(row.id)?.cancel, .cancelling)
    }

    func testMenuBarThatDoesNotAnswerIsNamed() async {
        let model = model(Menu(), installation: .missing)
        await model.loadMac()
        XCTAssertEqual(model.menu, .unavailable(.missing))
        XCTAssertNil(model.snapshot)
    }

    func testPauseGoesToTheMenuBarAndShowsItsAnswer() async {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot { $0["pausedSince"] = "2026-12-14T03:33:00Z" }
        let model = model(menu)
        await model.perform(.pause)
        XCTAssertEqual(menu.actions, [.pause])
        guard case .paused = model.status.headline else { return XCTFail("\(model.status.headline)") }
    }

    // MARK: Rendered states

    func testRenderLight() async throws { try await renderAll(dark: false) }
    func testRenderDark() async throws { try await renderAll(dark: true) }

    private func renderAll(dark: Bool) async throws {
        let running = ThisMacPreviewData.running
        try await render("auftraege", ThisMacPreviewData.model(), dark: dark)
        try await render("detail", ThisMacPreviewData.model(), selected: running, dark: dark)

        let cancelling = ThisMacPreviewData.model()
        await cancelling.cancel(try XCTUnwrap(cancelling.board.row(running))) { _ in }
        try await render("abbruch-laeuft", cancelling, selected: running, dark: dark)

        // The server and the runner confirmed: the job is cancelled and no run is open any more.
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let agents = ThisMacPreviewData.agents()
        let done = model(menu, agents: agents)
        await done.loadMac()
        await done.cancel(try XCTUnwrap(done.board.row(running))) { _ in }
        menu.answer = ThisMacPreviewData.snapshot(runs: false)
        agents.jobs = [ThisMacPreviewData.job(running, 0, "cancelled", "Anmeldung: Lesebreite für Formulare")]
        await done.loadMac()
        XCTAssertEqual(done.board.row(running)?.cancel, .confirmed)
        try await render("abgebrochen", done, selected: running, dark: dark)

        try await render("angehalten", ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["pausedSince"] = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-600))
        }), dark: dark)
        try await render("speicher-voll", ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["diskLevel"] = "rot"; $0["diskFreeGB"] = 9
        }, agents: ThisMacPreviewData.agents([ThisMacPreviewData.job(UUID(), 3, "queued", "Statistik: Ladezeit prüfen", project: "Dashboard")])), dark: dark)

        let offline = ThisMacPreviewData.agents()
        offline.offline = true
        try await render("offline", ThisMacPreviewData.model(agents: offline), dark: dark)

        try await render("einrichten", ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["runner"] = ["paired": false, "runs": [Any]()]
        }, agents: ThisMacPreviewData.agents([])), dark: dark)
        try await render("leer", ThisMacPreviewData.model(ThisMacPreviewData.snapshot(runs: false), agents: ThisMacPreviewData.agents([])), dark: dark)
        let loading = ThisMacPreviewData.agents([])
        loading.loaded = false
        try await render("laedt", ThisMacPreviewData.model(agents: loading), dark: dark)

        let silent = model(Menu(), installation: .stopped(URL(fileURLWithPath: "/Applications/Todolino Waechter.app")))
        await silent.loadMac()
        try await render("menueleiste-laeuft-nicht", silent, dark: dark)

        let restricted = ThisMacPreviewData.agents([])
        restricted.forbidden = true
        try await render("nur-ansehen", ThisMacPreviewData.model(ThisMacPreviewData.snapshot(runs: false), agents: restricted), dark: dark)

        try await render("ordner", ThisMacPreviewData.model(), tab: .folders, dark: dark)
        try await render("verlauf", ThisMacPreviewData.model(), tab: .history, dark: dark)
        try await render("einstellungen", ThisMacPreviewData.model(), tab: .settings, dark: dark)
        try await render("schmal", ThisMacPreviewData.model(), dark: dark, width: 390)
        try await snapshot("abbrechen-frage", ThisMacCancelConfirm(back: {}, confirm: {}), size: NSSize(width: 360, height: 190), dark: dark)
    }

    private func render(_ name: String, _ model: ThisMacModel, tab: ThisMacTab = .jobs, selected: UUID? = nil,
                        dark: Bool, width: CGFloat = 900) async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let view = NavigationStack { ThisMacView(model: model, tab: tab, selected: selected, live: false) }
            .environment(app)
        try await snapshot(name, view, size: NSSize(width: width, height: 660), dark: dark)
    }

    private func snapshot(_ name: String, _ content: some View, size: NSSize, dark: Bool) async throws {
        let view = content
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
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(350))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = "\(dark ? "dunkel" : "hell")-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
