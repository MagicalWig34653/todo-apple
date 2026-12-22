import XCTest
@testable import TodoCore

/// Who may use the assistant (card 5EFACBBD, `/v1/admin/assistant-access`, contracts/assistant-chat.yaml).
final class AssistantAccountsTests: XCTestCase {
    private var client: APIClient!
    private let lino = UUID(), vaty = UUID(), mara = UUID()

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let store = InMemoryTokenStore()
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func reply(_ status: Int, _ body: String) {
        MockURLProtocol.handler = { _ in (status, Data(body.utf8)) }
    }

    private var last: (String?, String?) { (MockURLProtocol.seen.last?.httpMethod, MockURLProtocol.seen.last?.url?.path) }

    func testReadsTheAccountListFromTheAdminOverview() async throws {
        reply(200, #"{"accounts":[{"userID":"\#(lino)","name":"Lino"},{"userID":"\#(vaty)","name":"Vaty"}],"requests":[],"runners":[]}"#)
        let accounts = try await client.assistantAccounts()
        XCTAssertEqual(last.0, "GET")
        XCTAssertEqual(last.1, "/v1/admin/assistant-access")
        XCTAssertEqual(accounts, [AssistantAccount(userID: lino, name: "Lino"), AssistantAccount(userID: vaty, name: "Vaty")])
    }

    func testAddsAnAccount() async throws {
        reply(200, #"{"userID":"\#(vaty)","name":"Vaty"}"#)
        try await client.addAssistantAccount(vaty)
        XCTAssertEqual(last.0, "PUT")
        XCTAssertEqual(last.1, "/v1/admin/assistant-access/accounts/\(vaty.uuidString)")
    }

    func testRemovesAnAccount() async throws {
        reply(204, "")
        try await client.removeAssistantAccount(vaty)
        XCTAssertEqual(last.0, "DELETE")
        XCTAssertEqual(last.1, "/v1/admin/assistant-access/accounts/\(vaty.uuidString)")
    }

    func testOffersOnlyActiveAccountsThatAreNotOnTheList() async throws {
        reply(200, #"""
        [{"id":"\#(vaty)","displayName":"Vaty","isAdmin":false,"status":"active"},
         {"id":"\#(lino)","displayName":"Lino","isAdmin":true,"status":"active"},
         {"id":"\#(mara)","displayName":"mara","isAdmin":false,"status":"active"},
         {"id":"\#(UUID())","displayName":"Gone","isAdmin":false,"status":"disabled"},
         {"id":"\#(UUID())","displayName":"Deleted","isAdmin":false,"status":"anonymized"}]
        """#)
        let users = try await client.adminAccounts()
        XCTAssertEqual(last.1, "/v1/admin/users")
        let candidates = users.candidates(without: [AssistantAccount(userID: lino, name: "Lino")])
        XCTAssertEqual(candidates.map(\.name), ["mara", "Vaty"])
    }
}
