import XCTest
@testable import TodoCore

/// Upload and sync view of a deploy target (card EABB035C, contracts/deploy.yaml 1.9.0): choice per file, plan, request and
/// approval, and the diff of one file.
final class DeploySyncTests: XCTestCase {
    private var client: APIClient!
    private let target = UUID(uuidString: "AAAAAAAA-2222-3333-4444-555555555555")!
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

    private func reply(_ json: String, status: Int = 200) {
        MockURLProtocol.handler = { _ in (status, Data(json.utf8)) }
    }

    private func sentBody() throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: MockURLProtocol.seen.last?.httpBody ?? Data()) as? [String: Any])
    }

    private func file(_ path: String, _ status: String) throws -> DeployCompareFile {
        try APIClient.decoder.decode(DeployCompareFile.self, from: Data(#"{"path":"\#(path)","serverPath":"\#(path)","status":"\#(status)"}"#.utf8))
    }

    private var planJSON: String {
        #"{"id":"\#(plan.uuidString)","targetID":"\#(target.uuidString)","targetName":"Webseite Test","kind":"upload","state":"planned","taskIDs":[],"createdAt":"2026-11-30T10:00:00Z","expiresAt":"2026-12-01T10:00:00Z","overrideDrift":false,"summary":{"upload":2,"delete":1,"unchanged":3,"serverOnly":1,"blocked":1,"skipped":0},"files":[{"path":"about.php","serverPath":"about.php","action":"upload","reason":"older","oldSize":4,"newSize":4},{"path":"kontakt.php","serverPath":"kontakt.php","action":"upload","reason":"new","newSize":14},{"path":"","serverPath":"designer.html","action":"delete","reason":"remove","oldSize":20},{"path":"x","serverPath":"x","action":"upload","reason":"from-the-future"}],"blockers":[{"path":"css/app.css","serverPath":"css/app.css","reason":"server_newer","overridable":true,"serverModified":"2026-11-29T08:00:00Z"}],"findings":[],"blocked":true,"overridable":true,"written":[],"canRollback":false,"source":{"repository":"alice/site","ref":"main","commit":"0123456789abcdef0123456789abcdef01234567","defaultBranch":"main","onDefaultBranch":true}}"#
    }

    func testTheCompareNamesTheServerDate() async throws {
        reply(#"{"ok":true,"files":[{"path":"a","serverPath":"a","status":"changed","repoSize":1,"serverSize":2,"serverModified":"2026-11-29T08:00:00Z"},{"path":"b","serverPath":"b","status":"new","repoSize":1}]}"#)
        let result = try await client.compareDeployTarget(id: target, repository: "alice/site", ref: "main")
        XCTAssertEqual(result.files?.first?.serverModified, ISO8601DateFormatter().date(from: "2026-11-29T08:00:00Z"))
        XCTAssertNil(result.files?.last?.serverModified)
    }

    func testEachFileOffersOnlyWhatFitsAndNeverDeletesByDefault() throws {
        XCTAssertEqual(try file("a", "new").defaultAction, .upload)
        XCTAssertEqual(try file("a", "changed").defaultAction, .upload)
        XCTAssertEqual(try file("a", "serverOnly").defaultAction, .skip)
        XCTAssertEqual(try file("a", "unverified").defaultAction, .skip)
        XCTAssertEqual(try file("a", "new").actions, [.upload, .skip])
        XCTAssertEqual(try file("a", "serverOnly").actions, [.delete, .skip])
        XCTAssertEqual(try file("a", "unverified").actions, [.upload, .skip])
        XCTAssertEqual(try file("a", "same").actions, [])
    }

    /// Contract 1.9.0 `held`: never uploaded or deleted, so nothing is offered (the server refuses such a choice).
    func testAHeldFileOffersNothing() throws {
        let held = try APIClient.decoder.decode([DeployCompareFile].self, from: Data(#"[{"path":".env","serverPath":".env","status":"changed","held":"secret_name"},{"path":"","serverPath":"x.todolino.tmp","status":"serverOnly","held":"blocked_path"}]"#.utf8))
        XCTAssertEqual(held.map(\.actions), [[], []])
        XCTAssertEqual(held.map(\.defaultAction), [.skip, .skip])
        XCTAssertTrue(DeploySelection(files: held, chosen: [".env": .upload, "x.todolino.tmp": .delete]).isEmpty)
    }

    func testTheSelectionBecomesOnlyAndDeletes() throws {
        let files = [try file("about.php", "changed"), try file("kontakt.php", "new"), try file("designer.html", "serverOnly"),
                     try file("inc/x.php", "serverOnly"), try file("index.php", "same"), try file("css/app.css", "changed")]
        let defaults = DeploySelection(files: files, chosen: [:])
        XCTAssertEqual(defaults.only, ["about.php", "css/app.css", "kontakt.php"])
        XCTAssertEqual(defaults.deletes, [])
        XCTAssertFalse(defaults.isEmpty)
        let chosen = DeploySelection(files: files, chosen: ["css/app.css": .skip, "about.php": .skip, "designer.html": .delete, "index.php": .upload])
        XCTAssertEqual(chosen.only, ["kontakt.php"], "an equal file is never uploaded")
        XCTAssertEqual(chosen.deletes, ["designer.html"])
        let nothing = DeploySelection(files: files, chosen: ["about.php": .skip, "kontakt.php": .skip, "css/app.css": .skip])
        XCTAssertTrue(nothing.isEmpty, "the server refuses an empty choice (deploy_selection_invalid)")
        // A delete for a file that is not only on the server is ignored.
        XCTAssertEqual(DeploySelection(files: files, chosen: ["about.php": .delete]).deletes, [])
    }

    func testPlanningSendsTheChoiceAndReadsThePlan() async throws {
        reply(#"{"ok":true,"plan":\#(planJSON)}"#)
        let result = try await client.planDeploy(targetID: target, repository: "alice/site", ref: "main",
                                                 selection: DeploySelection(only: ["kontakt.php"], deletes: ["designer.html"]))
        let sent = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.url?.path, "/v1/deploy-targets/\(target.uuidString)/plans")
        XCTAssertGreaterThanOrEqual(sent.timeoutInterval, 120, "GitHub and the server are read before the answer")
        let body = try sentBody()
        XCTAssertEqual(body["repository"] as? String, "alice/site")
        XCTAssertEqual(body["ref"] as? String, "main")
        XCTAssertEqual(body["only"] as? [String], ["kontakt.php"])
        XCTAssertEqual(body["deletes"] as? [String], ["designer.html"])
        XCTAssertNil(body["files"], "the server reads GitHub itself")
        let plan = try XCTUnwrap(result.plan)
        XCTAssertTrue(result.ok)
        XCTAssertEqual(plan.id, self.plan)
        XCTAssertEqual(plan.state, "planned")
        XCTAssertEqual(plan.summary.upload, 2)
        XCTAssertEqual(plan.summary.delete, 1)
        XCTAssertEqual(plan.summary.unchanged, 3)
        XCTAssertEqual(plan.files.map(\.reason), [.older, .new, .remove, .changed], "an unknown reason reads as changed")
        XCTAssertEqual(plan.files.map(\.action), ["upload", "upload", "delete", "upload"])
        XCTAssertEqual(plan.blockers.first?.serverModified, ISO8601DateFormatter().date(from: "2026-11-29T08:00:00Z"))
        XCTAssertEqual(plan.override, .ownOldState)
        XCTAssertEqual(plan.source?.repository, "alice/site")
        XCTAssertFalse(plan.isFinished)
    }

    func testTheButtonUploadsTheDefaultBranchWithoutChoice() async throws {
        reply(#"{"ok":false,"code":"deploy_github_branch_missing"}"#)
        let result = try await client.planDeploy(targetID: target, repository: nil, ref: nil, selection: nil)
        let body = try sentBody()
        XCTAssertTrue(body.isEmpty, "\(body)")
        XCTAssertFalse(result.ok)
        XCTAssertEqual(result.code, "deploy_github_branch_missing")
        XCTAssertNil(result.plan)
    }

    func testTheOverrideFollowsTheBlockers() throws {
        func plan(_ blockers: String, blocked: Bool, overridable: Bool) throws -> DeployPlan {
            let json = planJSON.replacingOccurrences(of: #""blockers":[{"path":"css/app.css","serverPath":"css/app.css","reason":"server_newer","overridable":true,"serverModified":"2026-11-29T08:00:00Z"}],"findings":[],"blocked":true,"overridable":true"#,
                                                     with: #""blockers":[\#(blockers)],"findings":[],"blocked":\#(blocked),"overridable":\#(overridable)"#)
            return try APIClient.decoder.decode(DeployPlan.self, from: Data(json.utf8))
        }
        let unknown = #"{"path":"a","serverPath":"a","reason":"unknown_server_state","overridable":true}"#
        let changed = #"{"path":"b","serverPath":"b","reason":"server_changed","overridable":true}"#
        let link = #"{"path":"c","serverPath":"c","reason":"symlink","overridable":false}"#
        XCTAssertEqual(try plan("", blocked: false, overridable: false).override, .none)
        XCTAssertEqual(try plan(unknown, blocked: true, overridable: true).override, .ownOldState)
        XCTAssertEqual(try plan("\(unknown),\(changed)", blocked: true, overridable: true).override, .serverChanges)
        XCTAssertEqual(try plan("\(unknown),\(link)", blocked: true, overridable: false).override, .impossible)
        XCTAssertEqual(try plan(link, blocked: true, overridable: false).blockers.first?.kind, .symlink)
    }

    func testRequestAndApproveAndRead() async throws {
        let done = planJSON.replacingOccurrences(of: #""state":"planned""#, with: #""state":"succeeded""#)
            .replacingOccurrences(of: #""written":[]"#, with: #""written":["about.php","kontakt.php"]"#)
        reply(done)
        _ = try await client.requestDeployPlan(id: plan)
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/deploy-plans/\(plan.uuidString)/request")
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "POST")
        let ran = try await client.approveDeployPlan(id: plan, overrideDrift: true)
        let sent = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(sent.url?.path, "/v1/deploy-plans/\(plan.uuidString)/approve")
        XCTAssertGreaterThanOrEqual(sent.timeoutInterval, 300, "the answer comes after the run")
        XCTAssertEqual(try sentBody()["overrideDrift"] as? Bool, true)
        XCTAssertEqual(ran.written, ["about.php", "kontakt.php"])
        XCTAssertTrue(ran.isFinished)
        _ = try await client.deployPlan(id: plan)
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "GET")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/deploy-plans/\(plan.uuidString)")
    }

    func testAFailedRunNamesItsCode() throws {
        let failed = planJSON.replacingOccurrences(of: #""state":"planned""#, with: #""state":"failed","code":"deploy_write_denied","failedStep":"write","failedFolder":"css""#)
        let plan = try APIClient.decoder.decode(DeployPlan.self, from: Data(failed.utf8))
        XCTAssertEqual(plan.code, "deploy_write_denied")
        XCTAssertEqual(plan.failedFolder, "css")
        XCTAssertTrue(plan.isFinished)
    }

    func testTheDiffAsksForOneFile() async throws {
        reply(#"{"ok":true,"path":"css/app.css","serverPath":"css/app.css","repoText":"a{}\nb{}\n","serverText":"a{}\r\nb{}\r\n","repoEol":"lf","serverEol":"crlf","binary":false}"#)
        let diff = try await client.deployDiff(targetID: target, serverPath: "css/app.css", repository: "alice/site", ref: "main")
        let sent = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(sent.url?.path, "/v1/deploy-targets/\(target.uuidString)/diff")
        XCTAssertEqual(try sentBody() as? [String: String], ["serverPath": "css/app.css", "repository": "alice/site", "ref": "main"])
        XCTAssertEqual(diff.repoEol, .lf)
        XCTAssertEqual(diff.serverEol, .crlf)
        XCTAssertFalse(diff.binary)
        let lines = DeployLineDiff(repo: diff.repoText, server: diff.serverText)
        XCTAssertEqual(lines.differences, [], "only the line endings differ")
        XCTAssertEqual(lines.rows.count, 2)

        reply(#"{"ok":false,"code":"deploy_diff_secret"}"#)
        let refused = try await client.deployDiff(targetID: target, serverPath: "inc/config.php", repository: nil, ref: nil)
        XCTAssertEqual(try sentBody() as? [String: String], ["serverPath": "inc/config.php"])
        XCTAssertFalse(refused.ok)
        XCTAssertEqual(DeployProblem.textKey(code: refused.code), "deploy.error.deploy_diff_secret")
        XCTAssertNil(refused.repoEol)
        XCTAssertFalse(refused.binary)
    }

    func testTheLineDiffAlignsBothSidesAndCountsDifferences() {
        let diff = DeployLineDiff(repo: "a\nb\nc\nd\ne\n", server: "a\nB\nc\nd\nx\ne\nf")
        XCTAssertEqual(diff.rows.map(\.repo), ["a", "b", "c", "d", nil, "e", nil])
        XCTAssertEqual(diff.rows.map(\.server), ["a", "B", "c", "d", "x", "e", "f"])
        XCTAssertEqual(diff.rows.map(\.changed), [false, true, false, false, true, false, true])
        XCTAssertEqual(diff.differences, [1, 4, 6], "first row of each run of changed rows")
        XCTAssertEqual(diff.next(after: nil), 1)
        XCTAssertEqual(diff.next(after: 1), 4)
        XCTAssertEqual(diff.next(after: 6), 1, "wraps around")
        // A file missing on one side: every line is a difference, all in one run.
        let new = DeployLineDiff(repo: "a\nb\n", server: nil)
        XCTAssertEqual(new.rows.map(\.server), [nil, nil])
        XCTAssertEqual(new.differences, [0])
        XCTAssertEqual(DeployLineDiff(repo: nil, server: nil).rows, [])
        XCTAssertNil(DeployLineDiff(repo: "a", server: "a").next(after: nil))
    }

    func testEveryPlanAndDiffRefusalHasAText() {
        for code in ["deploy_selection_invalid", "deploy_diff_unavailable", "deploy_diff_too_large", "deploy_diff_secret",
                     "deploy_stage_not_supported", "deploy_plan_stale", "deploy_plan_blocked", "deploy_plan_expired", "deploy_plan_limit",
                     "deploy_target_busy", "deploy_plan_content_missing", "deploy_verify_failed"] {
            XCTAssertEqual(DeployProblem.textKey(code: code), "deploy.error.\(code)")
        }
    }
}
