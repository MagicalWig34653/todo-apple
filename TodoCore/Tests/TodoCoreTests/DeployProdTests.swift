import XCTest
@testable import TodoCore

/// Production targets (card 682BB5C2, backend ADR 0045, contracts/deploy.yaml 1.10.0): written only encrypted (SFTP or FTPS),
/// and every approval of a prod plan carries the person's explicit confirmation.
final class DeployProdTests: XCTestCase {
    private var client: APIClient!
    private let plan = UUID(uuidString: "BBBBBBBB-2222-3333-4444-555555555555")!

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let store = InMemoryTokenStore()
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func target(_ stage: String, _ proto: String) throws -> DeployTargetInfo {
        try JSONDecoder().decode(DeployTargetInfo.self, from: Data(#"{"id":"AAAAAAAA-2222-3333-4444-555555555555","name":"Webseite","stage":"\#(stage)","protocol":"\#(proto)","host":"h","port":22,"basePath":"","username":"u"}"#.utf8))
    }

    private func planJSON(stage: String?, kind: String = "upload", upload: Int = 2, delete: Int = 1) -> String {
        let stageField = stage.map { #""stage":"\#($0)","# } ?? ""
        return #"{"id":"\#(plan.uuidString)","targetID":"AAAAAAAA-2222-3333-4444-555555555555","targetName":"Webseite",\#(stageField)"kind":"\#(kind)","state":"requested","taskIDs":[],"createdAt":"2026-11-30T10:00:00Z","expiresAt":"2026-12-01T10:00:00Z","overrideDrift":false,"summary":{"upload":\#(upload),"delete":\#(delete),"unchanged":0,"serverOnly":0,"blocked":0,"skipped":0},"files":[],"blockers":[],"findings":[],"blocked":false,"overridable":false,"written":[],"canRollback":false}"#
    }

    private func decode(_ json: String) throws -> DeployPlan {
        try APIClient.decoder.decode(DeployPlan.self, from: Data(json.utf8))
    }

    func testOnlyTestAndEncryptedProdTargetsAreWritten() throws {
        XCTAssertTrue(try target("test", "ftp").writable)
        XCTAssertTrue(try target("test", "sftp").writable)
        XCTAssertTrue(try target("prod", "sftp").writable)
        XCTAssertTrue(try target("prod", "ftps").writable)
        XCTAssertFalse(try target("prod", "ftp").writable, "production never over plain FTP")
        XCTAssertFalse(try target("test", "sftp").isProd)
        XCTAssertTrue(try target("prod", "sftp").isProd)
    }

    func testThePlanNamesItsStage() throws {
        XCTAssertTrue(try decode(planJSON(stage: "prod")).isProd)
        XCTAssertFalse(try decode(planJSON(stage: "test")).isProd)
        XCTAssertFalse(try decode(planJSON(stage: nil)).isProd, "servers before 1.10.0 wrote test targets only")
    }

    func testTheConfirmationSaysWhatHappens() throws {
        XCTAssertEqual(try decode(planJSON(stage: "prod", upload: 2, delete: 0)).prodConfirmKey, "deploy.plan.confirmUpload")
        XCTAssertEqual(try decode(planJSON(stage: "prod", upload: 0, delete: 3)).prodConfirmKey, "deploy.plan.confirmDelete")
        XCTAssertEqual(try decode(planJSON(stage: "prod", upload: 2, delete: 1)).prodConfirmKey, "deploy.plan.confirmBoth")
        XCTAssertEqual(try decode(planJSON(stage: "prod", kind: "rollback")).prodConfirmKey, "deploy.plan.confirmRollback")
    }

    func testTheApprovalCarriesTheConfirmationOnlyWhenGiven() async throws {
        MockURLProtocol.handler = { _ in (200, Data(self.planJSON(stage: "prod").utf8)) }
        _ = try await client.approveDeployPlan(id: plan, overrideDrift: false, confirmProd: true)
        var body = try XCTUnwrap(try JSONSerialization.jsonObject(with: MockURLProtocol.seen.last?.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(body["confirmProd"] as? Bool, true)
        _ = try await client.approveDeployPlan(id: plan, overrideDrift: false)
        body = try XCTUnwrap(try JSONSerialization.jsonObject(with: MockURLProtocol.seen.last?.httpBody ?? Data()) as? [String: Any])
        XCTAssertNil(body["confirmProd"], "a test plan sends no confirmation")
    }

    func testEveryProdRefusalHasAText() {
        for code in ["deploy_prod_confirm_required", "deploy_prod_unencrypted"] {
            XCTAssertEqual(DeployProblem.textKey(code: code), "deploy.error.\(code)")
        }
    }
}
