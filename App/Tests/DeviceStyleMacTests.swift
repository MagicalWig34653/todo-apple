import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card 622FE789: the device look. Haptics are asked for by event in one place, and the tones keep their contrast in
/// grey (standard light), cream and dark.
@MainActor final class DeviceStyleMacTests: XCTestCase {
    func testHapticEventsGoThroughTheCenter() {
        let center = HapticCenter.shared
        for (event, feedback) in [(Haptics.keyDown, SensoryFeedback.impact(flexibility: .rigid, intensity: 0.8)),
                                  (Haptics.keyUp, .impact(weight: .light, intensity: 0.5)),
                                  (Haptics.check, .impact(flexibility: .rigid, intensity: 1)),
                                  (Haptics.talkStart, .impact(weight: .heavy, intensity: 1))] {
            let before = center.tick
            event()
            XCTAssertEqual(center.tick, before + 1)
            XCTAssertEqual(center.feedback, feedback)
        }
    }

    func testSendingIsADoubleClick() async throws {
        let center = HapticCenter.shared
        let before = center.tick
        Haptics.talkSent()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(center.tick, before + 2)
    }

    private func rgb(_ name: String, dark: Bool) throws -> [Double] {
        let color = try XCTUnwrap(NSColor(named: name), name)
        var out: [Double] = []
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let c = color.usingColorSpace(.sRGB)!
            out = [c.redComponent, c.greenComponent, c.blueComponent].map { Double($0) }
        }
        return out
    }

    private func ratio(_ a: [Double], _ b: [Double]) -> Double {
        func luminance(_ c: [Double]) -> Double {
            let l = c.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    func testTonesKeepTheirContrast() throws {
        for (suffix, dark) in [("", false), ("Cream", false), ("", true)] {
            for surface in ["Canvas", "CanvasRaised"] {
                let ground = try rgb(surface + suffix, dark: dark)
                XCTAssertGreaterThanOrEqual(ratio(try rgb("TextSecondary", dark: dark), ground), 4.5, "secondary text on \(surface)\(suffix) dark=\(dark)")
                // WCAG 1.4.11: the rim of an empty check key is the only thing that shows it is a control.
                XCTAssertGreaterThanOrEqual(ratio(try rgb("CheckRim", dark: dark), ground), 3, "check key on \(surface)\(suffix) dark=\(dark)")
            }
        }
        for dark in [false, true] {
            XCTAssertGreaterThanOrEqual(ratio(try rgb("PrimaryKeyText", dark: dark), try rgb("PrimaryKeyTop", dark: dark)), 4.5)
            XCTAssertGreaterThanOrEqual(ratio(try rgb("SignalInk", dark: dark), try rgb("Signal", dark: dark)), 4.5)
        }
    }

    func testCreamSwitchesTheSurfaces() {
        let model = AppModel()
        let old = model.colorScheme
        defer { model.colorScheme = old }
        model.colorScheme = .light
        let grey = Color.canvas
        model.colorScheme = .cream
        XCTAssertNotEqual(Color.canvas, grey)
        XCTAssertEqual(ColorSchemeChoice.cream.swiftUI, .light)
    }
}
