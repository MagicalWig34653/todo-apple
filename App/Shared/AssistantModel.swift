import Foundation
import SwiftUI
import TodoCore

// MARK: Assistant (Chat 10b App, concept §10.4–10.12). The server decides access and writes the answers; this only holds
// what the sheet (iPhone) or the right column (iPad, Mac) shows. One per session, owned by `AppModel`.

@MainActor @Observable
final class AssistantModel {
    private(set) var isOpen = false
    var showsHistory = false

    var status: AssistantStatus?
    var statusFailed = false
    /// Status and the newest conversation of this opening are there.
    var started = false

    var conversations: [AssistantConversation]?
    var historyFailed = false
    var deleteFailed = false

    /// Shown conversation; nil = a new one (the first question creates it).
    private(set) var conversationID: UUID?
    var messages: [AssistantMessage]?
    var loadFailed = false

    var draft = ""
    /// Picked references in the draft: shown form -> token (see `ChatPickList`).
    var draftRefs: [String: String] = [:]
    struct Outgoing: Equatable {
        enum State: Equatable { case sending, failed, rejected(String) }
        let ask: AssistantAsk
        var state: State
    }
    var outgoing: Outgoing?
    var busyID: UUID?
    var actionFailed = false
    /// Changed wording of a proposal (no entry = not editing) and what went wrong with it, by message.
    var actionDrafts: [UUID: String] = [:]
    var actionErrors: [UUID: String] = [:]
    /// The proposal whose wording has the keyboard: the question field gives way so its buttons stay reachable.
    var editingAction: UUID?
    /// The proposal whose "Andere Karte" list is open, and the role asked for per project.
    var pickingAction: UUID?
    #if DEBUG
    /// Mac pictures only (`DebugWindowShots`): a staged state must survive the polling.
    var debugFrozen = false
    #endif
    var actionRoles: [UUID: ShareRole] = [:]

    /// A context the person detached with × stays detached until the view changes.
    var detached: AssistantViewContext?
    /// Task that was open in the right column when the assistant covered it; it comes back on closing (§10.4, one column).
    var covered: TodoTask?
    /// What to open once the sheet is gone (a card, the project chat): two sheets cannot change places in one step.
    @ObservationIgnored var afterClose: (() -> Void)?

    /// "Bei Lino anfragen" requests, for administrators ("Für dich").
    var requests: [AssistantAccessRequest] = []
    var requestFailed = false
    var askFailed = false
    var asking = false

    // MARK: Opening and closing

    /// `conversation`: the one of a tapped notification; otherwise the newest is continued.
    func open(conversation: UUID? = nil, covering task: TodoTask? = nil) {
        if !isOpen { covered = task; status = nil; statusFailed = false; started = false; conversations = nil }
        showsHistory = false
        outgoing = nil; actionFailed = false; askFailed = false
        if let conversation { show(conversation) }
        else if !isOpen { show(nil); wantsNewest = true }
        isOpen = true
        reloads += 1
    }

    func close() {
        isOpen = false
        covered = nil
    }

    /// Bumped on every opening so a view that is already there loads again.
    private(set) var reloads = 0
    @ObservationIgnored private var wantsNewest = false

    func show(_ conversation: UUID?) {
        wantsNewest = false
        conversationID = conversation
        messages = conversation == nil ? [] : nil
        loadFailed = false
        outgoing = nil
        actionFailed = false
        actionDrafts = [:]; actionErrors = [:]; editingAction = nil; pickingAction = nil; actionRoles = [:]
        showsHistory = false
    }

    // MARK: Loading

    func start(_ app: AppModel) async {
        await loadStatus(app)
        guard status?.available == true else { started = true; return }
        await loadConversations(app)
        if wantsNewest, let newest = conversations?.first { show(newest.id) }
        wantsNewest = false
        started = true
        await loadMessages(app)
    }

