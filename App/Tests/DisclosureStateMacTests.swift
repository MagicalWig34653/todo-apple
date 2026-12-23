import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card C98E4DD3: the two disclosure buttons "Erledigt" (project page) and "Aktivität" (card window) name their state for
/// VoiceOver, not only through the rotated chevron. Real views in a window off screen, read through the accessibility tree.
/// The same on the iPhone against the real backend: `DisclosureStateUITests`.
@MainActor
final class DisclosureStateMacTests: XCTestCase {
    private var app: AppModel!
    private let pid = UUID(), tid = UUID()
    private var windows: [NSWindow] = []
    private let open = String(localized: "now.block.expanded"), closed = String(localized: "now.block.collapsed")

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://disclosure.invalid"
        app.user = try JSONDecoder().decode(User.self, from: Data(#"{"id":"\#(UUID())","displayName":"Admin","isAdmin":true}"#.utf8))
        app.projects = [Project(id: pid, parentID: nil, name: "Umzug", version: 1)]
        app.tasks = [TodoTask(id: tid, projectID: pid, title: "Kartons besorgen", status: "done")]
    }

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        windows = []
        DeployStub.reset()
    }

    func testCompletedSaysWhetherItIsOpen() async throws {
        app.displayPrefs[pid] = ProjectDisplayPrefs(projectID: pid, showCompleted: false)
        let host = show(ProjectView(projectID: pid))
        let title = String(localized: "task.completed")
        try await expect(host, title, closed)
        try await press(host, title)
        try await expect(host, title, open)
        try await press(host, title)
        try await expect(host, title, closed)
    }

    /// "Erledigte anzeigen" only decides the starting state: the button still folds and unfolds the section.
    func testCompletedFoldsAndUnfoldsWhenTheViewShowsCompletedTasks() async throws {
        app.displayPrefs[pid] = ProjectDisplayPrefs(projectID: pid, showCompleted: true)   // the default
        let host = show(ProjectView(projectID: pid))
        let title = String(localized: "task.completed")
        try await expect(host, title, open)
        try await press(host, title)
        try await expect(host, title, closed)
        try await press(host, title)
        try await expect(host, title, open)
    }

    /// Changing the setting while the page is open wins over an earlier tap.
    func testSwitchingShowCompletedAppliesAfterATap() async throws {
        app.displayPrefs[pid] = ProjectDisplayPrefs(projectID: pid, showCompleted: false)
        let host = show(ProjectView(projectID: pid))
        let title = String(localized: "task.completed")
        try await expect(host, title, closed)
        try await press(host, title)
        try await expect(host, title, open)
        try await press(host, title)
        try await expect(host, title, closed)
        app.displayPrefs[pid] = ProjectDisplayPrefs(projectID: pid, showCompleted: true)
        try await expect(host, title, open)
    }

    func testActivitySaysWhetherItIsOpen() async throws {
        // The card window shows the activity only after planning, attachments and labels were read.
        let task = String(decoding: try JSONEncoder().encode(app.tasks[0]), as: UTF8.self)
        let planning = String(decoding: try JSONEncoder().encode(PlanningData()), as: UTF8.self)
        DeployStub.answer(tid.uuidString, #"{"task":\#(task),"planning":\#(planning)}"#)
        DeployStub.answer("attachments", "[]")
        DeployStub.answer("labels", #"{"items":[]}"#)
        DeployStub.answer("activity", #"{"items":[{"id":"\#(UUID())","sequence":1,"actorType":"Person","actorID":"\#(UUID())","actorName":"Alice","kind":"task.status_changed"}]}"#)
        let host = show(TaskDetailView(task: app.tasks[0]))
        let title = String(localized: "task.activity")
        try await expect(host, title, closed)
        try await press(host, title)
        try await expect(host, title, open)
    }

    // MARK: Helpers

    private func show(_ view: some View) -> NSView {
        let host = NSHostingView(rootView: NavigationStack { view }.environment(app).environment(TaskMeta())
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 640, height: 1400),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        // SwiftUI builds its accessibility tree only for an assistive client and a window in the window list (off screen).
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        windows.append(window)
        return host
    }

    private func value(_ object: NSObject, _ name: String) -> Any? {
        object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil
    }

    private func buttons(_ root: NSObject) -> [NSObject] {
        var found: [NSObject] = [], seen = Set<ObjectIdentifier>()
        func walk(_ object: NSObject, _ depth: Int) {
            guard depth < 60, seen.insert(ObjectIdentifier(object)).inserted else { return }
            if value(object, "accessibilityRole") as? String == "AXButton" { found.append(object) }
            for child in (value(object, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
            for child in (object as? NSView)?.subviews ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found
    }

    private func texts(_ object: NSObject) -> [String] {
        ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value(object, $0) as? String }.filter { !$0.isEmpty }
    }

    private func disclosure(_ host: NSView, _ title: String) -> NSObject? {
        // By name only: the finished task's checkbox says "Erledigt" as its value.
        buttons(host).first { button in ["accessibilityLabel", "accessibilityTitle"].contains { (value(button, $0) as? String)?.hasPrefix(title) == true } }
    }

    private func expect(_ host: NSView, _ title: String, _ state: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        var last: [String] = []
        for _ in 0..<50 {
            host.layoutSubtreeIfNeeded()
            if let button = disclosure(host, title) {
                last = texts(button)
                if value(button, "accessibilityValue") as? String == state { return }
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("\(title): expected value \(state), got \(last); buttons \(buttons(host).map(texts))", file: file, line: line)
    }

    private func press(_ host: NSView, _ title: String) async throws {
        let button = try XCTUnwrap(disclosure(host, title), "\(title) not found")
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
        try await Task.sleep(for: .milliseconds(500))
    }
}
