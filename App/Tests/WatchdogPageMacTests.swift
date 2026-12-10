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

    private func shot(_ name: String, _ state: WatchdogPanelState, dark: Bool, compact: Bool,
                      largeText: Bool = false, model: AgentsModel? = nil) async throws {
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
    }
}
