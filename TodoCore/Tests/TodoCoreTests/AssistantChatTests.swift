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

    func testPairedButUnfitRunnerIsNamed() {
        func device(_ label: String, paired: Bool = true, revoked: Date? = nil, off: [String] = [], seen: Date? = nil) -> RunnerDevice {
            RunnerDevice(id: UUID(), label: label, paired: paired, revokedAt: revoked, activeRunCount: 0, bindings: [],
                         disabledCapabilities: off, lastSeenAt: seen)
        }
        let seen = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(RunnerGap(devices: [device("Wächter"), device("Linos MacBook Pro", seen: seen)]),
                       RunnerGap(name: "Linos MacBook Pro", disabled: false))
        XCTAssertEqual(RunnerGap(devices: [device("Neu", seen: seen), device("Mini", off: ["assistent"])]),
                       RunnerGap(name: "Mini", disabled: true))
        XCTAssertNil(RunnerGap(devices: [device("offen", paired: false), device("weg", revoked: seen)]))

        var status = AssistantStatus(available: true)
        status.gap = RunnerGap(name: "Mac", disabled: false)
        XCTAssertEqual(status.composerLine(waiting: false), .unfit)
        status.gap = RunnerGap(name: "Mac", disabled: true)
        XCTAssertEqual(status.composerLine(waiting: true), .disabled)
        status.paired = true
        XCTAssertEqual(status.composerLine(waiting: false), .offline, "a runner that answers wins over the gap")
    }

    func testSourceAndHistoryWording() {
        XCTAssertEqual(AssistantWording.shortDate("2026-12-02T09:00:00Z"), "2.12.")
        XCTAssertNil(AssistantWording.shortDate(nil))
        XCTAssertEqual(AssistantWording.messageCount(1), "1 Nachricht")
        XCTAssertEqual(AssistantWording.messageCount(4), "4 Nachrichten")
    }

    // MARK: Comment and order to the brain (card 94781A2B, concept §10.5, contract assistant-chat 1.1.0)

    private func action(_ kind: String, _ state: String, canSend: Bool = true) throws -> AssistantAction {
        let json = """
        {"kind":"\(kind)","state":"\(state)","text":"Mockups ergänzen","taskID":"\(task)","taskTitle":"Chat","projectID":"\(project)",
         "projectName":"Todolino","canSend":\(canSend)}
        """
        return try APIClient.decoder.decode(AssistantAction.self, from: Data(json.utf8))
    }

    func testAnswerCarriesItsProposal() throws {
        let json = """
        {"id":"\(UUID())","conversationID":"\(UUID())","role":"assistant","text":"","createdAt":"2026-12-08T10:00:00Z","state":"answered",
         "action":{"kind":"brain_order","state":"proposed","text":"Mockups ergänzen","taskID":"\(task)","taskTitle":"Chat","canSend":true}}
        """
        let m = try APIClient.decoder.decode(AssistantMessage.self, from: Data(json.utf8))
        XCTAssertEqual(m.action?.kind, .brainOrder)
        XCTAssertEqual(m.action?.state, .proposed)
        XCTAssertNil(m.action?.projectName)
        XCTAssertFalse(m.hasBubble, "an answer that is only a proposal has no empty bubble")
        XCTAssertTrue(message(.assistant, .answered).hasBubble)
    }

    func testButtonsFollowStateAndRight() throws {
        XCTAssertEqual(try action("comment", "proposed").buttons(), [.send, .edit, .discard])
        XCTAssertEqual(try action("brain_order", "proposed").buttons(), [.send, .edit, .discard])
        XCTAssertEqual(try action("brain_order", "proposed").buttons(editing: true), [.send, .edit], "while editing only one way to give up")
        XCTAssertEqual(try action("brain_order", "proposed", canSend: false).buttons(), [.askRole, .open, .discard], "no send button, but a way forward")
        XCTAssertEqual(try action("brain_order", "proposed", canSend: false).buttons(roleAsked: true), [.open, .discard])
        XCTAssertEqual(try action("comment", "sent").buttons(), [.open, .withdraw])
        XCTAssertEqual(try action("comment", "discarded").buttons(), [])
        XCTAssertEqual(try action("brain_order", "withdrawn").buttons(), [.open])
        XCTAssertEqual(try action("comment", "withdrawn").buttons(), [.open])
        XCTAssertEqual(try action("comment", "proposed").shownText, "„Mockups ergänzen“", "a comment is quoted in its exact words")
        XCTAssertEqual(try action("brain_order", "proposed").shownText, "Mockups ergänzen")
    }

    func testActionRequestCarriesOnlyTheChangedWording() throws {
        func body(_ text: String?) throws -> [String: String]? {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(AssistantActionBody(text: text))) as? [String: String]
        }
        XCTAssertEqual(try body(nil), [:])
        XCTAssertEqual(try body("Neu"), ["text": "Neu"])
        XCTAssertEqual(AssistantActionVerb.withdraw.path(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!),
                       "v1/assistant/messages/00000000-0000-0000-0000-000000000001/action/withdraw")
    }

    func testAnotherCardIsSentAsItsID() throws {
        let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, card = UUID()
        XCTAssertEqual(AssistantActionTargetBody.path(id), "v1/assistant/messages/00000000-0000-0000-0000-000000000001/action/target")
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AssistantActionTargetBody(taskID: card))) as? [String: String]
        XCTAssertEqual(body, ["taskID": card.uuidString])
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

