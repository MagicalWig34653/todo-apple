import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

@MainActor
final class WatchdogPageMacTests: XCTestCase {
    func testLight() async throws { try await capture(dark: false) }
    func testDark() async throws { try await capture(dark: true) }

    func testClassifiesLegacyAndCompatibleAppsWithoutOpeningThem() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }

        func bundle(name: String, protocolVersion: Int?) throws -> URL {
            let url = root.appendingPathComponent(name + ".app")
            let contents = url.appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            var info: [String: Any] = ["CFBundleIdentifier": "de.linolaske.waechter", "CFBundlePackageType": "APPL"]
            if let protocolVersion { info["WatchdogProtocolVersion"] = protocolVersion }
            let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try plist.write(to: contents.appendingPathComponent("Info.plist"))
            return url
        }

        let old = try bundle(name: "old", protocolVersion: nil)
        let updated = try bundle(name: "updated", protocolVersion: 2)
        XCTAssertEqual(WatchdogInstallation.classify(url: nil, running: false), .missing)
        XCTAssertEqual(WatchdogInstallation.classify(url: old, running: true), .outdated)
        XCTAssertEqual(WatchdogInstallation.classify(url: updated, running: false), .stopped(updated))
        XCTAssertEqual(WatchdogInstallation.classify(url: updated, running: true), .running)
    }

    /// Fehler- und Veraltet-Anzeige müssen nach einem gelungenen Einlesen verschwinden (Abnahme f-9ad78411, Upload-Tor).
    func testErrorAndStaleAnnouncementsVanishAfterSuccessfulRefresh() async throws {
        for dark in [false, true] {
            try await sequence("error", dark: dark) { now in
                (first: nil, firstInstallation: .running, last: WatchdogStatus(health: .green, checkedAt: now.addingTimeInterval(-120)))
            } assertBefore: { state in
                guard case .unavailable(.running, let last?) = state else { return XCTFail("\(state)") }
                XCTAssertEqual(last.health, .green)
            }
            try await sequence("stale", dark: dark) { now in
                (first: WatchdogStatus(health: .unknown, checkedAt: now.addingTimeInterval(-3600), reason: .stale),
                 firstInstallation: .running, last: nil)
            } assertBefore: { state in
                guard case .available(let status) = state else { return XCTFail("\(state)") }
                XCTAssertEqual(status.health, .unknown)
                XCTAssertEqual(status.reason, .stale)
            }
        }
    }

    private func sequence(
        _ name: String, dark: Bool,
        script: (Date) -> (first: WatchdogStatus?, firstInstallation: WatchdogInstallation, last: WatchdogStatus?),
        assertBefore: (WatchdogPanelState) -> Void
    ) async throws {
        let now = Date()
        let plan = script(now)
        let reader = ScriptedReader()
        let panel = WatchdogPanel(installation: { plan.firstInstallation }, reader: { _ in try await reader.read() })

        if let seed = plan.last {
            reader.result = seed
            await panel.load(.status)
        }
        reader.result = plan.first
        await panel.load(.refresh)
        assertBefore(panel.state)
        let before = try await shot("seq-\(name)-1-vorher", panel.state, dark: dark, compact: false)

        reader.hold = true
        reader.result = WatchdogStatus(health: .green, checkedAt: now)
        let loading = Task { await panel.load(.refresh) }
        while !reader.waiting { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(panel.state.isLoading)
        let during = try await shot("seq-\(name)-2-waehrend", panel.state, dark: dark, compact: false)
        reader.release()
        await loading.value

        guard case .available(let fresh) = panel.state else { return XCTFail("\(panel.state)") }
        XCTAssertEqual(fresh.health, .green)
        XCTAssertEqual(fresh.reason, WatchdogStatus.Reason.none)
        let after = try await shot("seq-\(name)-3-nachher", panel.state, dark: dark, compact: false)
        XCTAssertEqual(Set([before, during, after]).count, 3, "Bildfolge \(name) muss drei verschiedene Bilder zeigen")
    }

    private func capture(dark: Bool) async throws {
        let currentTime = Date()
        let oldTime = currentTime.addingTimeInterval(-120)
        let previous = WatchdogStatus(health: .green, checkedAt: oldTime)
        let services = URL(fileURLWithPath: "/Applications/Todolino Waechter.app")
        let states: [(String, WatchdogPanelState)] = [
            ("initial", .loading(nil)),
            ("before", .available(previous)),
            ("refreshing", .loading(previous)),
            ("after", .available(WatchdogStatus(health: .red, checkedAt: currentTime, reason: .disk))),
            ("warning", .available(WatchdogStatus(health: .yellow, checkedAt: currentTime, reason: .disk))),
            ("stale", .available(WatchdogStatus(health: .unknown, checkedAt: currentTime.addingTimeInterval(-3600), reason: .stale))),
            ("missing", .unavailable(.missing, nil)),
            ("outdated", .unavailable(.outdated, nil)),
            ("stopped", .unavailable(.stopped(services), nil)),
            ("last", .unavailable(.running, previous)),
        ]
        for (name, state) in states {
            try await shot(name, state, dark: dark, compact: false)
        }
        let stopped = WatchdogPanelState.unavailable(.stopped(services), previous)
        try await shot("stopped-compact", stopped, dark: dark, compact: true)
        try await shot("stopped-large", stopped, dark: dark, compact: true, largeText: true)

        let offline = ServerPreviewData.agents
        offline.offline = true
        try await shot("server-offline", .available(previous), dark: dark, compact: false, model: offline)

        let restricted = ServerPreviewData.agents
        restricted.forbidden = true
        restricted.jobs = []
        try await shot("server-role", .available(previous), dark: dark, compact: false, model: restricted)
    }

    @discardableResult
    private func shot(_ name: String, _ state: WatchdogPanelState, dark: Bool, compact: Bool,
                      largeText: Bool = false, model: AgentsModel? = nil) async throws -> Data {
        let size = NSSize(width: compact ? 390 : 1280, height: compact ? 790 : 470)
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let data = model ?? ServerPreviewData.agents
        let view = NavigationStack { AgentsView(model: data) }
            .environment(app)
            .environment(\.watchdogSnapshot, state)
            .environment(\.locale, Locale(identifier: "de_DE"))
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
            .dynamicTypeSize(largeText ? .accessibility5 : .large)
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
        let filename = "\(dark ? "dark" : "light")-\(name)"
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = filename
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(rep.size.width, size.width, accuracy: 1)
        return png
    }
}

@MainActor
private final class ScriptedReader {
    var result: WatchdogStatus?
    var hold = false
    private(set) var waiting = false
    private var gate: CheckedContinuation<Void, Never>?

    func read() async throws -> WatchdogStatus {
        if hold {
            waiting = true
            await withCheckedContinuation { gate = $0 }
            waiting = false
            hold = false
        }
        guard let result else { throw WatchdogConnection.ConnectionError.unavailable }
        return result
    }

    func release() { gate?.resume(); gate = nil }
}
