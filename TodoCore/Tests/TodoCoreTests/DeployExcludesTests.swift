import XCTest
@testable import TodoCore

/// Card 2A06456E: the apps show the excludes of a target and a person with manage changes them (contracts/deploy.yaml 1.8.0).
final class DeployExcludesTests: XCTestCase {
    private var client: APIClient!
    private let target = UUID(uuidString: "AAAAAAAA-2222-3333-4444-555555555555")!
    private static let targetJSON = #"{"id":"AAAAAAAA-2222-3333-4444-555555555555","projectID":"11111111-2222-3333-4444-555555555555","name":"Beispiel Test","stage":"test","protocol":"sftp","host":"203.0.113.10","port":22,"basePath":"test/htdocs","username":"deploy","rules":{"includes":[],"excludes":["*.log","/public/_archiv"],"mappings":[{"local":"public","remote":""}],"defaultExcludes":true},"effectiveExcludes":["*.log","/public/_archiv","**/.git/**"]}"#

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let store = InMemoryTokenStore()
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    func testATargetCarriesItsRulesAndOldServersWithoutThemStillDecode() throws {
        let t = try JSONDecoder().decode(DeployTargetInfo.self, from: Data(Self.targetJSON.utf8))
        XCTAssertEqual(t.rules?.excludes, ["*.log", "/public/_archiv"])
        XCTAssertEqual(t.rules?.mappings, [DeployMapping(local: "public", remote: "")])
        XCTAssertEqual(t.defaultExcludes, ["**/.git/**"], "the defaults the target adds on top")
        let old = try JSONDecoder().decode(DeployTargetInfo.self, from: Data(#"{"id":"AAAAAAAA-2222-3333-4444-555555555555","name":"Alt","stage":"test","protocol":"ftp","host":"h","port":21,"basePath":"","username":"u"}"#.utf8))
        XCTAssertNil(old.rules)
        XCTAssertEqual(old.defaultExcludes, [])
    }

    func testExcludesAreOnePatternPerLine() {
        XCTAssertEqual(DeployRulesInfo.lines("  *.log \n\n/public/_archiv\n*.log\n"), ["*.log", "/public/_archiv"])
        XCTAssertEqual(DeployRulesInfo.lines(""), [])
    }

    func testSavingExcludesSendsTheWholeRulesAndNothingElse() async throws {
        let t = try JSONDecoder().decode(DeployTargetInfo.self, from: Data(Self.targetJSON.utf8))
        MockURLProtocol.handler = { _ in (200, Data(Self.targetJSON.utf8)) }
        let saved = try await client.saveDeployExcludes(t, excludes: ["*.log", "/server"])
        let sent = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(sent.httpMethod, "PATCH")
        XCTAssertEqual(sent.url?.path, "/v1/deploy-targets/\(target.uuidString)")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: sent.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(Array(body.keys), ["rules"], "no endpoint field, so the server never asks for the secret again")
        let rules = try XCTUnwrap(body["rules"] as? [String: Any])
        XCTAssertEqual(rules["excludes"] as? [String], ["*.log", "/server"])
        XCTAssertEqual((rules["mappings"] as? [[String: String]]) ?? [], [["local": "public", "remote": ""]], "mappings stay as they were")
        XCTAssertEqual(rules["defaultExcludes"] as? Bool, true)
        XCTAssertEqual(saved.name, "Beispiel Test")
    }

    func testRefusedRulesHaveTheirOwnText() {
        XCTAssertEqual(DeployProblem.textKey(code: "deploy_rules_invalid"), "deploy.error.deploy_rules_invalid")
    }
}
