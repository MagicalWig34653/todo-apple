import XCTest
@testable import TodoCore

/// Internal deploy targets (backend ADR 0039, server setting `security.deployPrivateTargets`, card 209CC3F7).
final class DeployAllowListTests: XCTestCase {
    private var client: APIClient!

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let store = InMemoryTokenStore()
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func reply(_ settings: String) {
        MockURLProtocol.handler = { _ in (200, Data(#"{"encryptionKeyConfigured":true,"categories":[],"settings":[\#(settings)]}"#.utf8)) }
    }

    func testReadsTheEntriesFromTheAdminSettings() async throws {
        reply(#"{"key":"mail.enabled","value":false,"locked":false},{"key":"limits.loginLimit","value":60,"locked":false},{"key":"security.deployPrivateTargets","value":"intern.example.org, 10.45.0.0/24","locked":false,"later":1}"#)
        let list = try await client.deployAllowList()
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "GET")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/admin/settings")
        XCTAssertEqual(list, DeployAllowList(entries: ["intern.example.org", "10.45.0.0/24"], fixedByServer: false))
    }

    func testEmptyListAndListFixedByTheServer() async throws {
        reply(#"{"key":"security.deployPrivateTargets","locked":false}"#)
        let empty = try await client.deployAllowList()
        XCTAssertEqual(empty, DeployAllowList(entries: [], fixedByServer: false))
        reply(#"{"key":"security.deployPrivateTargets","value":"10.0.0.5","locked":true}"#)
        let fixed = try await client.deployAllowList()
        XCTAssertEqual(fixed, DeployAllowList(entries: ["10.0.0.5"], fixedByServer: true))
    }

    func testAnOlderServerWithoutTheSettingHasNoList() async throws {
        reply(#"{"key":"mail.enabled","value":false,"locked":false}"#)
        let list = try await client.deployAllowList()
        XCTAssertNil(list)
    }
}
