import XCTest
import TodoCore
@testable import TodoApp

/// Card 60774370: ⌘N preselects the project that is open, also while its overview is shown. The full path through the
/// menu and the server is `scripts/mac-window-e2e.sh --cmd-n`.
@MainActor
final class OpenProjectMacTests: XCTestCase {
    func testProjectPageAndOverviewNameTheProjectOtherScreensDoNot() {
        let model = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let id = UUID()
        model.selection = .project(id)
        XCTAssertEqual(model.openProjectID, id)
        model.selection = .projectCommandCenter(id)
        XCTAssertEqual(model.openProjectID, id)
        model.selection = .today
        XCTAssertNil(model.openProjectID)
        model.selection = .commandCenter
        XCTAssertNil(model.openProjectID)
    }
}
