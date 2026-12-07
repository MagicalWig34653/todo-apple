import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card 652BCAD4 on the Mac: the real `SidebarList` with sample data in a window that is never shown. The selected row is
/// drawn as in the focused front window (`isEmphasized`), the strongest system highlight there is. Pictures (light and
/// dark) are attached to the result. Not covered: the server round trip and a real click.
@MainActor
final class SidebarSelectionMacTests: XCTestCase {
    private let garden = UUID(), web = UUID(), sport = UUID()
    private let size = NSSize(width: 300, height: 900)

    func testLight() async throws { try await run(dark: false) }
    func testDark() async throws { try await run(dark: true) }

    private func run(dark: Bool) async throws {
        let look = dark ? "dunkel" : "hell"
        let model = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        model.serverURL = ""
        model.projects = [Project(id: garden, parentID: nil, name: "Gartenhaus", version: 1),
                          Project(id: web, parentID: nil, name: "Website-Relaunch", version: 1),
                          Project(id: sport, parentID: nil, name: "Sport", version: 1)]
        model.tasks = [garden, garden, garden, web].map { TodoTask(id: UUID(), projectID: $0, title: "Aufgabe") }
        let ground = dark ? AttentionPalette.selectedDark : AttentionPalette.selectedLight

        try summary(model, blocking: 1)
        model.selection = .feed
        try await picture(model, dark: dark, ground: ground, "mac-\(look)-1-offen-fuerdich-blockierend-ausgewaehlt")
        model.selection = .project(garden)
        try await picture(model, dark: dark, ground: ground, "mac-\(look)-2-projekt-blockierend-ausgewaehlt")

        try summary(model, blocking: 0)
        model.selection = .feed
        try await picture(model, dark: dark, ground: ground, "mac-\(look)-3-beantwortet-fuerdich-ohne-blockierung-ausgewaehlt")
        model.selection = .project(garden)
        try await picture(model, dark: dark, ground: ground, "mac-\(look)-4-beantwortet-projekt-ausgewaehlt")

        model.attentionStale = true
        try await picture(model, dark: dark, ground: ground, "mac-\(look)-5-zahlen-nicht-aktuell")
    }

