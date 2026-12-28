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

    /// iOS mutes haptics while the microphone records unless the session asks for them (finding of card 622FE789).
    func testRecordingKeepsHaptics() throws {
        final class Session: HapticCapableSession {
            var allowed: Bool?
            func setAllowHapticsAndSystemSoundsDuringRecording(_ value: Bool) throws { allowed = value }
        }
        let session = Session()
        VoiceRecorder.keepHaptics(session)
        XCTAssertEqual(session.allowed, true)
    }

    /// VoiceOver sees nothing of the row under the finger: what became of a voice message is spoken.
    func testWhatBecameOfAVoiceMessageIsAnnounced() {
        let app = AppModel(), brain = BrainModel()
        var said: [String] = []
        app.announce = { said.append($0) }
        XCTAssertEqual(brain.reportDelivery(sent: true, app), "talk.sent")
        XCTAssertEqual(brain.reportDelivery(sent: false, app), "talk.failed")
        brain.show(hint: "brain.hint.cancelled", app)
        brain.show(hint: "brain.hint.tooShort", app)
        XCTAssertEqual(brain.hintKey, "brain.hint.tooShort")
        let german = ["talk.sent", "talk.failed", "brain.hint.cancelled", "brain.hint.tooShort"].map { german($0) }
        XCTAssertEqual(said, german)
    }

    /// "Reduce Motion": the glyph of a live call holds still.
    func testCallGlyphHoldsStillWithReducedMotion() {
        XCTAssertTrue(Breathing.runs(active: true, reduceMotion: false))
        XCTAssertFalse(Breathing.runs(active: true, reduceMotion: true))
        XCTAssertFalse(Breathing.runs(active: false, reduceMotion: false))
    }

    private func german(_ key: String) -> String {
        Bundle.main.path(forResource: "de", ofType: "lproj").flatMap(Bundle.init(path:))?.localizedString(forKey: key, value: nil, table: nil) ?? ""
    }

    /// The same word as in the web app (`appearance.mode.system`).
    func testFollowingTheDeviceIsCalledAutomatic() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(german.localizedString(forKey: "settings.appearance.system", value: nil, table: nil), "Automatisch")
    }

    /// The bar builds its key from an interpolated duration, so the catalogue needs the placeholder in the key.
    func testRecordingRowHasAGermanText() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(german.localizedString(forKey: "talk.recording %@", value: nil, table: nil), "Aufnahme %@")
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

    /// Toddler colours with Display P3 (card B381F508). Red text and the talk key rim stay in sRGB.
    func testToddlerColoursUseTheApprovedValues() throws {
        func check(_ name: String, dark: Bool, _ space: NSColorSpace, _ expected: [Double]) throws {
            let color = try XCTUnwrap(NSColor(named: name), name)
            var actual: [Double] = []
            NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                XCTAssertEqual(color.usingType(.componentBased)?.colorSpace, space, "colour space of \(name) dark=\(dark)")
                let c = color.usingColorSpace(space)!
                actual = [c.redComponent, c.greenComponent, c.blueComponent].map { Double($0) }
            }
            for (a, e) in zip(actual, expected) { XCTAssertEqual(a, e, accuracy: 0.002, "\(name) dark=\(dark): \(actual)") }
        }
        func p3(_ name: String, dark: Bool, _ r: Double, _ g: Double, _ b: Double) throws {
            try check(name, dark: dark, .displayP3, [r, g, b])
        }
        func srgb(_ name: String, dark: Bool, _ hex: Int) throws {
            try check(name, dark: dark, .sRGB, [hex >> 16, hex >> 8 & 0xFF, hex & 0xFF].map { Double($0) / 255 })
        }
        for dark in [false, true] {
            try p3("Brand", dark: dark, 0.979, 0.401, 0.006)
            try p3("AccentColor", dark: dark, 0.979, 0.401, 0.006)
            try p3("TalkTop", dark: dark, 1.000, 0.549, 0.251)
            try p3("TalkBottom", dark: dark, 0.917, 0.326, 0.005)
            try srgb("TalkRim", dark: dark, 0x9A3603)
            try p3("Signal", dark: dark, 0.994, 0.783, 0.008)
        }
        try p3("StatusDone", dark: false, 0.195, 0.516, 0.290)
        try p3("StatusDone", dark: true, 0.303, 0.693, 0.423)
        try p3("StatusWaiting", dark: true, 0.994, 0.783, 0.008)
        try p3("DueToday", dark: true, 0.994, 0.783, 0.008)
        try p3("StatusAlarm", dark: false, 0.622, 0.003, 0.112)
        try p3("StatusAlarm", dark: true, 0.819, 0.008, 0.193)
        try srgb("DueOverdue", dark: false, 0x8C0F20)
        try srgb("DueOverdue", dark: true, 0xFF7A80)
        // The ink on alarm red surfaces.
        for dark in [false, true] {
            XCTAssertGreaterThanOrEqual(ratio(try rgb("OnStatus", dark: dark), try rgb("StatusAlarm", dark: dark)), 4.5)
            for surface in ["Canvas", "CanvasRaised"] {
                XCTAssertGreaterThanOrEqual(ratio(try rgb("DueOverdue", dark: dark), try rgb(surface, dark: dark)), 4.5, "red text on \(surface) dark=\(dark)")
            }
        }
    }

    /// Green writing in the light designs is the dark green of the web app (`--ok`, card B381F508). Dots, marks and the dark
    /// design keep the Toddler green.
    func testGreenWritingIsDarkInTheLightDesigns() throws {
        let web = [0x0C, 0x5C, 0x30].map { Double($0) / 255 }
        for (a, e) in zip(try rgb("DoneText", dark: false), web) { XCTAssertEqual(a, e, accuracy: 0.002) }
        XCTAssertEqual(try rgb("DoneText", dark: true), try rgb("StatusDone", dark: true), "dark stays as approved")
        for (suffix, dark) in [("", false), ("Cream", false), ("", true)] {
            for surface in ["Canvas", "CanvasRaised"] {
                let ground = try rgb(surface + suffix, dark: dark)
                // Status chips and banners write on a light tint (10-11 %) of the dot colour.
                let tint = zip(try rgb("StatusDone", dark: dark), ground).map { 0.11 * $0 + 0.89 * $1 }
                for (name, under) in [("surface", ground), ("tint", tint)] {
                    let value = ratio(try rgb("DoneText", dark: dark), under)
                    print("contrast DoneText on \(name) \(surface)\(suffix) dark=\(dark): \(String(format: "%.2f", value))")
                    XCTAssertGreaterThanOrEqual(value, 4.5, "green writing on \(name) \(surface)\(suffix) dark=\(dark)")
                }
            }
        }
        XCTAssertEqual(Color.statusDone.asText, .doneText)
        XCTAssertEqual(Color.dueOverdue.asText, .dueOverdue)
    }

    func testRedStatusDotsUseAlarmRed() {
        XCTAssertEqual(Color.dueOverdue.asDot, .statusAlarm)
        XCTAssertEqual(Color.statusDone.asDot, .statusDone)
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