/// Card 152C59C9: switch between the API and the runner.
final class AssistantRouteTests: XCTestCase {
    private func status(_ json: String) throws -> AssistantStatus {
        try APIClient.decoder.decode(AssistantStatus.self, from: Data(json.utf8))
    }

    private func message(_ role: AssistantMessage.Role, route: AssistantRoute?, state: AssistantMessage.State = .answered,
                         error: String? = nil) -> AssistantMessage {
        AssistantMessage(id: UUID(), conversationID: UUID(), role: role, text: "t", createdAt: Date(), state: state,
                         waitReason: nil, retryAt: nil, progress: nil, error: error, sources: nil, route: route)
    }

    func testStatusOfAnOldServerHasNoRoutes() throws {
        let old = try status(#"{"available":true,"runner":"online"}"#)
        XCTAssertFalse(old.supportsRoutes)
        XCTAssertEqual(old.chosenRoute, .runner)
        XCTAssertNil(old.apiBlock)
        XCTAssertNil(old.sendBlock)
    }

    func testStatusCarriesChoiceAndReason() throws {
        let s = try status(#"{"available":true,"route":"api","api":{"reason":"limit_reached"}}"#)
        XCTAssertTrue(s.supportsRoutes)
        XCTAssertEqual(s.chosenRoute, .api)
        XCTAssertEqual(s.sendBlock, .limitReached)
        XCTAssertEqual(s.composerLine(waiting: false), .apiBlocked)
        let usable = try status(#"{"available":true,"route":"api","api":{"reason":null}}"#)
        XCTAssertNil(usable.sendBlock)
    }

    func testStatusCarriesSpendAndLimit() throws {
        let s = try status(#"{"available":true,"route":"api","api":{"reason":null,"spentUSD":0.034,"limitUSD":200}}"#)
        XCTAssertEqual(s.budget, AssistantBudget(spentUSD: 0.034, limitUSD: 200))
        XCTAssertEqual(s.budget?.spentText, "0,03")
        XCTAssertNil(try status(#"{"available":true,"route":"api","api":{"reason":"no_key"}}"#).budget)
    }

    func testTheLimitEndsWithTheNextMonthInUTC() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T23:30:00Z"))
        XCTAssertEqual(AssistantBudget.resetDay(after: now), "1. Januar")
    }

    func testAnUnusableAPIDoesNotBlockTheRunner() throws {
        let s = try status(#"{"available":true,"route":"runner","api":{"reason":"no_key"}}"#)
        XCTAssertEqual(s.apiBlock, .noKey)
        XCTAssertNil(s.sendBlock)
    }

    func testEveryReason() {
        XCTAssertEqual(AssistantAPIBlock(reason: "no_account_right"), .noAccountRight)
        XCTAssertEqual(AssistantAPIBlock(reason: "no_key"), .noKey)
        XCTAssertEqual(AssistantAPIBlock(reason: "limit_reached"), .limitReached)
        XCTAssertEqual(AssistantAPIBlock(reason: "project_not_released"), .projectNotReleased)
        XCTAssertEqual(AssistantAPIBlock(reason: "something_new"), .other, "an unknown reason still blocks")
        XCTAssertNil(AssistantAPIBlock(reason: nil))
        XCTAssertEqual(AssistantAPIBlock(conflict: "api_no_key"), .noKey)
        XCTAssertNil(AssistantAPIBlock(conflict: "role_already_granted"))
    }

    func testAPIFailuresAreNamed() {
        for (error, failure) in [("api_error", AssistantAPIFailure.error), ("api_limit", .limit), ("api_unavailable", .unavailable)] {
            XCTAssertEqual(message(.user, route: .api, state: .failed, error: error).notice, .apiFailed(failure))
        }
    }

    func testAskSendsTheRouteTheOneSees() throws {
        func body(_ route: AssistantRoute?) throws -> [String: Any]? {
            let ask = AssistantAsk(text: "Hallo", conversationID: nil, clientUUID: UUID(), context: .none, route: route)
            return try JSONSerialization.jsonObject(with: JSONEncoder().encode(ask)) as? [String: Any]
        }
        XCTAssertEqual(try body(.api)?["route"] as? String, "api")
        XCTAssertNil(try body(nil)?["route"], "an old server gets no new field")
    }

    func testMessageRouteDecodesAndDefaultsToNil() throws {
        func decode(_ extra: String) throws -> AssistantMessage {
            let json = #"{"id":"\#(UUID())","conversationID":"\#(UUID())","role":"assistant","text":"x","createdAt":"2026-12-25T10:00:00Z","state":"answered"\#(extra)}"#
            return try APIClient.decoder.decode(AssistantMessage.self, from: Data(json.utf8))
        }
        XCTAssertEqual(try decode(#","route":"api""#).route, .api)
        XCTAssertNil(try decode("").route)
    }

    func testRouteSwitchesAreMarkedAtTheFirstQuestionAfterThem() {
        let first = message(.user, route: .api), answer = message(.assistant, route: .api)
        let second = message(.user, route: .runner), reply = message(.assistant, route: .runner)
        XCTAssertEqual(AssistantRules.routeSwitches([first, answer, second, reply]), [second.id: .runner])
        XCTAssertEqual(AssistantRules.routeSwitches([message(.user, route: nil), message(.user, route: nil)]), [:])
    }

    func testTheLineUnderTheFieldDoesNotPromiseABlockedAPI() {
        var status = AssistantStatus(available: true, route: .api)
        XCTAssertEqual(status.composerLine(waiting: false), .api)
        status.apiBlock = .limitReached
        XCTAssertEqual(status.composerLine(waiting: false), .apiBlocked)
    }
}
