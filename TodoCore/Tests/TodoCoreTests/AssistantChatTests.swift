import Foundation
import XCTest
@testable import TodoCore

/// Card F23E453D (Chat 10b App): rules of the assistant, the same as `web/src/lib/sideAssistant.ts`, and the way of its pushes.
final class AssistantChatTests: XCTestCase {
    private let task = UUID(), project = UUID()

    private func message(_ role: AssistantMessage.Role, _ state: AssistantMessage.State, wait: String? = nil, error: String? = nil,
                         progress: String? = nil, retryAt: Date? = nil, id: UUID = UUID()) -> AssistantMessage {
        AssistantMessage(id: id, conversationID: UUID(), role: role, text: "t", createdAt: Date(), state: state,
                         waitReason: wait, retryAt: retryAt, progress: progress, error: error, sources: nil)
    }

    func testDecodesServerShapes() throws {
        let json = """
        {"id":"\(UUID())","conversationID":"\(UUID())","role":"user","text":"Hallo","createdAt":"2026-12-07T10:00:00Z",
         "state":"waiting","waitReason":"runner_offline"}
        """
        let m = try APIClient.decoder.decode(AssistantMessage.self, from: Data(json.utf8))
        XCTAssertEqual(m.notice, .runnerOffline)
        let status = try APIClient.decoder.decode(AssistantStatus.self, from: Data(#"{"available":true}"#.utf8))
        XCTAssertTrue(status.available)
        XCTAssertFalse(status.paired, "missing fields are false")
    }

    func testNoticeUnderAQuestion() {
        XCTAssertEqual(message(.user, .sent).notice, .working(progress: nil))
        XCTAssertEqual(message(.user, .answering, progress: "Liest 14 Karten …").notice, .working(progress: "Liest 14 Karten …"))
        XCTAssertEqual(message(.user, .answering, progress: "  ").notice, .working(progress: nil))
        XCTAssertEqual(message(.user, .waiting, wait: "runner_offline").notice, .runnerOffline)
        let at = Date()
        XCTAssertEqual(message(.user, .waiting, wait: "limit", retryAt: at).notice, .limit(retryAt: at))
        XCTAssertEqual(message(.user, .failed, error: "connection").notice, .failed(byRunner: false))
        XCTAssertEqual(message(.user, .failed, error: "runner_failed").notice, .failed(byRunner: true))
        XCTAssertNil(message(.user, .answered).notice)
        XCTAssertNil(message(.assistant, .answered).notice)
    }

    func testOpenQuestionPollingAndWithdraw() {
        let open = message(.user, .answering)
        XCTAssertEqual(AssistantRules.pendingQuestion([message(.user, .answered), message(.assistant, .answered), open])?.id, open.id)
        XCTAssertNil(AssistantRules.pendingQuestion([open, message(.assistant, .answered)]))
        XCTAssertTrue(AssistantRules.needsPolling([message(.user, .sent)]))
        XCTAssertTrue(AssistantRules.needsPolling([message(.user, .waiting)]))
        XCTAssertFalse(AssistantRules.needsPolling([message(.user, .failed), message(.assistant, .answered)]))
        XCTAssertTrue(message(.user, .waiting).canWithdraw)
        XCTAssertTrue(message(.user, .answering).canWithdraw)
        XCTAssertFalse(message(.user, .failed).canWithdraw)
        XCTAssertFalse(message(.assistant, .answered).canWithdraw)
    }

    func testContextOpenCardWinsOverProject() {
        let card = AssistantViewContext.derive(project: (project, "Todolino"), card: (task, "Chat", project))
        XCTAssertEqual(card, .task(id: task, projectID: project, label: "Chat"))
        XCTAssertEqual(AssistantViewContext.derive(project: (project, "Todolino"), card: nil), .project(id: project, label: "Todolino"))
        XCTAssertEqual(AssistantViewContext.derive(project: nil, card: nil), .none)
    }

    func testRequestCarriesViewAndLinkedCards() throws {
        let other = UUID()
        let text = "Was ist bei \(ChatRefs.cardToken(title: "Karte", id: other)) und \(ChatRefs.cardToken(title: "Offen", id: task)) offen? "
        let ask = AssistantAsk(text: text, conversationID: nil, clientUUID: UUID(), context: .task(id: task, projectID: project, label: "Offen"))
        XCTAssertEqual(ask.text, text.trimmingCharacters(in: .whitespaces))
        XCTAssertEqual(ask.context?.taskID, task)
        XCTAssertEqual(ask.context?.projectID, project)
        XCTAssertEqual(ask.context?.linkedTaskIDs, [other], "the open card is not linked twice")
        XCTAssertNil(AssistantAsk(text: "Hallo", conversationID: nil, clientUUID: UUID(), context: .none).context)
    }

    func testSuggestionsFollowTheView() {
        XCTAssertEqual(AssistantViewContext.task(id: task, projectID: nil, label: "x").suggestions, [.summaryCard, .openPoints, .today])
        XCTAssertEqual(AssistantViewContext.project(id: project, label: "Todolino").suggestions, [.today, .summaryProject("Todolino"), .overdue])
        XCTAssertEqual(AssistantViewContext.none.suggestions, [.today, .overdue, .week])
    }

    func testRunnerAwayAndRequestStep() {
        var status = AssistantStatus(available: true, runner: "offline", paired: true, notify: true)
        XCTAssertEqual(status.composerLine(waiting: false), .offline)
        status.paired = false
        XCTAssertEqual(status.composerLine(waiting: false), .unpaired)
        status.runner = "online"
        XCTAssertEqual(status.composerLine(waiting: false), .online)
        XCTAssertEqual(status.composerLine(waiting: true), .unpaired, "the line follows the box above it")

        XCTAssertEqual(AssistantStatus(available: false, canAskLino: true).requestStep, .ask)
        XCTAssertEqual(AssistantStatus(available: false, requested: true, canAskLino: true).requestStep, .asked)
        XCTAssertEqual(AssistantStatus(available: false, canAskLino: true, declined: true).requestStep, .declined)
        XCTAssertEqual(AssistantStatus(available: false).requestStep, .unavailable)
    }

    func testSourceAndHistoryWording() {
        XCTAssertEqual(AssistantWording.shortDate("2026-12-02T09:00:00Z"), "2.12.")
        XCTAssertNil(AssistantWording.shortDate(nil))
        XCTAssertEqual(AssistantWording.messageCount(1), "1 Nachricht")
        XCTAssertEqual(AssistantWording.messageCount(4), "4 Nachrichten")
    }

    // MARK: Pushes (7B4DCABF, concept §10.10: the tap opens exactly this conversation)

    func testAnswerPushOpensItsConversation() {
        let conversation = UUID(), job = UUID()
        let payload = PushPayload(userInfo: ["kind": "assistant", "subjectID": job.uuidString,
                                             "aps": ["category": "TODO_ASSISTANT", "thread-id": conversation.uuidString]])
        XCTAssertEqual(payload.kind, .assistant)
        XCTAssertEqual(payload.link, .assistant(conversationID: conversation, subjectID: job))
        XCTAssertNil(payload.link?.requiredProjectID)
    }

    func testRequestAndDecisionPushCarryOnlyTheSubject() {
        let request = UUID()
        let payload = PushPayload(userInfo: ["kind": "assistant", "subjectID": request.uuidString, "aps": ["category": "TODO_ASSISTANT"]])
        XCTAssertEqual(payload.link, .assistant(conversationID: nil, subjectID: request))
    }

    func testNotificationCategoryCanBeSwitchedOff() throws {
        XCTAssertTrue(PushCategory.allCases.contains(.assistant))
        var categories = PushCategories()
        XCTAssertTrue(categories[.assistant], "server default: on")
        categories[.assistant] = false
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(categories)) as? [String: Bool]
        XCTAssertEqual(sent?["assistant"], false)
    }
}