    func loadStatus(_ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            var new = try await client.assistantStatus(projectID: contextProjectID(app))
            // No runner answers: say whether one is paired but unfit. Without the list the plain text stays.
            if new.available && !new.paired { new.gap = RunnerGap(devices: (try? await client.agentDevices()) ?? []) }
            if let pendingRoute { new.route = pendingRoute }
            if new != status { status = new }
            statusFailed = false
        } catch is CancellationError {
        } catch {
            if status == nil { statusFailed = true }
        }
    }

    /// The project whose release decides whether the API may be used.
    private func contextProjectID(_ app: AppModel) -> UUID? {
        let view = app.assistantViewContext
        return detached == view ? nil : view.projectID
    }

    // MARK: Who answers (card 152C59C9)

    var routeFailed = false
    /// The way being stored; a status read in between must not bring the old one back.
    private var pendingRoute: AssistantRoute?

    /// Shown and used from the tap on; taken back when the server does not store it.
    @discardableResult
    func choose(_ route: AssistantRoute, _ app: AppModel) async -> Bool {
        guard let client = app.client else { return false }
        routeFailed = false
        let previous = status?.route
        status?.route = route
        pendingRoute = route
        defer { pendingRoute = nil }
        do {
            try await client.setAssistantRoute(route)
            pendingRoute = nil
            await loadStatus(app)
            return true
        } catch is CancellationError {
            status?.route = previous
            return false
        } catch {
            status?.route = previous
            routeFailed = true
            return false
        }
    }

    /// "Jetzt über API fragen": the waiting question is withdrawn and asked over the API, this once; the stored choice stays.
    func askViaAPI(_ message: AssistantMessage, context: AssistantViewContext, _ app: AppModel) async {
        await withdraw(message, app)
        guard !actionFailed else { return }
        send(message.text, context: context, route: .api, app)
    }

    func loadConversations(_ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            conversations = try await client.assistantConversations()
            historyFailed = false
        } catch is CancellationError {
        } catch { historyFailed = true }
    }

    func loadMessages(_ app: AppModel) async {
        guard let client = app.client, let id = conversationID else { return }
        do {
            let new = try await client.assistantMessages(id)
            guard conversationID == id else { return }
            adopt(new)
            loadFailed = false
        } catch is CancellationError {
        } catch {
            if conversationID == id, messages == nil { loadFailed = true }
        }
    }

    private func adopt(_ new: [AssistantMessage]) {
        #if DEBUG
        if debugFrozen { return }
        #endif
        guard new != messages else { return }
        let seen = Set((messages ?? []).map(\.id))
        if messages != nil, new.contains(where: { $0.role == .assistant && !seen.contains($0.id) }) {
            AccessibilityNotification.Announcement(String(localized: "assistant.announce.answer")).post()
        }
        messages = new
    }

    /// While the assistant is on screen: every 2 s with an open question, otherwise now and then.
    func poll(_ app: AppModel) async {
        var tick = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            tick += 1
            let open = AssistantRules.needsPolling(messages ?? [])
            guard started, open || tick % 8 == 0 else { continue }
            await loadStatus(app)
            if status?.available == true { await loadMessages(app) }
        }
    }

    // MARK: Asking

    func send(_ text: String, context: AssistantViewContext, route: AssistantRoute? = nil, _ app: AppModel) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, outgoing?.state != .sending else { return }
        let ask = AssistantAsk(text: trimmed, conversationID: conversationID, clientUUID: UUID(), context: context,
                               route: status?.supportsRoutes == true ? route ?? status?.chosenRoute : nil)
        if trimmed.count > AssistantRules.maxText {
            outgoing = Outgoing(ask: ask, state: .rejected(String(localized: "assistant.tooLong")))
            return
        }
        Task { await deliver(ask, app) }
    }

    func deliver(_ ask: AssistantAsk, _ app: AppModel) async {
        guard let client = app.client else { return }
        let shown = conversationID
        outgoing = Outgoing(ask: ask, state: .sending)
        do {
            let sent = try await client.askAssistant(ask)
            guard conversationID == shown else { return }
            conversationID = sent.conversationID
            messages = (messages ?? []).filter { $0.id != sent.message.id } + [sent.message]
            outgoing = nil
            await loadConversations(app)
        } catch APIError.forbidden {
            outgoing = nil
            await loadStatus(app)
        } catch APIError.conflict(let reason) where AssistantAPIBlock(conflict: reason) != nil {
            // Refused by the API: say why and keep the text. Nothing goes to the runner by itself.
            guard conversationID == shown else { return }
            await loadStatus(app)
            status?.apiBlock = status?.apiBlock ?? AssistantAPIBlock(conflict: reason)
            if draft.isEmpty { discardOutgoing() }
            else { outgoing = Outgoing(ask: ask, state: .rejected(String(localized: "assistant.api.refused"))) }
        } catch {
            if conversationID == shown { outgoing = Outgoing(ask: ask, state: Self.state(after: error)) }
        }
    }

    /// A refusal the same text would get again is not offered for sending once more.
    private static func state(after error: any Error) -> Outgoing.State {
        switch error {
        case APIError.invalidInput, APIError.notFound: .rejected(String(localized: "assistant.rejected"))
        case APIError.server(429, _): .rejected(String(localized: "assistant.tooManyOpen"))
        default: .failed
        }
    }

    /// Back into the field, as long as nothing new was typed there.
    func discardOutgoing() {
        if draft.isEmpty, let text = outgoing?.ask.text { (draft, draftRefs) = ChatRefs.collapse(text) }
        outgoing = nil
    }

    func withdraw(_ message: AssistantMessage, _ app: AppModel) async {
        await act(message, app) { try await $0.withdrawAssistantQuestion(message.id) }
    }

    func retry(_ message: AssistantMessage, _ app: AppModel) async {
        await act(message, app) { try await $0.retryAssistantQuestion(message.id) }
    }

    private func act(_ message: AssistantMessage, _ app: AppModel, _ call: (APIClient) async throws -> AssistantMessage) async {
        guard let client = app.client, busyID == nil else { return }
        busyID = message.id; actionFailed = false
        defer { busyID = nil }
        do {
            let new = try await call(client)
            // A withdrawn question leaves the conversation.
            messages = (messages ?? []).compactMap { $0.id == new.id ? (new.state == .cancelled ? nil : new) : $0 }
        } catch is CancellationError {
        } catch {
            actionFailed = true
            await loadStatus(app)
        }
        await loadMessages(app)
        await loadConversations(app)
    }

    // MARK: Comment and order to the brain (§10.5)

    /// The only way a proposal leaves the app: a tap. The wording that is shown is the wording that goes out.
    func retarget(_ message: AssistantMessage, to taskID: UUID, _ app: AppModel) async {
        guard let client = app.client, busyID == nil else { return }
        busyID = message.id; actionErrors[message.id] = nil
        defer { busyID = nil }
        do {
            let new = try await client.assistantActionTarget(message.id, taskID: taskID)
            messages = (messages ?? []).map { $0.id == new.id ? new : $0 }
            pickingAction = nil
        } catch is CancellationError {
        } catch {
            actionErrors[message.id] = Self.actionError(error, .discard)
        }
    }

    /// Without the right: the same role request as in the project chat (concept 10.3).
    func loadRole(_ projectID: UUID, _ app: AppModel) async {
        guard let client = app.client, let role = try? await client.chatRoleRequest(projectID: projectID).role else { return }
        actionRoles[projectID] = role
    }

    func askRole(_ message: AssistantMessage, projectID: UUID, _ app: AppModel) async {
        guard let client = app.client, busyID == nil else { return }
        busyID = message.id; actionErrors[message.id] = nil
        defer { busyID = nil }
        do {
            actionRoles[projectID] = try await client.requestChatRole(projectID: projectID, role: .comment).role ?? .comment
        } catch is CancellationError {
        } catch APIError.conflict(let reason) where reason == "role_already_granted" {
            await loadMessages(app)   // the proposal can be sent now
        } catch {
            actionErrors[message.id] = ChatWording.roleAskFailed
        }
    }

    func perform(_ verb: AssistantActionVerb, on message: AssistantMessage, _ app: AppModel) async {
        guard let client = app.client, busyID == nil else { return }
        let text = verb == .send ? actionDrafts[message.id]?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        if let text, text.isEmpty || text.count > AssistantRules.maxText {
            actionErrors[message.id] = String(localized: text.isEmpty ? "assistant.action.empty" : "assistant.tooLong")
            return
        }
        busyID = message.id; actionErrors[message.id] = nil
        defer { busyID = nil }
        do {
            let new = try await client.assistantAction(message.id, verb, text: text)
            messages = (messages ?? []).map { $0.id == new.id ? new : $0 }
            actionDrafts[message.id] = nil
            AccessibilityNotification.Announcement(String(localized: verb == .send ? "assistant.action.announce.sent" : "assistant.action.announce.done")).post()
        } catch is CancellationError {
        } catch {
            actionErrors[message.id] = Self.actionError(error, verb)
            await loadMessages(app)
        }
    }

    private static func actionError(_ error: any Error, _ verb: AssistantActionVerb) -> String {
        let reason: String.LocalizationValue? = switch error {
        case APIError.conflict(let r) where r == "action_not_open": "assistant.action.reason.handled"
        case APIError.forbidden: "assistant.action.reason.forbidden"
        case APIError.notFound: "assistant.action.reason.gone"
        case APIError.invalidInput, APIError.conflict, APIError.versionConflict: "assistant.action.reason.generic"
        default: nil
        }
        if let reason { return String(localized: "assistant.action.rejected \(String(localized: reason))") }
        return String(localized: verb == .send ? "assistant.action.failed" : "assistant.action.failedOther")
    }

    func delete(_ id: UUID, _ app: AppModel) async {
        guard let client = app.client else { return }
        deleteFailed = false
        do {
            try await client.deleteAssistantConversation(id)
            conversations?.removeAll { $0.id == id }
            if conversationID == id { show(nil); showsHistory = true }
        } catch is CancellationError {
        } catch { deleteFailed = true }
    }

    // MARK: Access

    func askForAccess(_ app: AppModel) async {
        guard let client = app.client, !asking else { return }
        asking = true; askFailed = false
        defer { asking = false }
        do {
            try await client.requestAssistantAccess()
            status?.requested = true
        } catch is CancellationError {
        } catch {
            askFailed = true
            await loadStatus(app)
        }
    }

    /// Administrators only; a server without the assistant answers with an error and the list stays empty.
    func loadRequests(_ app: AppModel) async {
        guard let client = app.client, app.user?.isAdmin == true else { return }
        do { requests = try await client.assistantAccessRequests() } catch {}
    }

    func decide(_ request: AssistantAccessRequest, approve: Bool, _ app: AppModel) async {
        guard let client = app.client, busyID == nil else { return }
        busyID = request.id; requestFailed = false
        defer { busyID = nil }
        do {
            try await client.decideAssistantRequest(request.id, approve: approve)
            requests.removeAll { $0.id == request.id }
        } catch is CancellationError {
        } catch {
            requestFailed = true
            await loadRequests(app)
        }
    }
}

