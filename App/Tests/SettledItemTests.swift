import XCTest
@testable import TodoApp
@testable import TodoCore

/// Card C5E985D4: what was dealt with stays hidden against older lists, but not against a server that still has it open.
@MainActor
final class SettledItemTests: XCTestCase {
    func testOnlyALaterListThatStillHasTheItemShowsItAgain() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let id = UUID()
        app.settle(id)
        app.reconcile(open: [id], requestedAt: Date())
        XCTAssertTrue(app.isSettled(id), "a list asked for right after the answer may be older than the send")
        app.reconcile(open: [], requestedAt: Date().addingTimeInterval(120))
        XCTAssertTrue(app.isSettled(id), "the server no longer lists it")
        app.reconcile(open: [id], requestedAt: Date().addingTimeInterval(120))
        XCTAssertFalse(app.isSettled(id), "open again on the server, for example after an undo on another device")
    }

    func testASecondVisitOfTheOverviewHasContentBeforeItsFirstFrame() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let options = CommandCenterModel.options(projectID: nil, mode: CommandCenterModel.storedMode, sort: .attention)
        app.commandSnapshots[options] = CommandSnapshot(center: CommandCenter(
            generatedAt: Date(), scope: "account", projectID: nil, view: "kanban", summary: CommandSummary(), lanes: [],
            items: nil, total: nil, updates: [], builds: []), questions: [])
        let screen = CommandCenterModel(projectID: nil)
        screen.seed(app)
        XCTAssertNotNil(screen.data)
    }
}
