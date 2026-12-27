import XCTest
@testable import TodoApp
@testable import TodoCore

/// Card C5E985D4: a card opened again stands complete in its first frame, before anything is awaited.
@MainActor
final class CardSnapshotTests: XCTestCase {
    func testAReopenedCardHasItsContentBeforeAnyRead() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let task = TodoTask(id: UUID(), projectID: UUID(), title: "Card", description: "")
        let first = TaskDetailModel(task: task)
        first.subtasks = [TodoTask(id: UUID(), projectID: task.projectID, title: "Sub", description: "")]
        first.ready = true
        first.keep(app)

        let second = TaskDetailModel(task: task)
        second.restore(app)
        XCTAssertTrue(second.ready)
        XCTAssertEqual(second.subtasks, first.subtasks)
    }

    func testACardThatNeverShowedContentIsNotKept() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let task = TodoTask(id: UUID(), projectID: UUID(), title: "Card", description: "")
        TaskDetailModel(task: task).keep(app)
        let again = TaskDetailModel(task: task)
        again.restore(app)
        XCTAssertFalse(again.ready)
    }
}
