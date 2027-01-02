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
        XCTAssertEqual(try file("a", "changed").actions, [.upload, .fetch, .skip])
        XCTAssertEqual(try file("a", "serverOnly").actions, [.skip, .delete, .fetch])
        XCTAssertEqual(try file("a", "unverified").actions, [.skip, .upload])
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

    // MARK: Fetch, folders, filter, compare by size ("Diff Between")

    private func files(_ json: String) throws -> [DeployCompareFile] {
        try APIClient.decoder.decode([DeployCompareFile].self, from: Data(json.utf8))
    }

    private var tree: String {
        #"[{"path":"web/about.php","serverPath":"about.php","status":"changed","repoSize":4,"serverSize":4},{"path":"web/kontakt.php","serverPath":"kontakt.php","status":"new","repoSize":14},{"path":"","serverPath":"alt/designer.html","status":"serverOnly","serverSize":20},{"path":"","serverPath":"alt/bilder/logo.svg","status":"serverOnly","serverSize":9},{"path":"web/alt/neu.php","serverPath":"alt/neu.php","status":"new","repoSize":3},{"path":"web/alt/.env","serverPath":"alt/.env","status":"changed","held":"secret_name","repoSize":1,"serverSize":2},{"path":"web/index.php","serverPath":"index.php","status":"same","repoSize":3,"serverSize":3},{"path":"web/alt/gross.bin","serverPath":"alt/gross.bin","status":"unverified","repoSize":7,"serverSize":9}]"#
    }

    func testFetchedFilesAreNamedByTheirRepositoryPath() throws {
        let selection = DeploySelection(files: try files(tree), chosen: ["about.php": .fetch, "alt/designer.html": .fetch, "kontakt.php": .fetch, "alt/.env": .fetch])
        XCTAssertEqual(selection.fetch, ["alt/designer.html", "web/about.php"], "repository path, else the server path; held and new files are never fetched")
        XCTAssertEqual(selection.only, ["alt/neu.php", "kontakt.php"])
        XCTAssertEqual(selection.deletes, [])
        XCTAssertTrue(selection.changesServer)
        let only = DeploySelection(files: try files(tree), chosen: ["about.php": .fetch, "kontakt.php": .skip, "alt/neu.php": .skip])
        XCTAssertFalse(only.isEmpty)
        XCTAssertFalse(only.changesServer, "nothing to plan")
    }

    func testFilesAreGroupedByFolderFoldersFirst() throws {
        let rows = DeployTree.rows(try files(tree), toggled: [])
        XCTAssertEqual(rows.map(\.id), ["dir:alt", "dir:alt/bilder", "file:alt/bilder/logo.svg", "file:alt/.env", "file:alt/designer.html",
                                       "file:alt/gross.bin", "file:alt/neu.php", "file:about.php", "file:index.php", "file:kontakt.php"])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 2, 1, 1, 1, 1, 0, 0, 0])
        guard case .folder(let alt, _) = rows[0] else { return XCTFail() }
        XCTAssertEqual(alt.name, "alt")
        XCTAssertEqual(alt.files.count, 5, "all files below")
        XCTAssertTrue(alt.isOpen)
        XCTAssertEqual(DeployTree.rows(try files(tree), toggled: ["alt"]).map(\.id), ["dir:alt", "file:about.php", "file:index.php", "file:kontakt.php"])
    }

    func testAFolderWithManyFilesStartsClosed() throws {
        let many = (0...DeployTree.openLimit).map { #"{"path":"","serverPath":"vendor/\#($0).php","status":"new"}"# }.joined(separator: ",")
        let all = try files("[\(many)]")
        XCTAssertEqual(DeployTree.rows(all, toggled: []).count, 1)
        XCTAssertEqual(DeployTree.rows(all, toggled: ["vendor"]).count, all.count + 1)
    }

    func testAFolderActionTakesEveryFileThatOffersIt() throws {
        guard case .folder(let alt, _) = DeployTree.rows(try files(tree), toggled: [])[0] else { return XCTFail() }
        XCTAssertEqual(alt.choice(.delete), ["alt/designer.html": .delete, "alt/bilder/logo.svg": .delete], "only files only on the server, never held ones")
        XCTAssertEqual(alt.choice(.upload), ["alt/neu.php": .upload, "alt/gross.bin": .upload])
        XCTAssertEqual(alt.choice(.fetch), ["alt/designer.html": .fetch, "alt/bilder/logo.svg": .fetch])
        XCTAssertEqual(Set(alt.choice(.skip).keys), ["alt/designer.html", "alt/bilder/logo.svg", "alt/neu.php", "alt/gross.bin"])
        XCTAssertEqual(alt.actions, [.upload, .fetch, .delete, .skip])
        guard case .folder(let new, _) = DeployTree.rows(try files(#"[{"path":"a/b","serverPath":"a/b","status":"new"}]"#), toggled: [])[0] else { return XCTFail() }
        XCTAssertEqual(new.actions, [.upload, .skip])
    }

    func testTheFilterHidesEqualFilesAtFirst() throws {
        let all = try files(tree)
        var filter = DeployFilter()
        XCTAssertEqual(filter.kinds, [.new, .changed, .serverOnly])
        XCTAssertFalse(all.filter(filter.shows).contains { $0.serverPath == "index.php" })
        XCTAssertEqual(all.filter(filter.shows).count, 7)
        filter.kinds = [.same]
        XCTAssertEqual(all.filter(filter.shows).map(\.serverPath), ["index.php"])
        filter.kinds = [.changed]
        XCTAssertEqual(all.filter(filter.shows).map(\.serverPath), ["about.php", "alt/.env", "alt/gross.bin"], "not checked counts as different")
        filter = DeployFilter(); filter.text = "  ALT/b "
        XCTAssertEqual(all.filter(filter.shows).map(\.serverPath), ["alt/bilder/logo.svg"])
    }

    func testComparingBySizeChangesWhatIsEqualAndWhatIsChosen() throws {
        let all = try files(tree)
        XCTAssertEqual(all.compared(by: .content), all)
        let bySize = all.compared(by: .size)
        func kind(_ path: String) -> DeployFileStatus? { bySize.first { $0.serverPath == path }?.kind }
        XCTAssertEqual(kind("about.php"), .same, "same size on both sides")
        XCTAssertEqual(kind("alt/gross.bin"), .changed)
        XCTAssertEqual(kind("kontakt.php"), .new, "a file on one side keeps its kind")
        XCTAssertEqual(kind("alt/designer.html"), .serverOnly)
        XCTAssertEqual(bySize.first { $0.serverPath == "alt/.env" }?.held, "secret_name")
        XCTAssertEqual(DeploySelection(files: bySize, chosen: ["about.php": .fetch]).fetch, [])
        XCTAssertEqual(DeploySelection(files: bySize, chosen: [:]).only, ["alt/gross.bin", "alt/neu.php", "kontakt.php"])
    }

    func testTheSourceNamesTheCommitDate() throws {
        let with = try APIClient.decoder.decode(DeploySource.self, from: Data(#"{"repository":"a/b","ref":"main","commit":"abc","defaultBranch":"main","onDefaultBranch":true,"committedAt":"2020-01-01T00:00:00Z"}"#.utf8))
        XCTAssertEqual(with.committedAt, ISO8601DateFormatter().date(from: "2020-01-01T00:00:00Z"))
        let without = try APIClient.decoder.decode(DeploySource.self, from: Data(#"{"repository":"a/b","ref":"main","commit":"abc","defaultBranch":"main","onDefaultBranch":true}"#.utf8))
        XCTAssertNil(without.committedAt)
    }

    /// Answers by the last path component, in the order the calls arrive.
    private func route(_ answers: [String: String]) {
        MockURLProtocol.handler = { request in
            guard let answer = answers[request.url!.lastPathComponent] else { return (500, Data(#"{"error":true,"reason":"unexpected"}"#.utf8)) }
            return (200, Data(answer.utf8))
        }
    }

    private var calls: [String] { MockURLProtocol.seen.map { $0.url!.lastPathComponent } }

    private func sync(_ chosen: [String: DeployFileAction]) async throws -> DeploySyncOutcome {
        await client.syncDeploy(targetID: target, repository: "alice/site", ref: "abc", files: try files(tree), chosen: chosen)
    }

    private var pullJSON: String {
        #"{"ok":true,"repository":"alice/site","branch":"server/test","pullRequest":{"number":7,"url":"https://github.com/alice/site/pull/7"},"remaining":[],"remainingTotal":0,"findingsTotal":0}"#
    }

    func testSyncFetchesFirstAndPlansAfterwards() async throws {
        route(["pull-request": pullJSON, "plans": #"{"ok":true,"plan":\#(planJSON)}"#])
        let outcome = try await sync(["about.php": .fetch, "alt/designer.html": .delete])
        XCTAssertEqual(calls, ["pull-request", "plans"])
        XCTAssertGreaterThanOrEqual(MockURLProtocol.seen[0].timeoutInterval, 120)
        let pull = try XCTUnwrap(try JSONSerialization.jsonObject(with: MockURLProtocol.seen[0].httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(pull["paths"] as? [String], ["web/about.php"])
        XCTAssertEqual(pull["repository"] as? String, "alice/site")
        XCTAssertEqual(Set(pull.keys), ["paths", "repository"])
        let plan = try sentBody()
        XCTAssertEqual(plan["only"] as? [String], ["alt/neu.php", "kontakt.php"])
        XCTAssertEqual(plan["deletes"] as? [String], ["alt/designer.html"])
        XCTAssertEqual(plan["ref"] as? String, "abc")
        XCTAssertEqual(outcome.pullRequest?.pullRequest?.number, 7)
        XCTAssertEqual(outcome.pullRequest?.pullRequest?.url, URL(string: "https://github.com/alice/site/pull/7"))
        XCTAssertEqual(outcome.fetched, ["about.php"], "these are set to skip")
        XCTAssertEqual(outcome.plan?.id, self.plan)
        XCTAssertNil(outcome.errorKey)
    }

    func testSyncWithOnlyFetchedFilesPlansNothing() async throws {
        route(["pull-request": pullJSON])
        let outcome = try await sync(["about.php": .fetch, "kontakt.php": .skip, "alt/neu.php": .skip])
        XCTAssertEqual(calls, ["pull-request"])
        XCTAssertNil(outcome.plan)
        XCTAssertNil(outcome.errorKey)
    }

    func testFilesThatDidNotFitStayChosen() async throws {
        route(["pull-request": pullJSON.replacingOccurrences(of: #""remaining":[],"remainingTotal":0"#, with: #""remaining":["alt/designer.html"],"remainingTotal":1"#)])
        let outcome = try await sync(["about.php": .fetch, "alt/designer.html": .fetch, "kontakt.php": .skip, "alt/neu.php": .skip])
        XCTAssertEqual(outcome.fetched, ["about.php"])
        XCTAssertEqual(outcome.pullRequest?.remainingTotal, 1)
    }

    func testARefusedPullRequestPlansNothing() async throws {
        route(["pull-request": #"{"ok":false,"code":"deploy_pull_nothing"}"#])
        let outcome = try await sync(["about.php": .fetch])
        XCTAssertEqual(calls, ["pull-request"], "nothing is planned when fetching failed")
        XCTAssertEqual(outcome.errorKey, "deploy.error.deploy_pull_nothing")
        XCTAssertEqual(outcome.fetched, [])
        XCTAssertNil(outcome.pullRequest)
    }

    func testARefusedPlanKeepsThePullRequest() async throws {
        route(["pull-request": pullJSON, "plans": #"{"ok":false,"code":"deploy_target_busy"}"#])
        let outcome = try await sync(["about.php": .fetch])
        XCTAssertEqual(outcome.pullRequest?.pullRequest?.number, 7)
        XCTAssertEqual(outcome.fetched, ["about.php"])
        XCTAssertEqual(outcome.errorKey, "deploy.error.deploy_target_busy")
    }

    func testEveryPullRequestRefusalHasAText() {
        for code in ["deploy_pull_nothing", "deploy_pull_invalid", "deploy_manifest_invalid", "deploy_branch_forbidden", "deploy_github_repository_public",
                     "deploy_github_base_unknown", "deploy_github_branch_exists", "deploy_github_pr_failed"] {
            XCTAssertEqual(DeployProblem.textKey(code: code), "deploy.error.\(code)")
        }
    }

    func testEveryPlanAndDiffRefusalHasAText() {
        for code in ["deploy_selection_invalid", "deploy_diff_unavailable", "deploy_diff_too_large", "deploy_diff_secret",
                     "deploy_stage_not_supported", "deploy_plan_stale", "deploy_plan_blocked", "deploy_plan_expired", "deploy_plan_limit",
                     "deploy_target_busy", "deploy_plan_content_missing", "deploy_verify_failed"] {
            XCTAssertEqual(DeployProblem.textKey(code: code), "deploy.error.\(code)")
        }
    }
}

/// Card FC0F92F0: history and waiting plans of the iPhone deploy page, like `deployPlans` of the web app.
final class DeployPlanListTests: XCTestCase {
    func testAPlanOfTheHistoryTellsWhenAndByWhom() throws {
        let json = #"{"id":"11111111-2222-3333-4444-555555555555","targetID":"11111111-2222-3333-4444-555555555556","targetName":"Test","kind":"upload","state":"requested","summary":{"upload":1,"delete":0,"unchanged":2,"serverOnly":0,"blocked":0,"skipped":0},"files":[],"blockers":[],"blocked":false,"overridable":false,"overrideDrift":false,"written":[],"createdAt":"2026-12-28T09:00:00Z","createdBy":"Alice","requestedBy":"Brain","decidedBy":null}"#
        let plan = try APIClient.decoder.decode(DeployPlan.self, from: Data(json.utf8))
        XCTAssertEqual(plan.createdAt, ISO8601DateFormatter().date(from: "2026-12-28T09:00:00Z"))
        XCTAssertEqual(plan.createdBy, "Alice")
        XCTAssertEqual(plan.requestedBy, "Brain")
        XCTAssertNil(plan.decidedBy)
    }
}

final class DeployConflictTests: XCTestCase {
    /// The server was changed after the repository's state (compare `uploadState`): never uploaded by default, as in the web app.
    func testAConflictIsNotUploadedUnlessChosen() throws {
        let json = #"{"path":"about.php","serverPath":"about.php","status":"changed","uploadState":"conflict"}"#
        let file = try JSONDecoder().decode(DeployCompareFile.self, from: Data(json.utf8))
        XCTAssertTrue(file.isConflict)
        XCTAssertEqual(file.defaultAction, .skip)
        XCTAssertTrue(file.actions.contains(.upload), "the person can still choose it")
        XCTAssertEqual(DeploySelection(files: [file], chosen: [:]).only, [])
        XCTAssertEqual(DeploySelection(files: [file], chosen: ["about.php": .upload]).only, ["about.php"])
    }
}