extension AppModel {
    /// What the current view gives the assistant: the open card wins over the open project.
    var assistantViewContext: AssistantViewContext {
        let projectID: UUID? = switch selection {
        case .project(let id), .projectCommandCenter(let id): id
        default: nil
        }
        let project = projects.first { $0.id == projectID }.map { (id: $0.id, name: $0.name) }
        let card = path.last.map { (id: $0.id, title: $0.title, projectID: Optional($0.projectID)) }
        return .derive(project: project, card: card)
    }

    /// The button "Assistent": opens it, or closes it again.
    func toggleAssistant() {
        if assistant.isOpen { assistant.close() } else { assistant.open(covering: path.last) }
    }

    /// Regular width: a card other than the covered one, opened while the assistant holds the right column.
    var cardOverAssistant: TodoTask? {
        assistant.isOpen && path.last?.id != assistant.covered?.id ? path.last : nil
    }

    /// The task sheet is dismissed. Only a dismissal of the presentation in use closes the task: a text size change swaps
    /// sheet and column, and the one that goes away must not take the open task with it.
    func closeDetailSheet(compact: Bool) {
        if compact { if detailAsSheet { path = [] } }
        else if !detailAsSheet, cardOverAssistant != nil { path = assistant.covered.map { [$0] } ?? [] }
    }

