import XCTest
import TodoCore
@testable import TodoApp

/// Card 14B4D9C5 (L1) on the Mac: a tapped chat notification goes through the same `PushResponseAction` and `AppModel.open`
/// as on the iPhone. The real model, no stand-ins; the screen reads `projectChatRequest` / `chatConversationRequest`.
@MainActor
final class ChatPushMacTests: XCTestCase {
    private let pid = UUID()

    private func app() -> AppModel {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.projects = [Project(id: pid, parentID: nil, name: "Garten", version: 1)]
        return app
    }

    private func tap(_ app: AppModel, projectID: UUID?) {
        var info: [AnyHashable: Any] = ["kind": "chat", "aps": ["category": "TODO_CHAT"]]
        if let projectID { info["projectID"] = projectID.uuidString }
        guard case .open(let link) = PushResponseAction.resolve(actionIdentifier: PushIdentifiers.systemDefault, payload: PushPayload(userInfo: info)) else {
            return XCTFail("a chat notification has to open something")
        }
        app.open(link)
    }

    func testChatTapOpensTheProjectChatConversation() {
        let app = app()
        tap(app, projectID: pid)
        XCTAssertEqual(app.selection, .project(pid))
        XCTAssertEqual(app.projectChatRequest, pid, "chat tab")
        XCTAssertEqual(app.chatConversationRequest, ChatConversationRequest(projectID: pid, key: ChatThread.projectKey), "the conversation itself")
        XCTAssertNil(app.noticeKey)
    }

    func testChatTapForAnUnknownProjectSaysSo() {
        let app = app()
        tap(app, projectID: UUID())
        XCTAssertEqual(app.noticeKey, "notice.chatPushMissing")
        XCTAssertEqual(app.selection, .projects)
        XCTAssertNil(app.chatConversationRequest)
    }

    func testChatTapWithoutAProjectOpensForYou() {
        let app = app()
        tap(app, projectID: nil)
        XCTAssertEqual(app.selection, .feed)
        XCTAssertNil(app.noticeKey)
    }
}
