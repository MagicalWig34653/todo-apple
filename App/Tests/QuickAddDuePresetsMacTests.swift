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

    // MARK: Selection (acceptance findings B1 to B3)

    private let calendar = Calendar.current

    private func day(_ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testOnSundayOnlyThePickedPresetIsSelected() {
        let sunday = day(27, 12), monday = day(28, 9)
        XCTAssertEqual(DuePreset.highlighted(for: monday, picked: .nextWeek, now: sunday), [.nextWeek])
        XCTAssertEqual(DuePreset.highlighted(for: monday, picked: .tomorrow, now: sunday), [.tomorrow])
        XCTAssertEqual(DuePreset.highlighted(for: monday, picked: nil, now: sunday), [.tomorrow])
    }

    func testAnOwnTimeOnNextMondayIsNotAPreset() {
        let tuesday = day(22, 12)
        XCTAssertEqual(DuePreset.highlighted(for: day(28, 15), picked: nil, now: tuesday), [])
        XCTAssertEqual(DuePreset.highlighted(for: day(28), picked: nil, now: tuesday), [.nextWeek], "a date without a time")
        XCTAssertEqual(DuePreset.highlighted(for: day(28, 9), picked: nil, now: tuesday), [.nextWeek])
    }

    func testThePickedChipIsMarkedSelectedForAccessibility() async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let host = NSHostingView(rootView: QuickAddSheet(projectID: nil, dueDate: nil).environment(app).environment(TaskMeta()))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 480, height: 420),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(500))
        let title = String(localized: "due.nextWeek")
        func chip() throws -> NSObject {
            try XCTUnwrap(nodes(host).first { value($0, "accessibilityRole") as? String == "AXButton" && value($0, "accessibilityLabel") as? String == title })
        }
        func selected() throws -> Bool { (try chip().value(forKey: "accessibilitySelected") as? Bool) ?? false }
        XCTAssertFalse(try selected())
        _ = try chip().perform(NSSelectorFromString("accessibilityPerformPress"))
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(try selected(), "the picked chip says it is selected")
    }

    private func value(_ object: NSObject, _ name: String) -> Any? {
        object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil
    }

    private func texts(_ root: NSObject) -> [String] {
        nodes(root).flatMap { node in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value(node, $0) as? String } }
            .filter { !$0.isEmpty }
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
}