    /// The system highlight is off: the arrow keys must still move the selection (and with it the grey ground).
    func testArrowKeyMovesSelection() async throws {
        let model = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        model.serverURL = ""
        model.selection = .feed
        let host = NSHostingView(rootView: SidebarList(linking: false).environment(model).environment(TaskMeta())
            .frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .seconds(1))
        let table = try XCTUnwrap(find(host), "sidebar table")
        window.makeFirstResponder(table)
        let down = String(UnicodeScalar(NSDownArrowFunctionKey)!)
        table.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.numericPad, .function], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: down, charactersIgnoringModifiers: down, isARepeat: false, keyCode: 125)))
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(model.selection, .tasks, "Down from \"Für dich\" selects \"Aufgaben\" (sidebar order since the rebuild step 1)")
    }

    private func summary(_ model: AppModel, blocking: Int) throws {
        let questions = 2 + blocking
        let json = """
        {"running":0,"question":0,"review":0,"ready":0,"blocked":0,"done":0,"backlog":0,"openQuestions":\(questions),
        "pendingReviews":1,"features":0,"activeAgents":0,"concerningByProject":[
        {"projectID":"\(garden)","questions":\(1 + blocking),"reviews":1,"blocking":\(blocking)},
        {"projectID":"\(web)","questions":1,"reviews":0,"blocking":0}]}
        """
        model.commandSummary = try JSONDecoder().decode(CommandSummary.self, from: Data(json.utf8))
    }

    private func picture(_ model: AppModel, dark: Bool, ground: UInt32, _ name: String) async throws {
        let host = NSHostingView(rootView: SidebarList(linking: false)
            .environment(model).environment(TaskMeta()).tint(.brand)
            .environment(\.controlActiveState, .key)
            .frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .seconds(1))
        let table = try XCTUnwrap(find(host), "sidebar table")
        XCTAssertGreaterThanOrEqual(table.selectedRow, 0, "\(name): a row is selected")
        let row = try XCTUnwrap(table.rowView(atRow: table.selectedRow, makeIfNecessary: true))
        row.isEmphasized = true
        row.needsDisplay = true
        try await Task.sleep(for: .milliseconds(500))
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), "no picture")
        host.cacheDisplay(in: host.bounds, to: rep)
        let attachment = XCTAttachment(data: try captioned(rep, name: name, dark: dark, row: host.convert(row.bounds, from: row), host: host),
                                       uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        // Left edge of the selected row, inside its highlight and before the icon.
        let frame = host.convert(row.bounds, from: row)
        let scale = CGFloat(rep.pixelsWide) / host.bounds.width
        let y = host.isFlipped ? frame.midY : host.bounds.height - frame.midY
        // Raw samples: `colorAt` converts the colour space and shifts dark greys.
        var pixel = [Int](repeating: 0, count: 5)
        rep.getPixel(&pixel, atX: Int((frame.minX + 14) * scale), y: Int(y * scale))
        let got = Array(pixel[0..<3])
        let want = [16, 8, 0].map { Int((ground >> UInt32($0)) & 0xFF) }
        print("\(name): selected row ground \(got), expected \(want)")
        for (g, w) in zip(got, want) { XCTAssertEqual(g, w, accuracy: 8, "\(name): ground \(got), expected \(want)") }
    }

    /// Picture for the card: says that it is the Mac and what to check, with a frame around the selected row.
    private func captioned(_ rep: NSBitmapImageRep, name: String, dark: Bool, row: NSRect, host: NSView) throws -> Data {
        let check = ["-1-": "„Für dich“ ausgewählt, eine Frage blockiert: rote Pille deutlich, Zeile grau.",
                     "-2-": "Gartenhaus ausgewählt: blockierende Pille stärker als die blaue, Aufgabenzahl lesbar.",
                     "-3-": "Nach der Antwort: „Für dich“ ausgewählt, nichts Rotes an der Zeile.",
                     "-4-": "Nach der Antwort: Gartenhaus nur noch blau, Aufgabenzahl lesbar.",
                     "-5-": "Über den Projekten: „Zahlen nicht aktuell · Neu laden“."].first { name.contains($0.key) }?.value ?? ""
        let text = NSAttributedString(string: "Mac-Seitenleiste, \(dark ? "dunkel" : "hell")\nHier prüfen: \(check)",
                                      attributes: [.font: NSFont.boldSystemFont(ofSize: 13), .foregroundColor: NSColor.black])
        let head: CGFloat = 80
        let full = NSSize(width: size.width, height: size.height + head)
        let out = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(full.width * 2), pixelsHigh: Int(full.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        out.size = full
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
        (dark ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.97, alpha: 1)).setFill()
        NSRect(origin: .zero, size: full).fill()
        rep.draw(in: NSRect(origin: .zero, size: size))
        NSColor(red: 1, green: 0.93, blue: 0.55, alpha: 1).setFill()
        NSRect(x: 0, y: size.height, width: size.width, height: head).fill()
        text.draw(with: NSRect(x: 10, y: size.height + 6, width: size.width - 20, height: head - 12), options: .usesLineFragmentOrigin)
        if !name.contains("-5-") {
            let y = host.isFlipped ? size.height - row.maxY : row.minY
            NSColor.systemGreen.setStroke()
            let path = NSBezierPath(roundedRect: NSRect(x: 3, y: y - 2, width: size.width - 6, height: row.height + 4), xRadius: 10, yRadius: 10)
            path.lineWidth = 3
            path.stroke()
        }
        return try XCTUnwrap(out.representation(using: .png, properties: [:]))
    }

    private func find(_ view: NSView) -> NSTableView? {
        (view as? NSTableView) ?? view.subviews.lazy.compactMap { self.find($0) }.first
    }
}
