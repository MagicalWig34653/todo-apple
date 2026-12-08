import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card E0BAE513: the real `BundleCard` of "Für dich" on the Mac in each of its states, drawn offscreen (nothing appears on
/// screen). With `TODO_TOUR_OUT=<dir>` the pictures are written there.
@MainActor
final class DeletionBundleStatesMacTests: XCTestCase {
    private let bundle = ConfirmationBundle(
        key: "k", tool: "delete_comment", projectID: UUID(), projectName: "Website Relaunch", taskID: UUID(), taskTitle: "Preisseite",
        agentLabel: "Claude Code", reason: "Überholte Hinweise, der gültige Stand steht an der Karte.",
        expiresAt: Date(timeIntervalSince1970: 1_797_340_000),
        items: ["Entwurf 1 verworfen, siehe neuen Stand.", "Doppelt gepostet.", "Veraltete Preisliste vom Oktober."]
            .map { ConfirmationBundle.Item(id: UUID(), name: $0, createdAt: nil) })

    func testStatesLight() throws { try states(dark: false) }
    func testStatesDark() throws { try states(dark: true) }

    private func states(dark: Bool) throws {
        try shot("1-buendel", dark, "eine Karte für drei Löschanträge, ein Tipp entscheidet", card())
        try shot("2-liste", dark, "mit Haken wird entschieden, ohne Haken bleibt offen", card(expanded: true, deselected: [bundle.items[1].id]))
        try shot("3-laeuft", dark, "Knöpfe gesperrt, solange der Server arbeitet", card(busy: true))
        try shot("4-erfolg", dark, "was gelöscht wurde, bleibt auf der Karte stehen",
                 card(outcome: BundleOutcome(decision: .confirm, done: 3, failed: 0, codes: [])))
        try shot("5-teilerfolg", dark, "2 sind gelöscht, 1 ist noch offen",
                 card(outcome: BundleOutcome(decision: .confirm, done: 2, failed: 1, codes: ["server_error"]), stillOpen: 1))
        try shot("6-serverfehler", dark, "der ganze Aufruf scheiterte, die Karte sagt, was zu tun ist",
                 card(error: BundleRules.serverFailure(APIError.server(status: 500, reason: nil))))
    }

    private func card(outcome: BundleOutcome? = nil, stillOpen: Int = 0, busy: Bool = false, error: BundleText? = nil,
                      expanded: Bool = false, deselected: Set<UUID> = []) -> BundleCard {
        BundleCard(bundle: bundle, outcome: outcome, stillOpen: stillOpen, busy: busy, error: error,
                   expanded: .constant(expanded), deselected: .constant(deselected)) { _ in }
    }

    private func shot(_ name: String, _ dark: Bool, _ check: String, _ card: BundleCard) throws {
        let look = dark ? "dunkel" : "hell"
        let page = VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Hier prüfen (Mac, \(look)): \(check)").font(.system(size: 13, weight: .bold)).foregroundStyle(.black)
                .padding(8).frame(maxWidth: .infinity, alignment: .leading).background(Color.yellow)
            card.padding(16).background(Color.canvas)
        }
        .frame(width: 560)
        .environment(\.controlActiveState, .key)
        let host = NSHostingView(rootView: page)
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 560, height: 600), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(host.bounds.height, 100, "\(name): the card is drawn")
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
            try png.write(to: URL(fileURLWithPath: out).appendingPathComponent("mac-\(look)-\(name).png"))
        }
        window.contentView = nil
    }
}
