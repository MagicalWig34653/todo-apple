import TodoCore
import XCTest
@testable import TodoApp

/// Card BD823DC0: a message that arrives in an open project or card conversation is announced to VoiceOver, like in the PWA
/// (`ChatConversation.svelte`, `chat-live`). The real models against a stub server; the announcement itself is captured.
@MainActor
final class ChatAnnouncementMacTests: XCTestCase {
    private let pid = UUID(), card = UUID(), me = UUID(), bob = UUID()
    private var app: AppModel!
    private var said: [String] = []

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://announce.invalid"
        app.announce = { [unowned self] in said.append($0) }
        DeployStub.answer("questions", "[]")
    }

    override func tearDown() async throws { DeployStub.reset() }

    private func comments(_ bodies: [(UUID, String)], extra: String) {
        let list = bodies.map { #"{"id":"\#(UUID(uuidString: "00000000-0000-0000-0000-\#(String(format: "%012d", $0.1.count))")!)","authorID":"\#($0.0)","authorName":"Bob","body":"\#($0.1)","version":1,\#(extra)}"# }
        DeployStub.answer("comments", "[\(list.joined(separator: ","))]")
    }

    func testProjectConversationAnnouncesNewMessages() async throws {
        let model = ChatConversationModel(projectID: pid, key: "project")
        comments([(bob, "a")], extra: #""projectID":"\#(pid)""#)
        await model.load(app)
        XCTAssertEqual(model.messages.count, 1)
        XCTAssertEqual(said, [], "what is there when the conversation opens is not announced")
        comments([(bob, "a"), (bob, "bb")], extra: #""projectID":"\#(pid)""#)
        await model.load(app)
        XCTAssertEqual(said, ["Neue Nachricht von Bob"])
        await model.load(app)
        XCTAssertEqual(said.count, 1, "a reload without news stays silent")
    }

    func testCardConversationAnnouncesNewMessages() async throws {
        let model = ConversationModel(taskID: card, thread: .task)
        comments([], extra: "")
        await model.load(app)
        comments([(bob, "a"), (bob, "bb")], extra: #""taskID":"\#(card)""#)
        await model.refresh(app)
        XCTAssertEqual(said, ["2 neue Nachrichten"])
    }

    /// The card conversation of the tab "Chat" reads card comments through the other model.
    func testCardConversationInTheChatTabAnnouncesNewMessages() async throws {
        let model = ChatConversationModel(projectID: pid, key: "task:\(card.uuidString)")
        comments([], extra: "")
        await model.load(app)
        comments([(bob, "a")], extra: #""taskID":"\#(card)""#)
        await model.load(app)
        XCTAssertEqual(said, ["Neue Nachricht von Bob"])
    }
}
