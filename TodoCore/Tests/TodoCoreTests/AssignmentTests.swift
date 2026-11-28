import XCTest
@testable import TodoCore

/// Responsibility (backend ADR 0043, contracts/assignments.yaml 1.1.0, push.yaml 1.4.0; card E9300901).
final class AssignmentTests: XCTestCase {
    let store = InMemoryTokenStore()
    var client: APIClient!
    let tid = UUID(), pid = UUID(), qid = UUID(), rid = UUID(), me = UUID(), other = UUID()

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func reply(_ s: String) { MockURLProtocol.handler = { _ in (200, Data(s.utf8)) } }
    private var last: URLRequest { MockURLProtocol.seen.last! }
    private func low(_ id: UUID) -> String { id.uuidString.lowercased() }

    private var taskJSON: String {
        #"{"id":"\#(tid)","projectID":"\#(pid)","title":"Beet","description":"","status":"open","version":4,"assigneeID":"\#(me)","assigneeName":"Bert","planning":{"priority":1,"reminders":[]},"somethingNew":true}"#
    }
    private var questionJSON: String {
        #"{"id":"\#(qid)","taskID":"\#(tid)","taskTitle":"Beet","projectID":"\#(pid)","projectName":"Garten","askedByType":"Person","prompt":"Womit?","options":["A","B"],"blocking":true,"state":"open","version":2,"assigneeID":"\#(me)","assigneeName":"Bert"}"#
    }
    private var reviewJSON: String {
        #"{"id":"\#(rid)","taskID":"\#(tid)","projectID":"\#(pid)","state":"pending","requestedByType":"Person","summary":"Fertig","reviewerID":"\#(me)","assigneeID":"\#(me)","assigneeName":"Bert","version":1}"#
    }

    // MARK: Routes

