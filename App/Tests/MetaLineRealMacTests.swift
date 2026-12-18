import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card 6A354909: pictures of the real `TaskRow` (list) and `BoardCard` (board) with a full, an empty and a done task, light and
/// dark, normal and largest type. Run before and after the refactor with `TODO_META_PREFIX=vorher|nachher`; the pictures
/// must be identical. Needs `TEST_RUNNER_TODO_TOUR_OUT=<folder>` and `ENABLE_APP_SANDBOX=NO`.
@MainActor
final class MetaLineRealMacTests: XCTestCase {
    func testListAndBoardLookTheSame() async throws {
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        let prefix = ProcessInfo.processInfo.environment["TODO_META_PREFIX"] ?? "nachher"
        let app = AppModel(session: URLSession(configuration: .ephemeral), tokenStoreForServer: { _ in InMemoryTokenStore() })
        let pid = UUID(uuidString: "6A354909-EB39-4CE2-A92C-FE7882016C5C")!
        app.projects = [Project(id: pid, parentID: nil, name: "Haus", version: 1)]
        let full = TodoTask(id: UUID(), projectID: pid, title: "Steuererklärung abgeben", description: "Belege sortieren", status: "in_progress")
        let empty = TodoTask(id: UUID(), projectID: pid, title: "Ohne Angaben", status: "open")
        let done = TodoTask(id: UUID(), projectID: pid, title: "Erledigt mit Angaben", status: "done")
        let meta = TaskMeta()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let label = TaskLabel(id: UUID(), name: "Haushalt")
        meta.overlay.planning[full.id] = PlanningData(dueAt: due, priority: 3)
        meta.overlay.planning[done.id] = PlanningData(dueAt: due, priority: 2)
        meta.overlay.namedAdds[full.id] = [label.name]
        meta.overlay.namedAdds[done.id] = [label.name]
        let board = BoardModel(projectID: pid)
        let column = BoardColumn(id: nil, key: "open", name: "Offen", position: 0, tasks: [])
        for (kind, width) in [("liste", 390.0), ("board", 300.0)] {
            for (size, sizeName) in [(DynamicTypeSize.large, "normal"), (.accessibility5, "gross")] {
                for dark in [false, true] {
                    let tasks = [full, empty, done]
                    let stack = VStack(alignment: .leading, spacing: 12) {
                        ForEach(tasks) { task in
                            if kind == "liste" { TaskRow(task: task) } else { BoardCard(task: task, board: board, column: column) }
                        }
                    }
                    .environment(app).environment(meta).environment(\.locale, Locale(identifier: "de_DE"))
                    .environment(\.dynamicTypeSize, size).tint(.brand)
                    .frame(width: width).padding(8).background(Color.canvasRaised)
                    let host = NSHostingView(rootView: AnyView(stack))
                    let height: CGFloat = size == .large ? 330 : 1500
                    let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: width + 16, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    window.contentView = host; window.orderBack(nil)
                    try await Task.sleep(for: .milliseconds(300))
                    host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
                    let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: rep)
                    let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: "\(out)/\(prefix)-\(kind)-\(sizeName)-\(dark ? "dunkel" : "hell").png"))
                    window.close()
                }
            }
        }
    }
}
