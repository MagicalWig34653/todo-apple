import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card 1EFDA6B6: quick add offers the same due presets as the task window.
@MainActor
final class QuickAddDuePresetsMacTests: XCTestCase {
    func testQuickAddOffersTheSamePresetsAsTheTaskWindow() async throws {
        let expected = ["due.today", "due.tomorrow", "due.weekend", "due.nextWeek"].map { String(localized: String.LocalizationValue($0)) }
        for (dark, size) in [(false, DynamicTypeSize.large), (true, .large), (false, .accessibility5), (true, .accessibility5)] {
            let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
            let host = NSHostingView(rootView: QuickAddSheet(projectID: nil, dueDate: nil)
                .environment(app).environment(TaskMeta()).environment(\.dynamicTypeSize, size))
            host.sizingOptions = []
            let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 480, height: size.isAccessibilitySize ? 760 : 420),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
            window.orderBack(nil)
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(500))
            host.layoutSubtreeIfNeeded()

            let found = texts(host)
            XCTAssertEqual(expected.filter { !found.contains($0) }, [], "missing chips; texts: \(found)")

            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
                let name = "mac-quickadd-\(dark ? "dark" : "light")\(size.isAccessibilitySize ? "-ax5" : "").png"
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
            }
        }
    }

    private func texts(_ root: NSObject) -> [String] {
        var found: [String] = [], seen: Set<ObjectIdentifier> = []
        func value(_ object: NSObject, _ name: String) -> Any? {
            object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil
        }
        func walk(_ object: NSObject, _ depth: Int) {
            guard depth < 60, seen.insert(ObjectIdentifier(object)).inserted else { return }
            found += ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value(object, $0) as? String }
            for child in (value(object, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
            for child in (object as? NSView)?.subviews ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found.filter { !$0.isEmpty }
    }
}
