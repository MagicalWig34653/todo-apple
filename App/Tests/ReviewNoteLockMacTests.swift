import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card 05B87E9E on the Mac: the real `ReviewDecisionView` in a window off screen. The note field is opened through the
/// accessibility press, text goes through the field editor, Return goes to the window as a key event. Nothing is shown on the
/// desktop. Pictures (light and dark, locked and active, wide and narrow) are attached to the result.
/// Not covered: the server round trip (the closures are recorded) and keyboard focus in a key window.
@MainActor
final class ReviewNoteLockMacTests: XCTestCase {
    private var decisions: [(ReviewDecision, String?)] = []
    private var chosen: [String] = []

    private let accept = String(localized: "cc.review.accept")
    private let requestChanges = String(localized: "cc.review.requestChanges")
    private let send = String(localized: "cc.review.sendChanges")
    private let cancel = String(localized: "cancel")
    private let hint = "Mit Text: Änderungen anfordern"

    func testTextLocksAcceptLight() async throws { try await run(dark: false) }
    func testTextLocksAcceptDark() async throws { try await run(dark: true) }

    private func run(dark: Bool) async throws {
        let look = dark ? "dunkel" : "hell"
        // A narrow column and a wide one: the buttons wrap instead of being squeezed.
        for (width, size) in [(CGFloat(520), "breit"), (CGFloat(280), "schmal")] {
            decisions = []
            let stage = makeStage(ReviewDecisionView(summary: "Texte sind eingebaut und getestet.", requestedBy: "Claude", requestedAt: nil,
                                                     busy: false, onDecision: { [self] in decisions.append(($0, $1)) }),
                                  width: width, dark: dark)
            try await press(stage, requestChanges)
            _ = try await element(stage, accept, enabled: true)
            try await assertGone(stage, hint)
            try picture(stage, "mac-\(look)-\(size)-1-vorher")

            try await type(stage, "Bitte noch ändern")
            let locked = try await element(stage, accept, enabled: false)
            _ = try await element(stage, hint)
            try picture(stage, "mac-\(look)-\(size)-2-waehrend")

            // Press on the locked button, Return and Command-Return: nothing is decided.
            locked.press()
            pressReturn(stage.window, [])
            pressReturn(stage.window, .command)
            try await Task.sleep(for: .milliseconds(500))
            XCTAssertTrue(decisions.isEmpty, "nothing decided with text: \(decisions)")

            try await type(stage, "   ")
            _ = try await element(stage, accept, enabled: true)
            try await assertGone(stage, hint)
            try await type(stage, "a")
            _ = try await element(stage, accept, enabled: false)
            try await type(stage, "")
            _ = try await element(stage, accept, enabled: true)
            try await assertGone(stage, hint)
            try picture(stage, "mac-\(look)-\(size)-3-nachher")

            // Cancel discards the text.
            try await type(stage, "Verworfen")
            try await press(stage, cancel)
            _ = try await element(stage, accept, enabled: true)
            XCTAssertNil(noteField(stage.host), "field closed")
            try await press(stage, requestChanges)
            _ = try await element(stage, accept, enabled: true)
            let reopened = try XCTUnwrap(noteField(stage.host), "field reopened")
            XCTAssertEqual(reopened.stringValue, "", "the text is gone")

            // Active accept decides; the text goes only as a change request.
            try await press(stage, accept)
            XCTAssertEqual(decisions.map { $0.0 }, [.accept])
            try await type(stage, "Bitte mit Test")
            try await press(stage, send)
            XCTAssertEqual(decisions.map { $0.0 }, [.accept, .requestChanges])
            XCTAssertEqual(decisions.last?.1, "Bitte mit Test")
            stage.window.close()
        }
    }

    func testVariantsCannotBeChosenWithText() async throws {
        let variants = [ReviewVariant(id: "a", label: "Erster Weg"), ReviewVariant(id: "b", label: "Zweiter Weg")]
        let stage = makeStage(ReviewDecisionView(summary: "Bitte wählen.", requestedBy: "Claude", requestedAt: nil, variants: variants, busy: false,
                                                 onDecision: { [self] in decisions.append(($0, $1)) }, onChoose: { [self] in chosen.append($0) }),
                              width: 520, dark: false)
        try await press(stage, requestChanges)
        try await type(stage, "Beides nicht")
        let offered = elements(stage.host).filter { $0.enabled && $0.texts.contains { $0.hasPrefix("Wählen") } }
        XCTAssertTrue(offered.isEmpty, "no active choice with text")
        pressReturn(stage.window, [])
        pressReturn(stage.window, .command)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(chosen.isEmpty && decisions.isEmpty)
        try await press(stage, cancel)
        try await press(stage, requestChanges)
        XCTAssertEqual(try XCTUnwrap(noteField(stage.host)).stringValue, "", "the text is gone")
        stage.window.close()
    }

