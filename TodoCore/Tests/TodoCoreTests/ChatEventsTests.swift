import XCTest
@testable import TodoCore

/// Card 35024EC5: review, question and done lines between the messages of the project chat, like `eventLine` and `timeline`
/// of `web/src/lib/chat.ts` (source: `GET /v1/activity`, no new storage).
final class ChatEventsTests: XCTestCase {
    private let project = UUID()
    private let task = UUID()

    private func item(_ kind: String, actorType: String = "Integration", actor: String? = "Claude", title: String? = "Chat sichtbar machen",
                      at seconds: TimeInterval = 100, taskID: UUID? = nil, id: UUID = UUID()) -> ActivityItem {
        let json = """
        {"source":"task","id":"\(id.uuidString)","projectID":"\(project.uuidString)","projectName":"Todolino",
         "taskID":"\((taskID ?? task).uuidString)",
         "taskTitle":\(title.map { "\"\($0)\"" } ?? "null"),"sequence":1,"actorType":"\(actorType)","actorID":"\(UUID().uuidString)",
         "actorName":\(actor.map { "\"\($0)\"" } ?? "null"),"kind":"\(kind)","createdAt":"\(ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: seconds)))"}
        """
        return try! APIClient.decoder.decode(ActivityItem.self, from: Data(json.utf8))
    }

    private func message(_ body: String, at seconds: TimeInterval) -> ChatMessage {
        ChatMessage(id: UUID(), authorID: UUID(), authorName: "Vaty", isAgent: false, agentName: nil, body: body, createdAt: Date(timeIntervalSince1970: seconds))
    }

    // MARK: Words

    func testReviewQuestionAndDoneLines() {
        XCTAssertEqual(ChatEvents.line(item("review.requested")), "Claude (Agent) hat ein Review angefragt: #Chat sichtbar machen")
        XCTAssertEqual(ChatEvents.line(item("question.asked")), "Claude (Agent) hat eine Rückfrage gestellt: #Chat sichtbar machen")
        XCTAssertEqual(ChatEvents.line(item("task.status_changed"), done: true), "Claude (Agent) hat die Karte erledigt: #Chat sichtbar machen")
    }

    func testStatusChangeWithoutDoneIsNoLine() {
        XCTAssertNil(ChatEvents.line(item("task.status_changed"), done: false), "only a card that is done now reads as done")
    }

    func testOtherKindsAreNoChatEvents() {
        for kind in ["comment.created", "task.created", "agent.released", "plan.written", "unknown.kind"] {
            XCTAssertNil(ChatEvents.line(item(kind), done: true), kind)
        }
    }

    func testPersonByNameAgentWithSuffixAndMissingNames() {
        XCTAssertEqual(ChatEvents.line(item("review.requested", actorType: "Person", actor: "Vaty")), "Vaty hat ein Review angefragt: #Chat sichtbar machen")
        XCTAssertEqual(ChatEvents.line(item("review.requested", actorType: "Person", actor: nil)), "Jemand hat ein Review angefragt: #Chat sichtbar machen")
        XCTAssertEqual(ChatEvents.line(item("review.requested", actor: "Claude (Agent)")), "Claude (Agent) hat ein Review angefragt: #Chat sichtbar machen")
        XCTAssertEqual(ChatEvents.line(item("review.requested", actor: " ")), "Agent hat ein Review angefragt: #Chat sichtbar machen")
        XCTAssertEqual(ChatEvents.line(item("question.asked", actorType: "Run", actor: "Runner")), "Runner (Agent) hat eine Rückfrage gestellt: #Chat sichtbar machen")
    }

    func testCardWithoutAccessHasNoTitle() {
        XCTAssertEqual(ChatEvents.line(item("review.requested", title: nil)), "Claude (Agent) hat ein Review angefragt: Karte ohne Zugriff")
        XCTAssertEqual(ChatEvents.line(item("review.requested", title: "  ")), "Claude (Agent) hat ein Review angefragt: Karte ohne Zugriff")
    }

    // MARK: Timeline

    func testTimelineOrdersByTimeAndMessageComesFirstOnATie() {
        let m1 = message("Hallo", at: 100)
        let m2 = message("Danke", at: 300)
        let review = item("review.requested", at: 200)
        let question = item("question.asked", at: 300)
        let entries = ChatEvents.timeline(messages: [m2, m1], events: [question, review])
        XCTAssertEqual(entries.count, 4)
        XCTAssertEqual(entries[0], .message(m1))
        guard case .event(_, let first, _) = entries[1] else { return XCTFail("review line second") }
        XCTAssertTrue(first.contains("Review"), first)
        XCTAssertEqual(entries[2], .message(m2), "tie: the message comes first")
        guard case .event(_, let last, _) = entries[3] else { return XCTFail("question line last") }
        XCTAssertTrue(last.contains("Rückfrage"), last)
    }

    func testTimelineUsesDoneCardsAndDropsOtherKinds() {
        let finished = item("task.status_changed", at: 10)
        let moved = item("task.status_changed", at: 20, taskID: UUID())
        let noise = item("comment.created", at: 30)
        let entries = ChatEvents.timeline(messages: [], events: [finished, moved, noise], doneTasks: [task])
        XCTAssertEqual(entries.count, 1, "a status change counts only for a card that is done now; comments are no lines")
        guard case .event(let id, let text, _) = entries[0] else { return XCTFail("event expected") }
        XCTAssertEqual(id, finished.id)
        XCTAssertTrue(text.contains("erledigt"), text)
    }

    /// Acceptance f-d2bc91db: take over, review, accept writes three status changes; only the last one made the card done.
    func testOnlyTheLastStatusChangeOfADoneCardReadsAsDone() {
        let claimed = item("task.status_changed", at: 10)
        let review = item("review.requested", at: 20)
        let inReview = item("task.status_changed", at: 21)
        let accepted = item("task.status_changed", actorType: "Person", actor: "Vaty", at: 30)
        let entries = ChatEvents.timeline(messages: [], events: [accepted, claimed, inReview, review], doneTasks: [task])
        let texts = entries.compactMap { entry -> String? in if case .event(_, let t, _) = entry { t } else { nil } }
        XCTAssertEqual(texts, ["Claude (Agent) hat ein Review angefragt: #Chat sichtbar machen", "Vaty hat die Karte erledigt: #Chat sichtbar machen"])
    }

    func testEachDoneCardGetsItsOwnDoneLine() {
        let other = UUID()
        let a1 = item("task.status_changed", at: 10)
        let a2 = item("task.status_changed", at: 20)
        let b1 = item("task.status_changed", at: 15, taskID: other)
        let entries = ChatEvents.timeline(messages: [], events: [a1, a2, b1], doneTasks: [task, other])
        XCTAssertEqual(entries.count, 2)
    }

    func testKindsAskedFromTheFeed() {
        XCTAssertEqual(Set(ChatEvents.kinds), ["review.requested", "question.asked", "task.status_changed"])
    }
}
