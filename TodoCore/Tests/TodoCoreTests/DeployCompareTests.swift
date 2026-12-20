import XCTest
@testable import TodoCore

/// Compare of a deploy target against GitHub (backend ADR 0041/0042, contracts/deploy.yaml 1.6.0, card A291CAB7).
final class DeployCompareTests: XCTestCase {
    private var client: APIClient!
    private let project = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    private let target = UUID(uuidString: "AAAAAAAA-2222-3333-4444-555555555555")!

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let store = InMemoryTokenStore()
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func reply(_ json: String, status: Int = 200) {
        MockURLProtocol.handler = { _ in (status, Data(json.utf8)) }
    }

    func testListsTheTargetsOfAProject() async throws {
        reply(#"{"items":[{"id":"\#(target.uuidString)","projectID":"\#(project.uuidString)","name":"Kubus Test","stage":"test","protocol":"sftp","host":"203.0.113.10","port":22,"basePath":"site","username":"deploy","authMethod":"password","hostKey":{"confirmed":true},"later":1}]}"#)
        let targets = try await client.deployTargets(projectID: project)
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "GET")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/projects/\(project.uuidString)/deploy-targets")
        XCTAssertEqual(targets.map(\.name), ["Kubus Test"])
        XCTAssertEqual(targets.first?.id, target)
        XCTAssertEqual(targets.first?.endpoint, "deploy@203.0.113.10:22/site")
        XCTAssertEqual(targets.first?.protocolLabel, "SFTP")
    }

    func testAsksForRepositoriesAndBranches() async throws {
        reply(#"{"ok":true,"repositories":["acme/kubus","acme/web"],"repository":"acme/web","defaultBranch":"main","branches":["main","feature/neu"],"more":false}"#)
        let info = try await client.deployGitHub(targetID: target)
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/deploy-targets/\(target.uuidString)/github")
        XCTAssertNil(MockURLProtocol.seen.last?.url?.query)
        XCTAssertEqual(info.repositories, ["acme/kubus", "acme/web"])
        XCTAssertEqual(info.branches, ["main", "feature/neu"])
        XCTAssertEqual(info.defaultBranch, "main")
        _ = try await client.deployGitHub(targetID: target, repository: "acme/kubus")
        let query = URLComponents(url: try XCTUnwrap(MockURLProtocol.seen.last?.url), resolvingAgainstBaseURL: false)?.queryItems
        XCTAssertEqual(query, [URLQueryItem(name: "repository", value: "acme/kubus")])
    }

    func testARefusalIsAnAnswerWithACode() async throws {
        reply(#"{"ok":false,"code":"deploy_github_not_configured"}"#)
        let info = try await client.deployGitHub(targetID: target)
        XCTAssertFalse(info.ok)
        XCTAssertEqual(info.code, "deploy_github_not_configured")
        XCTAssertEqual(info.repositories, [])
    }

    func testCompareSendsOnlyRepositoryAndRefAndReadsTheSource() async throws {
        reply(#"{"ok":true,"summary":{"same":2,"new":1,"changed":1,"serverOnly":1,"unverified":0},"files":[{"path":"index.php","serverPath":"index.php","status":"same","repoSize":3,"serverSize":3},{"path":"","serverPath":"designer.html","status":"serverOnly","serverSize":20},{"path":"about.php","serverPath":"about.php","status":"changed","repoSize":4,"serverSize":4},{"path":"kontakt.php","serverPath":"kontakt.php","status":"new","repoSize":14},{"path":"x","serverPath":"x","status":"from-the-future"}],"source":{"repository":"acme/kubus","ref":"feature/neu","commit":"0123456789abcdef0123456789abcdef01234567","defaultBranch":"main","onDefaultBranch":false}}"#)
        let result = try await client.compareDeployTarget(id: target, repository: "acme/kubus", ref: "feature/neu")
        let sent = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.url?.path, "/v1/deploy-targets/\(target.uuidString)/compare")
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: sent.httpBody ?? Data()) as? [String: String])
        XCTAssertEqual(body, ["repository": "acme/kubus", "ref": "feature/neu"])
        XCTAssertGreaterThanOrEqual(sent.timeoutInterval, 120, "reading GitHub and listing the server takes a while")
        XCTAssertEqual(result.summary?.changed, 1)
        XCTAssertEqual(result.source?.shortCommit, "0123456")
        XCTAssertEqual(result.source?.isCommitChoice, false)
        XCTAssertEqual(result.files?.map(\.kind), [.same, .serverOnly, .changed, .new, .unverified], "an unknown status counts as not checked")
    }