    // MARK: Helpers

    private struct Stage { let window: NSWindow; let host: NSView }
    private struct Element {
        let object: NSObject; let texts: [String]; let enabled: Bool
        @MainActor func press() { _ = object.perform(Selector(("accessibilityPerformPress"))) }
    }

    private func makeStage(_ view: some View, width: CGFloat, dark: Bool) -> Stage {
        let size = NSSize(width: width, height: 480)
        let host = NSHostingView(rootView: ScrollView { view.padding(Space.l) }.background(Color.canvas)
            .environment(AppModel()).frame(width: size.width, height: size.height)
            // The off-screen window is never key; draw the controls as in the front window.
            .environment(\.controlActiveState, .key))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        // SwiftUI builds its accessibility tree only for an assistive client and a window in the window list (off screen).
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        return Stage(window: window, host: host)
    }

    private func elements(_ root: NSObject) -> [Element] {
        var found: [Element] = []
        func walk(_ object: NSObject, _ depth: Int) {
            guard depth < 30 else { return }
            func get(_ name: String) -> Any? { object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil }
            // SwiftUI's accessibility nodes answer the selectors without adopting the whole AppKit protocol.
            if object is NSAccessibilityElementProtocol, object.responds(to: Selector(("isAccessibilityEnabled"))) {
                let texts = ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { get($0) as? String }
                found.append(Element(object: object, texts: texts, enabled: (object.value(forKey: "accessibilityEnabled") as? Bool) ?? false))
            }
            for child in (get("accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found
    }

    /// The first element with that text (and, if asked, that state); waits for the view to settle.
    private func element(_ stage: Stage, _ text: String, enabled: Bool? = nil, file: StaticString = #filePath, line: UInt = #line) async throws -> Element {
        var seen: [Element] = []
        for _ in 0..<40 {
            stage.host.layoutSubtreeIfNeeded()
            seen = elements(stage.host)
            if let hit = seen.first(where: { $0.texts.contains(text) && (enabled == nil || $0.enabled == enabled) }) { return hit }
            try await Task.sleep(for: .milliseconds(100))
        }
        return try XCTUnwrap(nil as Element?, "'\(text)' (enabled \(String(describing: enabled))) not found in \(seen.map { "\($0.texts) \($0.enabled)" })",
                             file: file, line: line)
    }

    private func assertGone(_ stage: Stage, _ text: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<30 {
            stage.host.layoutSubtreeIfNeeded()
            if !elements(stage.host).contains(where: { $0.texts.contains(text) }) { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("'\(text)' still there", file: file, line: line)
    }

    private func press(_ stage: Stage, _ text: String) async throws {
        try await element(stage, text, enabled: true).press()
        try await Task.sleep(for: .milliseconds(400))
        stage.host.layoutSubtreeIfNeeded()
    }

    private func noteField(_ view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap { self.noteField($0) }.first
    }

    /// Replaces the content of the note field through its field editor, like typing.
    private func type(_ stage: Stage, _ text: String) async throws {
        let field = try XCTUnwrap(noteField(stage.host), "note field")
        XCTAssertTrue(stage.window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView, "field editor")
        editor.insertText(text, replacementRange: NSRange(location: 0, length: (editor.string as NSString).length))
        try await Task.sleep(for: .milliseconds(400))
        stage.host.layoutSubtreeIfNeeded()
    }

    private func pressReturn(_ window: NSWindow, _ modifiers: NSEvent.ModifierFlags) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                                           isARepeat: false, keyCode: 36) else { return XCTFail("no key event") }
        if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
    }

    private func picture(_ stage: Stage, _ name: String) throws {
        let view = stage.host
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds), "no picture")
        view.cacheDisplay(in: view.bounds, to: rep)
        let attachment = XCTAttachment(data: try XCTUnwrap(rep.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
