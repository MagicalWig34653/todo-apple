import XCTest
@testable import TodoCore

/// Waiting deploys (card 92516C58, command-center.yaml 1.20.0 and deploy.yaml 1.23.0): listed in the command-center
/// summary, counted with what waits for the person, rejected with an optional reason over the existing route.
final class WaitingDeployTests: XCTestCase {
    private let plan = UUID(uuidString: "BBBBBBBB-2222-3333-4444-555555555555")!
    private let project = UUID(uuidString: "CCCCCCCC-2222-3333-4444-555555555555")!

    private func entry(_ id: UUID, expires: String = "2030-01-01T00:00:00Z", stage: String = "prod") -> String {
        #"{"planID":"\#(id.uuidString)","targetID":"AAAAAAAA-2222-3333-4444-555555555555","targetName":"Webseite","stage":"\#(stage)","kind":"upload","projectID":"\#(project.uuidString)","projectName":"Shop","upload":2,"delete":1,"blocked":false,"ownProposal":false,"requestedAt":"2026-12-19T10:00:00Z","expiresAt":"\#(expires)","cards":[{"taskID":"DDDDDDDD-2222-3333-4444-555555555555","title":"Neues Formular"}]}"#
    }

    private func summary(_ extra: String) throws -> CommandSummary {
        let json = #"{"running":0,"question":0,"review":0,"ready":0,"blocked":0,"done":0,"backlog":0,"openQuestions":1,"pendingReviews":1,"features":0,"activeAgents":0\#(extra)}"#
        return try APIClient.decoder.decode(CommandSummary.self, from: Data(json.utf8))
    }

    func testTheSummaryListsWhatStillWaits() throws {
        let gone = UUID()
        let value = try summary(#","waitingDeploys":[\#(entry(plan)),\#(entry(gone, expires: "2020-01-01T00:00:00Z"))]"#)
        let waiting = value.waiting(at: Date())
        XCTAssertEqual(waiting.map(\.planID), [plan], "an expired plan no longer waits")
        XCTAssertEqual(waiting.first?.targetName, "Webseite")
        XCTAssertTrue(waiting.first?.isProd ?? false)
        XCTAssertEqual(waiting.first?.cards.map(\.title), ["Neues Formular"])
    }

    func testTheStandShortensACommitAndKeepsItsTitle() throws {
        let hash = String(repeating: "a1b2", count: 10)
        let extra = #","ref":"\#(hash)","commitTitle":"Neues Formular""#
        let value = try summary(#","waitingDeploys":[\#(entry(plan).dropLast())\#(extra)}]"#)
        XCTAssertEqual(value.waiting(at: Date()).first?.stand, "a1b2a1b2 · Neues Formular")
        XCTAssertNil(try summary(#","waitingDeploys":[\#(entry(plan))]"#).waiting(at: Date()).first?.stand)
    }

    func testAnOlderServerListsNothing() throws {
        XCTAssertEqual(try summary("").waiting(at: Date()), [])
    }

    func testTheProjectMarkCountsDeploysApartFromQuestionsAndReviews() throws {
        let value = try summary(#","concerningByProject":[{"projectID":"\#(project.uuidString)","questions":1,"reviews":1,"blocking":0}],"waitingDeploys":[\#(entry(plan))]"#)
        let mark = try XCTUnwrap(value.attentionByProject[project])
        XCTAssertEqual(mark.count, 3)
        XCTAssertEqual(mark.deploys, 1)
        XCTAssertEqual(mark.open, 2, "deploys have their own part")
        XCTAssertEqual(mark.openKind, .mixed)
        XCTAssertEqual(AttentionMark.sum([project, project], in: value.attentionByProject).deploys, 2)
    }

    func testRejectingSendsTheReasonOnlyWhenThereIsOne() async throws {
        MockURLProtocol.seen = []
        let store = InMemoryTokenStore()
        try store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
        let answer = #"{"id":"\#(plan.uuidString)","targetID":"AAAAAAAA-2222-3333-4444-555555555555","targetName":"Webseite","stage":"test","kind":"upload","state":"rejected","taskIDs":[],"createdAt":"2026-11-30T10:00:00Z","expiresAt":"2026-12-01T10:00:00Z","overrideDrift":false,"summary":{"upload":1,"delete":0,"unchanged":0,"serverOnly":0,"blocked":0,"skipped":0},"files":[],"blockers":[],"findings":[],"blocked":false,"overridable":false,"written":[],"canRollback":false}"#
        MockURLProtocol.handler = { _ in (200, Data(answer.utf8)) }
        let rejected = try await client.rejectDeployPlan(id: plan, reason: "  Erst Montag \n")
        XCTAssertEqual(rejected.state, "rejected")
        let sent = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.url?.path, "/v1/deploy-plans/\(plan.uuidString)/reject")
        var body = try XCTUnwrap(try JSONSerialization.jsonObject(with: sent.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(body["reason"] as? String, "Erst Montag")
        _ = try await client.rejectDeployPlan(id: plan, reason: "  ")
        body = try XCTUnwrap(try JSONSerialization.jsonObject(with: MockURLProtocol.seen.last?.httpBody ?? Data()) as? [String: Any])
        XCTAssertNil(body["reason"])
    }

    /// The answer of a decision got lost while the server still writes: the app asks again until the run is over, also
    /// after a failed read (like the PWA).
    func testARunningPlanIsFollowedUntilItIsOver() async throws {
        func plan(_ state: String) -> Data {
            Data(#"{"id":"\#(self.plan.uuidString)","targetID":"\#(self.project.uuidString)","targetName":"Webseite","kind":"upload","state":"\#(state)","summary":{"upload":1,"delete":0,"unchanged":0,"serverOnly":0},"files":[],"blockers":[],"blocked":false,"overridable":false,"overrideDrift":false,"written":[]}"#.utf8)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: InMemoryTokenStore())
        var answers = [(200, plan("running")), (500, Data()), (200, plan("succeeded"))]
        MockURLProtocol.seen = []
        MockURLProtocol.handler = { _ in answers.isEmpty ? (500, Data()) : answers.removeFirst() }
        let over = try await client.finishedDeployPlan(id: self.plan, every: .milliseconds(1))
        XCTAssertEqual(over.state, "succeeded")
        XCTAssertEqual(MockURLProtocol.seen.count, 3)
    }
}