    func testACommitChoiceIsNamedAsCommit() {
        let commit = "0123456789abcdef0123456789abcdef01234567"
        XCTAssertTrue(DeploySource(repository: "a/b", ref: commit, commit: commit, defaultBranch: "main", onDefaultBranch: true).isCommitChoice)
        XCTAssertTrue(DeploySource(repository: "a/b", ref: "0123456789AB", commit: commit, defaultBranch: "main", onDefaultBranch: true).isCommitChoice)
        XCTAssertFalse(DeploySource(repository: "a/b", ref: "main", commit: commit, defaultBranch: "main", onDefaultBranch: true).isCommitChoice)
    }

    func testATypedCommitWinsOverTheBranch() {
        XCTAssertEqual(DeployCompareChoice.ref(branch: "main", typed: ""), "main")
        XCTAssertEqual(DeployCompareChoice.ref(branch: "main", typed: "  \n"), "main")
        XCTAssertEqual(DeployCompareChoice.ref(branch: "main", typed: " 0123abc "), "0123abc")
    }

    func testEveryKnownRefusalHasItsOwnText() {
        let codes = ["deploy_github_not_configured", "deploy_github_config_invalid", "deploy_github_repository_not_allowed", "deploy_github_repository_required",
                     "deploy_github_branch_missing", "deploy_github_commit_missing", "deploy_github_commit_foreign", "deploy_github_ref_invalid",
                     "deploy_github_repository_too_large", "deploy_github_assignment_revoked", "deploy_github_installation_removed",
                     "deploy_github_installation_suspended", "deploy_github_repository_removed", "deploy_github_repository_changed",
                     "deploy_github_repository_access_lost", "deploy_github_auth_failed", "deploy_github_forbidden", "deploy_github_not_found",
                     "deploy_github_unavailable", "deploy_github_failed", "deploy_host_key_unconfirmed", "deploy_host_key_mismatch", "deploy_auth_failed",
                     "deploy_unreachable", "deploy_base_path_missing", "deploy_tls_untrusted", "deploy_transport_unavailable", "deploy_secret_unreadable",
                     "deploy_target_blocked", "deploy_target_not_allowed", "deploy_planning_busy", "deploy_failed",
                     // Card A6B8A6E0: a missing right on the server is no failed login.
                     "deploy_read_denied", "deploy_write_denied",
                     // Card 2A06456E: a refused pattern.
                     "deploy_rules_invalid",
                     // Card EABB035C: fetching as a pull request.
                     "deploy_pull_nothing", "deploy_pull_invalid", "deploy_manifest_invalid", "deploy_branch_forbidden", "deploy_github_repository_public",
                     "deploy_github_base_unknown", "deploy_github_branch_exists", "deploy_github_pr_failed",
                     // Card EABB035C: choice, plan, run and diff.
                     "deploy_selection_invalid", "deploy_diff_unavailable", "deploy_diff_too_large", "deploy_diff_secret",
                     "deploy_stage_not_supported", "deploy_plan_decided", "deploy_plan_stale", "deploy_plan_blocked", "deploy_plan_expired", "deploy_plan_limit",
                     "deploy_target_busy", "deploy_plan_content_missing", "deploy_verify_failed",
                     // Card 682BB5C2: production.
                     "deploy_prod_confirm_required", "deploy_prod_unencrypted"]
        for code in codes { XCTAssertEqual(DeployProblem.textKey(code: code), "deploy.error.\(code)") }
        XCTAssertEqual(DeployProblem.textKey(code: "deploy_something_new"), "deploy.error.generic")
        XCTAssertEqual(DeployProblem.textKey(code: nil), "deploy.error.generic")
        XCTAssertEqual(DeployProblem.textKey(APIError.notFound), "deploy.error.notFound")
        XCTAssertEqual(DeployProblem.textKey(APIError.forbidden(reason: nil)), "deploy.error.notFound")
        XCTAssertEqual(DeployProblem.textKey(APIError.invalidInput(reason: "deploy_github_ref_invalid")), "deploy.error.deploy_github_ref_invalid")
        XCTAssertEqual(DeployProblem.textKey(APIError.transport("offline")), "deploy.error.offline")
        XCTAssertEqual(DeployProblem.textKeys.count, codes.count)
    }
}