    func testForMeReadsAllThreeListsWithNames() async throws {
        reply(#"{"generatedAt":"2026-11-28T10:00:00Z","tasks":[\#(taskJSON)],"questions":[\#(questionJSON)],"reviews":[\#(reviewJSON)],"truncated":true}"#)
        let mine = try await client.forMe()
        XCTAssertEqual(last.httpMethod, "GET"); XCTAssertEqual(last.url?.path, "/v1/for-me")
        XCTAssertEqual(mine.tasks.map(\.id), [tid]); XCTAssertEqual(mine.tasks.first?.assigneeID, me)
        XCTAssertEqual(mine.questions.first?.assigneeName, "Bert"); XCTAssertEqual(mine.reviews.first?.assigneeName, "Bert")
        XCTAssertEqual(mine.reviews.first?.reviewerID, me)
        XCTAssertTrue(mine.truncated); XCTAssertEqual(mine.count, 3); XCTAssertFalse(mine.isEmpty)
    }

    func testAssigneesOfAProject() async throws {
        reply(#"[{"userID":"\#(me)","displayName":"Bert","assignableTo":["task","question","later_kind"],"isMe":true},{"userID":"\#(other)","displayName":"Anna","assignableTo":["task","question","review"],"isMe":false}]"#)
        let people = try await client.assignees(projectID: pid)
        XCTAssertEqual(last.url?.path, "/v1/projects/\(low(pid))/assignees")
        XCTAssertEqual(people.candidates(for: .task).map(\.displayName), ["Bert", "Anna"])
        XCTAssertEqual(people.candidates(for: .review).map(\.displayName), ["Anna"])
    }

    func testSettingAndRemovingSendsTheKeyToTheAssigneeRoutes() async throws {
        reply(taskJSON)
        let task = try await client.setTaskAssignee(tid, to: me)
        XCTAssertEqual(last.httpMethod, "PUT"); XCTAssertEqual(last.url?.path, "/v1/tasks/\(low(tid))/assignee")
        XCTAssertEqual(task.assigneeID, me)
        XCTAssertEqual(bodyText(last).lowercased(), #"{"assigneeid":"\#(low(me))"}"#)
        _ = try await client.setTaskAssignee(tid, to: nil)
        XCTAssertEqual(bodyText(last), #"{"assigneeID":null}"#, "removing sends an explicit null, never an empty body")
        reply(questionJSON)
        _ = try await client.setQuestionAssignee(qid, to: other)
        XCTAssertEqual(last.url?.path, "/v1/questions/\(low(qid))/assignee")
        reply(reviewJSON)
        _ = try await client.setReviewAssignee(rid, to: nil)
        XCTAssertEqual(last.url?.path, "/v1/reviews/\(low(rid))/assignee")
        XCTAssertEqual(bodyText(last), #"{"assigneeID":null}"#)
    }

    private func bodyText(_ request: URLRequest) -> String { String(decoding: request.httpBody ?? Data(), as: UTF8.self) }

    func testFeedEntriesSayWhomTheyConcern() throws {
        let json = #"{"id":"q1","kind":"question","projectID":"\#(pid)","projectName":"G","taskID":"\#(tid)","taskTitle":"B","taskVersion":1,"title":"Womit?","options":[],"blocking":false,"questionID":"\#(qid)","actions":[],"concernsMe":false,"assigneeID":"\#(other)","assigneeName":"Anna"}"#
        let item = try JSONDecoder().decode(FeedNeedsYou.self, from: Data(json.utf8))
        XCTAssertEqual(item.concernsMe, false); XCTAssertEqual(item.assigneeID, other); XCTAssertEqual(item.assigneeName, "Anna")
    }

    // MARK: Rules (mirror of the PWA; the server decides)

    func testOnlyTheNamedReviewerOrTheManagementDecidesAndHandsOver() {
        XCTAssertTrue(AssignmentRules.mayDecideReview(reviewerID: nil, me: me, role: .edit))
        XCTAssertTrue(AssignmentRules.mayDecideReview(reviewerID: me, me: me, role: .edit))
        XCTAssertFalse(AssignmentRules.mayDecideReview(reviewerID: other, me: me, role: .edit))
        XCTAssertTrue(AssignmentRules.mayDecideReview(reviewerID: other, me: me, role: .manage))
        XCTAssertTrue(AssignmentRules.mayHandOver(.review, reviewerID: me, me: me, role: .edit, runner: false))
        XCTAssertFalse(AssignmentRules.mayHandOver(.review, reviewerID: other, me: me, role: .edit, runner: false))
        XCTAssertFalse(AssignmentRules.mayHandOver(.review, reviewerID: me, me: me, role: .comment, runner: false))
        XCTAssertTrue(AssignmentRules.mayHandOver(.question, reviewerID: nil, me: me, role: .edit, runner: false))
        XCTAssertFalse(AssignmentRules.mayHandOver(.question, reviewerID: nil, me: me, role: .comment, runner: false))
        XCTAssertFalse(AssignmentRules.mayHandOver(.question, reviewerID: nil, me: me, role: .manage, runner: true))
        XCTAssertFalse(AssignmentRules.mayHandOver(.task, reviewerID: nil, me: me, role: nil, runner: false))
    }

    func testNameComesFromTheServerThenTheListThenNobodyKnows() {
        let people = [Assignee(userID: other, displayName: "Anna", assignableTo: ["task"], isMe: false)]
        XCTAssertEqual(AssignmentRules.name(of: other, serverName: "Anna S.", people: people), "Anna S.")
        XCTAssertEqual(AssignmentRules.name(of: other, serverName: nil, people: people), "Anna")
        XCTAssertNil(AssignmentRules.name(of: me, serverName: " ", people: people))
        XCTAssertEqual(AssignmentRules.name(of: me, serverName: nil, people: [], me: (me, "Bert")), "Bert")
        XCTAssertNil(AssignmentRules.name(of: nil, serverName: "Anna", people: people))
    }

    // MARK: Saving keeps the responsible person

    func testTheCacheKeepsTheResponsiblePerson() throws {
        let cache = try SQLiteSyncStore(path: ":memory:")
        var batch = SyncBatch()
        batch.taskUpserts = [TodoTask(id: tid, projectID: pid, title: "Beet", assigneeID: me)]
        try cache.commit(batch)
        XCTAssertEqual(try cache.load().tasks[tid]?.assigneeID, me)
    }

    /// A cache written before the app knew `assigneeID` is read again from the start (the queue stays).
    func testAnOlderCacheIsPulledAgain() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("assign-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try SQLiteSyncStore(path: url.path)
            var batch = SyncBatch(); batch.cursor = "c42"; try old.commit(batch)
            try old.testOnlySetSchema("3")
        }
        XCTAssertEqual(try SQLiteSyncStore(path: url.path).load().cursor, "c0")
    }

    func testOfflineEditsKeepTheResponsiblePersonAndNeverSendIt() async throws {
        let memory = InMemorySyncStore()
        var batch = SyncBatch()
        batch.projectUpserts = [Project(id: pid, parentID: nil, name: "Garten", version: 1)]
        batch.taskUpserts = [TodoTask(id: tid, projectID: pid, title: "Beet", version: 3, assigneeID: me, assigneeName: "Bert"),
                             TodoTask(id: qid, projectID: pid, title: "Zaun", version: 1, assigneeID: other)]
        try memory.commit(batch)
        let engine = try SyncEngine(client: client, store: memory)
        var snapshot = try await engine.updateTask(tid, TaskUpdate(title: "Beet neu", status: .inProgress))
        var task = try XCTUnwrap(snapshot.tasks.first { $0.id == tid })
        XCTAssertEqual(task.title, "Beet neu"); XCTAssertEqual(task.assigneeID, me); XCTAssertEqual(task.assigneeName, "Bert")
        snapshot = try await engine.moveTask(tid, toColumn: nil, index: 0)
        task = try XCTUnwrap(snapshot.tasks.first { $0.id == tid })
        XCTAssertEqual(task.assigneeID, me, "reordering keeps it")
        XCTAssertEqual(snapshot.tasks.first { $0.id == qid }?.assigneeID, other, "also on the cards that only move down")
        let queued = try memory.load().queue.map(\.mutation)
        let sent = String(decoding: try JSONEncoder().encode(queued), as: UTF8.self)
        XCTAssertFalse(sent.contains("assignee"), "assigning runs only over the assignee routes")
    }

    // MARK: Push

    private func link(_ kind: String, subject: UUID?, task: UUID?) -> PushLink? {
        var info: [AnyHashable: Any] = ["kind": kind, "projectID": pid.uuidString]
        info["taskID"] = task?.uuidString; info["subjectID"] = subject?.uuidString
        return PushPayload(userInfo: info).link
    }

    func testPushTapOpensTheQuestionOrTheReviewItself() {
        XCTAssertEqual(link("question", subject: qid, task: tid), .card(taskID: tid, projectID: pid, focus: .question(qid)))
        XCTAssertEqual(link("review", subject: rid, task: tid), .card(taskID: tid, projectID: pid, focus: .review(rid)))
        XCTAssertEqual(link("question", subject: nil, task: tid), .card(taskID: tid, projectID: pid, focus: .question(nil)))
        // Without a card there is nothing to open directly: the command center as before.
        XCTAssertEqual(link("review", subject: rid, task: nil), .commandCenter(taskID: nil, projectID: pid))
    }

    func testAssignmentPushOpensTheCard() {
        XCTAssertEqual(link("assignment", subject: nil, task: tid), .task(taskID: tid, projectID: pid))
        XCTAssertEqual(PushPayload(userInfo: ["kind": "assignment", "taskID": tid.uuidString]).kind, .assignment)
        XCTAssertEqual(PushGrouping.summaryFormatKey(category: PushIdentifiers.assignment), "push.summary.assignments")
        XCTAssertEqual(PushIdentifiers.assignment, "TODO_ASSIGNMENT")
    }

    func testTheCardLinkWaitsForItsProjectLikeTheOthers() {
        let link = PushLink.card(taskID: tid, projectID: pid, focus: .review(rid))
        XCTAssertEqual(link.requiredProjectID, pid)
        XCTAssertEqual(link.readiness(knownProjects: [], initialDataLoaded: false), .wait)
    }
}
