import XCTest
import TodoCore
@testable import TodoApp

/// A server that is first unreachable, then there: the real `APIClient` and `URLSession`, only the network is switched.
final class OutboxAppProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var online = false
    /// Status of the POST while online (201 = stored).
    nonisolated(unsafe) static var postStatus = 201
    nonisolated(unsafe) static var postAttempts = 0
    /// `reason` of the error body while the POST is turned down.
    nonisolated(unsafe) static var postReason = "forbidden"
    /// Idempotency keys of the stored messages.
    nonisolated(unsafe) static var stored: [String] = []

    static func reset() { online = false; postStatus = 201; postReason = "forbidden"; postAttempts = 0; stored = [] }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let isPost = request.httpMethod == "POST"
        if isPost { Self.postAttempts += 1 }
        guard Self.online else { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        var status = 200
        var body = "[]"
        if isPost {
            status = Self.postStatus
            if status == 201 {
                Self.stored.append(request.value(forHTTPHeaderField: "Idempotency-Key") ?? "")
                body = #"{"id":"\#(UUID())","projectID":"\#(UUID())","authorID":"\#(UUID())","body":"Hallo","version":1}"#
            } else { body = #"{"error":true,"reason":"\#(Self.postReason)"}"# }
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// Abnahme f-f5d4c9d7, Nachforderung 1: „Wartet auf Verbindung · wird von selbst gesendet“ und „Nachrichten werden gesendet, sobald du
/// wieder online bist“ müssen stimmen. Ohne Netz geschriebene Nachrichten gehen von selbst raus; der Hinweis „Keine Verbindung“ gehört
/// zum Zustand „kein Netz“, nicht erst zu einem gescheiterten Senden.
@MainActor
final class ChatOutboxMacTests: XCTestCase {
    private var app: AppModel!

    override func setUp() async throws {
        OutboxAppProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OutboxAppProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://outbox.invalid"
    }

    override func tearDown() async throws { OutboxAppProtocol.reset() }

    private func waitUntil(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<250 { if condition() { return }; try await Task.sleep(for: .milliseconds(20)) }
        XCTFail("not reached in time: \(what)")
    }

    func testMessageWrittenOfflineIsSentByItselfWhenTheNetworkReturns() async throws {
        let model = ChatConversationModel(projectID: UUID(), key: ChatThread.projectKey, retryDelays: [.milliseconds(20)])
        await model.send("Hallo", app)
        XCTAssertEqual(model.outbox.map(\.state), [.failed], "no network: waiting")
        XCTAssertTrue(model.offline, "the state \"kein Netz\" is known, the hint belongs to it")
        let key = try XCTUnwrap(model.outbox.first).id.uuidString

        OutboxAppProtocol.online = true
        try await waitUntil("outbox empty") { model.outbox.isEmpty }
        XCTAssertEqual(OutboxAppProtocol.stored, [key], "stored once, with the key of the first attempt")
        XCTAssertNotNil(model.lastSent)
        XCTAssertFalse(model.offline)
    }

    /// A message the server turned down is not tried again by itself: "Erneut senden" stays the person's choice.
    func testRejectedMessageIsNotRetriedByItself() async throws {
        OutboxAppProtocol.online = true
        OutboxAppProtocol.postStatus = 403
        let model = ChatConversationModel(projectID: UUID(), key: ChatThread.projectKey, retryDelays: [.milliseconds(10)])
        await model.send("Hallo", app)
        guard case .rejected = try XCTUnwrap(model.outbox.first).state else { return XCTFail("not rejected: \(model.outbox)") }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(OutboxAppProtocol.postAttempts, 1)
        XCTAssertFalse(model.offline)
    }

    /// Reading fails while the messages are already there: the conversation says "no connection" and keeps the messages.
    func testLostNetworkWhileReadingShowsTheOfflineStateAndKeepsTheMessages() async throws {
        let model = ChatConversationModel(projectID: UUID(), key: ChatThread.projectKey, retryDelays: [.milliseconds(20)])
        model.messages = [ChatMessage(id: UUID(), authorID: UUID(), authorName: "Bob", isAgent: false, agentName: nil, body: "Hi", createdAt: Date())]
        await model.load(app)
        XCTAssertTrue(model.offline)
        XCTAssertFalse(model.loadFailed, "the messages stay on the screen")
        XCTAssertEqual(model.messages.count, 1)
        OutboxAppProtocol.online = true
        await model.load(app)
        XCTAssertFalse(model.offline)
    }

    /// Abnahme Nachprüfung 1, Nit 4: 409 `role_already_granted` says "Die Anfrage konnte nicht gesendet werden" although nothing failed.
    func testRoleAlreadyGrantedIsNoFailure() async throws {
        OutboxAppProtocol.online = true
        OutboxAppProtocol.postStatus = 409
        OutboxAppProtocol.postReason = "role_already_granted"
        let chat = ProjectChatModel(projectID: UUID())
        await chat.requestRole(.comment, app)
        XCTAssertFalse(chat.roleAskFailed, "nothing failed: the person has the role")
        XCTAssertTrue(chat.roleAlreadyThere)
        XCTAssertNil(chat.roleAsked, "no request is open")
    }

    /// Any other error stays a failure.
    func testOtherRoleRequestErrorsStayFailures() async throws {
        OutboxAppProtocol.online = true
        OutboxAppProtocol.postStatus = 403
        let chat = ProjectChatModel(projectID: UUID())
        await chat.requestRole(.comment, app)
        XCTAssertTrue(chat.roleAskFailed)
        XCTAssertFalse(chat.roleAlreadyThere)
    }
}
