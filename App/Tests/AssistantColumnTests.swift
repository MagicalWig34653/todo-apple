import XCTest
import TodoCore
@testable import TodoApp

/// Chat 10b App: the assistant and the open task share the right column of iPad and Mac, and a notification of the
/// assistant opens exactly its conversation (7B4DCABF).
@MainActor
final class AssistantColumnTests: XCTestCase {
    private let project = UUID()

    private func app() -> AppModel {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = ""
        return app
    }

    private func task(_ title: String) -> TodoTask { TodoTask(id: UUID(), projectID: project, title: title) }

    func testCardOpenedOverTheColumnComesAsSheetAndGivesTheCoveredCardBack() {
        let app = app()
        let covered = task("Chat sichtbarer machen"), other = task("Mockups fürs Handy")
        app.path = [covered]
        app.toggleAssistant()
        XCTAssertNil(app.cardOverAssistant, "the covered card stays hidden behind the assistant")
        app.path = [other]
        XCTAssertEqual(app.cardOverAssistant?.id, other.id)
        app.closeDetailSheet(compact: false)
        XCTAssertEqual(app.path.map(\.id), [covered.id])
        XCTAssertTrue(app.assistant.isOpen, "closing the sheet keeps the conversation")
        app.toggleAssistant()
        XCTAssertFalse(app.assistant.isOpen)
        XCTAssertEqual(app.path.map(\.id), [covered.id], "the column shows the card again")
    }

    func testWithoutCoveredCardClosingTheSheetLeavesNothingOpen() {
        let app = app()
        app.toggleAssistant()
        app.path = [task("Mockups fürs Handy")]
        app.closeDetailSheet(compact: false)
        XCTAssertTrue(app.path.isEmpty)
        XCTAssertTrue(app.assistant.isOpen)
    }

    func testAnswerNotificationOpensItsConversation() {
        let app = app()
        let conversation = UUID()
        app.path = [task("Chat sichtbarer machen")]
        app.open(PushLink.assistant(conversationID: conversation, subjectID: UUID()))
        XCTAssertTrue(app.assistant.isOpen)
        XCTAssertEqual(app.assistant.conversationID, conversation)
        XCTAssertTrue(app.path.isEmpty)
    }
}
