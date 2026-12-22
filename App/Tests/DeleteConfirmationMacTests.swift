import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card 0149A439 on the Mac: the delete question is a sheet on the window; "Abbrechen" sends nothing, "Löschen" deletes.
/// Real views in a window off screen. Every path on the iPhone against the real backend: `DeleteConfirmationUITests`.
@MainActor
final class DeleteConfirmationMacTests: XCTestCase {
    private var app: AppModel!
    private let pid = UUID(), tid = UUID()
    private var windows: [NSWindow] = []
    private var task: TodoTask { TodoTask(id: tid, projectID: pid, title: "Kartons besorgen", status: "open") }
    private var project: Project { Project(id: pid, parentID: nil, name: "Umzug", version: 1) }

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://delete.invalid"
        app.user = try JSONDecoder().decode(User.self, from: Data(#"{"id":"\#(UUID())","displayName":"Admin","isAdmin":true}"#.utf8))
        app.projects = [project]
        app.tasks = [task]
    }

    override func tearDown() async throws {
        windows.forEach { window in
            if let sheet = window.attachedSheet { window.endSheet(sheet) }
            window.close()
        }
        windows = []
        DeployStub.reset()
    }

    /// The row's "Löschen" action (VoiceOver, same state as context menu and swipe) asks, and only "Löschen" deletes.
    func testTaskRowAsksBeforeDeleting() async throws {
        let window = show(TaskRow(task: task))
        let question = String(localized: "delete.confirm.task \(task.title)")
        try await answer(window, question, with: "cancel") { try await self.pressRowDelete(window) }
        XCTAssertFalse(DeployStub.asked(tid.uuidString), "Abbrechen sends nothing")
        XCTAssertEqual(app.tasks.map(\.id), [tid], "Abbrechen keeps the task")

        DeployStub.answer(tid.uuidString, "", status: 204)
        try await answer(window, question, with: "delete.confirm.button") { try await self.pressRowDelete(window) }
        try await wait("task deleted") { DeployStub.asked(self.tid.uuidString) && self.app.tasks.isEmpty }
    }

    func testProjectQuestionNamesTheProjectAndCancelKeepsIt() async throws {
        let question = String(localized: "delete.confirm.project \(project.name)")
        try await answer(show(Harness(pending: .project(project))), question, with: "cancel") {}
        XCTAssertFalse(DeployStub.asked(pid.uuidString), "Abbrechen sends nothing")

        DeployStub.answer(pid.uuidString, "", status: 204)
        try await answer(show(Harness(pending: .project(project))), question, with: "delete.confirm.button") {}
        try await wait("project deleted") { DeployStub.asked(self.pid.uuidString) }
    }

    // MARK: Helpers

    private struct Harness: View {
        @State var pending: PendingDelete?
        var body: some View { Text(verbatim: "Umzug").deleteConfirmation($pending) }
    }

    private func show(_ view: some View) -> NSWindow {
        let host = NSHostingView(rootView: view.environment(app).environment(TaskMeta())
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 640, height: 400),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        // SwiftUI builds its accessibility tree only for an assistive client and a window in the window list (off screen).
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        windows.append(window)
        return window
    }

    private func wait(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<50 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(condition(), what)
    }

    private func answer(_ window: NSWindow, _ question: String, with key: String.LocalizationValue,
                        ask: () async throws -> Void) async throws {
        try await ask()
        try await wait("question shown") { window.attachedSheet != nil }
        let content = try XCTUnwrap(window.attachedSheet?.contentView)
        let texts = views(content).compactMap { ($0 as? NSTextField)?.stringValue }
        XCTAssertTrue(texts.contains(question), "question, got \(texts)")
        if let sheet = window.attachedSheet { try await picture(sheet, question.hasPrefix("Projekt") ? "project" : "task") }
        let title = String(localized: key)
        let button = try XCTUnwrap(views(content).compactMap { $0 as? NSButton }.first { $0.title == title }, title)
        button.performClick(nil)
        try await wait("question closed") { window.attachedSheet == nil }
        try await Task.sleep(for: .milliseconds(500))
    }

    /// Pictures of the sheet for the card, light and dark, only with `TODO_SHOTS=1`; into the sandbox's temporary folder.
    private func picture(_ sheet: NSWindow, _ name: String) async throws {
        guard ProcessInfo.processInfo.environment["TODO_SHOTS"] == "1", let view = sheet.contentView?.superview else { return }
        print("shots: \(FileManager.default.temporaryDirectory.path)")
        for (look, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            sheet.appearance = NSAppearance(named: appearance)
            try await Task.sleep(for: .milliseconds(500))
            let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            // The sheet's glass is not drawn off screen: lay the content on the window colour of the same appearance.
            let image = NSImage(size: view.bounds.size, flipped: false) { rect in
                NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance { NSColor.windowBackgroundColor.setFill(); rect.fill() }
                rep.draw(in: rect)
                return true
            }
            let flat = try XCTUnwrap(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
            try flat.representation(using: .png, properties: [:])?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("mac-\(name)-\(look).png"))
        }
    }

    private func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap(views) }

    private func pressRowDelete(_ window: NSWindow) async throws {
        let title = String(localized: "task.delete")
        var action: NSAccessibilityCustomAction?
        var seen = Set<ObjectIdentifier>()
        func walk(_ object: NSObject, _ depth: Int) {
            guard action == nil, depth < 60, seen.insert(ObjectIdentifier(object)).inserted else { return }
            let actions = value(object, "accessibilityCustomActions") as? [NSAccessibilityCustomAction]
            action = actions?.first { $0.name == title }
            for child in (value(object, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
            for child in (object as? NSView)?.subviews ?? [] { walk(child, depth + 1) }
        }
        for _ in 0..<50 where action == nil {
            seen = []
            if let host = window.contentView { walk(host, 0) }
            try await Task.sleep(for: .milliseconds(100))
        }
        let found = try XCTUnwrap(action, "row action \(title)")
        if let handler = found.handler { _ = handler() } else if let target = found.target, let selector = found.selector {
            _ = target.perform(selector)
        }
    }

    private func value(_ object: NSObject, _ name: String) -> Any? {
        object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil
    }
}
