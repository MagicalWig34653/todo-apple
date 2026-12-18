import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

/// Card 224C30DA (B): the line under a task title (agent, priority, due date, subtasks, labels, project) is one component
/// for the list and the board. `TODO_TOUR_OUT=<folder>` writes pictures of both uses as PNG (light and dark).
@MainActor
final class TaskMetaLineMacTests: XCTestCase {
    private let label = TaskLabel(id: UUID(), name: "Haushalt")
    private let app = AppModel(session: URLSession(configuration: .ephemeral), tokenStoreForServer: { _ in InMemoryTokenStore() })
    private let due = Date(timeIntervalSince1970: 1_800_000_000)
    private func line(agent: TaskAgentState? = nil, priority: Int = 0, done: Bool = false, due: Date? = nil,
                      subtasks: (done: Int, total: Int)? = nil, labels: [TaskLabel] = [], project: Project? = nil) -> TaskMetaLine {
        TaskMetaLine(agent: agent, priority: priority, isDone: done, due: due, recurring: false, subtasks: subtasks, labels: labels, project: project)
    }

    func testEmptyLineShowsNothing() {
        XCTAssertFalse(line().hasContent)
    }

    func testEveryFeatureAloneShowsTheLine() {
        XCTAssertTrue(line(agent: .question).hasContent)
        XCTAssertTrue(line(priority: 3).hasContent)
        XCTAssertTrue(line(due: due).hasContent)
        XCTAssertTrue(line(subtasks: (1, 2)).hasContent)
        XCTAssertTrue(line(labels: [label]).hasContent)
        XCTAssertTrue(line(project: Project(id: UUID(), parentID: nil, name: "Haus", version: 1)).hasContent)
    }

    func testPriorityOfADoneTaskIsHidden() {
        XCTAssertFalse(line(priority: 3, done: true).hasContent)
        XCTAssertEqual(TaskMetaLine.priorityText(3), "P1")
        XCTAssertEqual(TaskMetaLine.priorityText(1), "P3")
    }

    func testBothUsesRenderLightAndDark() throws {
        for dark in [false, true] {
            for (name, project) in [("liste", Project(id: UUID(), parentID: nil, name: "Haus", version: 1)), ("board", nil)] as [(String, Project?)] {
                let view = line(agent: .running, priority: 3, due: due, subtasks: (1, 3), labels: [label], project: project)
                    .environment(app).environment(TaskMeta()).environment(\.locale, Locale(identifier: "de_DE")).frame(width: 340, height: 40, alignment: .leading).padding(8)
                    .background(Color.canvasRaised)
                let host = NSHostingView(rootView: AnyView(view))
                let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 356, height: 56), styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.contentView = host; window.orderBack(nil)
                host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                XCTAssertGreaterThan(png.count, 500)
                if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] {
                    try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: "\(out)/metazeile-\(name)-\(dark ? "dunkel" : "hell").png"))
                }
                window.close()
            }
        }
    }
}