    /// Notification of the assistant (7B4DCABF, §10.10): an answer opens its conversation, a request "Für dich",
    /// a decision the assistant itself.
    func openAssistantPush(conversationID: UUID?, subjectID: UUID?) {
        if let conversationID {
            path = []
            assistant.open(conversation: conversationID)
            return
        }
        Task {
            await assistant.loadRequests(self)
            path = []
            if assistant.requests.contains(where: { $0.id == subjectID }) { assistant.close(); selection = .feed }
            else { assistant.open() }
        }
    }

    /// The conversation itself (a tapped chat notification, "Gespräch öffnen" on "Für dich"): project, chat tab, `key`.
    /// No access or gone: say so instead of landing silently on the project list.
    func openConversation(projectID: UUID, key: String) {
        let known = projects.contains { $0.id == projectID }
        if !known { noticeKey = "notice.chatPushMissing" }
        openProjectChat(projectID)
        if known { chatConversationRequest = ChatConversationRequest(projectID: projectID, key: key) }
    }

    /// "Zum Projekt-Chat": the chat of the project in view, without one the project list.
    func openProjectChat(_ projectID: UUID?) {
        path = []
        if let projectID, projects.contains(where: { $0.id == projectID }) {
            projectChatRequest = projectID
            selection = .project(projectID)
        } else {
            selection = .projects
        }
    }
}
