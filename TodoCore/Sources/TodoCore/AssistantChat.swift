import Foundation

// MARK: Assistant (Chat 10b, concept §10.4–10.12; contract `assistant-chat.yaml` of the main repository)
// The server decides access and writes the prompt; these are the shapes and the pure rules of `web/src/lib/sideAssistant.ts`.

/// Why none of the own paired devices answers (card ECBA4F15), from the device list. Only meaningful while the server says
/// `paired: false`. A switched-off device wins, otherwise the one seen last (a watcher device never beats).
public struct RunnerGap: Sendable, Equatable {
    public let name: String
    public let disabled: Bool

    public init(name: String, disabled: Bool) { self.name = name; self.disabled = disabled }

    public init?(devices: [RunnerDevice]) {
        let own = devices.filter { $0.paired && $0.revokedAt == nil }
        let off = own.first { $0.disabledCapabilities?.contains("assistent") == true }
        guard let pick = off ?? own.max(by: { ($0.lastSeenAt ?? .distantPast) < ($1.lastSeenAt ?? .distantPast) }) else { return nil }
        self.init(name: pick.label, disabled: off != nil)
    }
}

/// Who answers: the Claude API (costs credit, works without a Mac) or the runner on the person's Mac (card 152C59C9).
public enum AssistantRoute: String, Codable, Sendable, CaseIterable { case api, runner }

/// Why the API cannot answer right now. An unknown reason of a newer server still blocks.
public enum AssistantAPIBlock: Sendable, Equatable {
    case noAccountRight, noKey, limitReached, projectNotReleased, other

    public init?(reason: String?) {
        switch reason {
        case nil: return nil
        case "no_account_right": self = .noAccountRight
        case "no_key": self = .noKey
        case "limit_reached": self = .limitReached
        case "project_not_released": self = .projectNotReleased
        default: self = .other
        }
    }

    /// The 409 reason of a refused question: `api_<reason>`.
    public init?(conflict: String?) {
        guard let conflict, conflict.hasPrefix("api_") else { return nil }
        self.init(reason: String(conflict.dropFirst(4)))
    }
}

/// Why an answer of the API did not come (`error` of a failed question).
public enum AssistantAPIFailure: String, Sendable, Equatable {
    case error = "api_error", limit = "api_limit", unavailable = "api_unavailable"
}

public struct AssistantBudget: Sendable, Equatable {
    public let spentUSD: Double
    public let limitUSD: Int
    public init(spentUSD: Double, limitUSD: Int) { self.spentUSD = spentUSD; self.limitUSD = limitUSD }

    /// German number with up to two decimals, as the PWA shows it.
    public var spentText: String { spentUSD.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE"))) }

    /// The limit is counted per calendar month in UTC: the first day of the next one, "1. Januar".
    public static func resetDay(after now: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let month = calendar.dateInterval(of: .month, for: now)!
        var style = Date.FormatStyle.dateTime.day().month(.wide).locale(Locale(identifier: "de_DE"))
        style.timeZone = calendar.timeZone
        return month.end.formatted(style)
    }
}

public struct AssistantStatus: Decodable, Sendable, Equatable {
    public var available: Bool
    public var runner: String
    public var requested: Bool
    public var canAskLino: Bool
    public var declined: Bool
    /// A runner (own or shared) answers this account, whether it is reachable or not.
    public var paired: Bool
    /// A notification about the answer can reach this account.
    public var notify: Bool
    /// Client side only: an own device is paired but cannot answer.
    public var gap: RunnerGap?
    /// Stored choice; nil = a server without routes.
    public var route: AssistantRoute?
    public var apiBlock: AssistantAPIBlock?
    /// What the API has cost this month and the limit; nil when the server does not tell (no right, no key, older server).
    public var budget: AssistantBudget?

    public var supportsRoutes: Bool { route != nil }
    public var chosenRoute: AssistantRoute { route ?? .runner }
    /// Why nothing may be sent: only the chosen way counts, the app never switches by itself.
    public var sendBlock: AssistantAPIBlock? { chosenRoute == .api ? apiBlock : nil }

    public init(available: Bool, runner: String = "offline", requested: Bool = false, canAskLino: Bool = false, declined: Bool = false,
                paired: Bool = false, notify: Bool = false, route: AssistantRoute? = nil, apiBlock: AssistantAPIBlock? = nil) {
        self.available = available; self.runner = runner; self.requested = requested; self.canAskLino = canAskLino
        self.declined = declined; self.paired = paired; self.notify = notify; self.route = route; self.apiBlock = apiBlock
    }

    private enum CodingKeys: String, CodingKey { case available, runner, requested, canAskLino, declined, paired, notify, route, api }
    private struct API: Decodable { let reason: String?; let spentUSD: Double?; let limitUSD: Int? }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func flag(_ key: CodingKeys) throws -> Bool { try c.decodeIfPresent(Bool.self, forKey: key) ?? false }
        available = try c.decode(Bool.self, forKey: .available)
        runner = try c.decodeIfPresent(String.self, forKey: .runner) ?? "offline"
        requested = try flag(.requested); canAskLino = try flag(.canAskLino); declined = try flag(.declined)
        paired = try flag(.paired); notify = try flag(.notify)
        route = try c.decodeIfPresent(String.self, forKey: .route).flatMap(AssistantRoute.init(rawValue:))
        let api = try c.decodeIfPresent(API.self, forKey: .api)
        apiBlock = AssistantAPIBlock(reason: api?.reason)
        if let spent = api?.spentUSD, let limit = api?.limitUSD { budget = AssistantBudget(spentUSD: spent, limitUSD: limit) }
    }

    /// The line under the field; `waiting` = the open question already waits for the runner.
    public enum ComposerLine: Sendable, Equatable { case online, offline, unpaired, unfit, disabled, api, apiBlocked }
    public func composerLine(waiting: Bool) -> ComposerLine {
        guard chosenRoute == .runner else { return sendBlock == nil ? .api : .apiBlocked }
        guard waiting || runner == "offline" else { return .online }
        guard !paired else { return .offline }
        guard let gap else { return .unpaired }
        return gap.disabled ? .disabled : .unfit
    }

    /// "Der Assistent ist vorerst nur für Lino und Vaty da": what stands under it.
    public enum RequestStep: Sendable, Equatable { case ask, asked, declined, unavailable }
    public var requestStep: RequestStep {
        if declined { return .declined }
        if requested { return .asked }
        return canAskLino ? .ask : .unavailable
    }
}

public struct AssistantConversation: Decodable, Sendable, Equatable, Identifiable {
    public struct Context: Decodable, Sendable, Equatable {
        public let kind: String
        public let id: UUID?
        public let label: String?
    }
    public let id: UUID
    public let title: String
    public let createdAt: Date
    public let updatedAt: Date
    public let messageCount: Int
    public let context: Context?
}

public struct AssistantSource: Decodable, Sendable, Hashable {
    public let kind: String
    public let id: UUID
    public let title: String
    public let projectID: UUID?
    public let date: String?
    public var isTask: Bool { kind == "task" }
}

/// A comment or an order to the brain that the assistant proposes; only the person's tap sends it (ADR 0052, §10.5).
public struct AssistantAction: Decodable, Sendable, Equatable {
    public enum Kind: String, Decodable, Sendable { case comment, brainOrder = "brain_order" }
    public enum State: String, Decodable, Sendable { case proposed, sent, discarded, withdrawn }
    public enum Button: Sendable, Equatable { case send, edit, askRole, discard, open, withdraw }

    public let kind: Kind
    public let state: State
    public let text: String
    public let taskID: UUID
    public let taskTitle: String
    public let projectID: UUID?
    public let projectName: String?
    /// The person may write on the card right now (checked by the server, again on sending).
    public let canSend: Bool

    /// While editing there is only "Abbrechen" (under `.edit`); without the right the role request is the way forward.
    public func buttons(editing: Bool = false, roleAsked: Bool = false) -> [Button] {
        switch state {
        case .proposed:
            if canSend { editing ? [.send, .edit] : [.send, .edit, .discard] }
            else { roleAsked || projectID == nil ? [.open, .discard] : [.askRole, .open, .discard] }
        case .sent: [.open, .withdraw]
        case .discarded: []
        case .withdrawn: [.open]
        }
    }

    /// A comment is quoted in its exact words, an order stands as it is.
    public var shownText: String { kind == .comment ? "„\(text)“" : text }
}

public enum AssistantActionVerb: String, Sendable {
    case send, discard, withdraw
    public func path(_ messageID: UUID) -> String { "v1/assistant/messages/\(messageID.uuidString)/action/\(rawValue)" }
}

/// `text` only when the person changed the wording.
public struct AssistantActionBody: Encodable, Sendable {
    public let text: String?
    public init(text: String?) { self.text = text }
}

/// "Andere Karte": the person corrects the card the assistant chose.
public struct AssistantActionTargetBody: Encodable, Sendable {
    public let taskID: UUID
    public init(taskID: UUID) { self.taskID = taskID }
    public static func path(_ messageID: UUID) -> String { "v1/assistant/messages/\(messageID.uuidString)/action/target" }
}

public struct AssistantMessage: Decodable, Sendable, Equatable, Identifiable {
    public enum Role: String, Decodable, Sendable { case user, assistant }
    public enum State: String, Decodable, Sendable { case sent, waiting, answering, answered, failed, cancelled }

    public let id: UUID
    public let conversationID: UUID
    public let role: Role
    public let text: String
    public let createdAt: Date
    public let state: State
    public let waitReason: String?
    public let retryAt: Date?
    public let progress: String?
    public let error: String?
    public let sources: [AssistantSource]?
    public let action: AssistantAction?
    /// The way of this question or answer; nil from a server without routes.
    public let route: AssistantRoute?

    /// An answer that is only a proposal has no bubble of its own.
    public var hasBubble: Bool { !text.isEmpty || sources?.isEmpty == false }

    public init(id: UUID, conversationID: UUID, role: Role, text: String, createdAt: Date, state: State, waitReason: String?,
                retryAt: Date?, progress: String?, error: String?, sources: [AssistantSource]?, action: AssistantAction? = nil,
                route: AssistantRoute? = nil) {
        self.id = id; self.conversationID = conversationID; self.role = role; self.text = text; self.createdAt = createdAt
        self.state = state; self.waitReason = waitReason; self.retryAt = retryAt; self.progress = progress; self.error = error
        self.sources = sources; self.action = action; self.route = route
    }

    /// The box under a question without an answer; nil for answers and answered questions.
    public enum Notice: Sendable, Equatable {
        case working(progress: String?)
        case runnerOffline
        case limit(retryAt: Date?)
        case failed(byRunner: Bool)
        case apiFailed(AssistantAPIFailure)
    }
    public var notice: Notice? {
        guard role == .user else { return nil }
        switch state {
        case .sent, .answering:
            let text = progress?.trimmingCharacters(in: .whitespacesAndNewlines)
            return .working(progress: text?.isEmpty == false ? text : nil)
        case .waiting: return waitReason == "limit" ? .limit(retryAt: retryAt) : .runnerOffline
        case .failed:
            if let failure = error.flatMap(AssistantAPIFailure.init(rawValue:)) { return .apiFailed(failure) }
            return .failed(byRunner: error == "runner_failed")
        case .answered, .cancelled: return nil
        }
    }

    /// "Abbrechen" and "Frage zurückziehen": the server takes it while the question waits or is being answered.
    public var canWithdraw: Bool { role == .user && (state == .waiting || state == .answering) }
}

public enum AssistantRules {
    public static let maxText = 4000

    /// The last message if it is a question without an answer (the one that carries the box).
    public static func pendingQuestion(_ messages: [AssistantMessage]) -> AssistantMessage? {
        guard let last = messages.last, last.role == .user, last.state != .answered else { return nil }
        return last
    }

    /// Questions that were the first one on another way than the message before: they get a line above them.
    public static func routeSwitches(_ messages: [AssistantMessage]) -> [UUID: AssistantRoute] {
        var switches: [UUID: AssistantRoute] = [:]
        for (before, message) in zip(messages, messages.dropFirst()) where message.role == .user {
            if let old = before.route, let new = message.route, old != new { switches[message.id] = new }
        }
        return switches
    }

    /// The answer comes later: the conversation is asked again every few seconds while a question is open.
    public static func needsPolling(_ messages: [AssistantMessage]) -> Bool {
        messages.contains { $0.role == .user && [.sent, .waiting, .answering].contains($0.state) }
    }
}

public enum AssistantSuggestion: Sendable, Equatable, Hashable {
    case today, overdue, week, summaryCard, openPoints
    case summaryProject(String)
}

/// "Bezieht sich auf": what the current view gives the assistant. The open card wins over the open project.
public enum AssistantViewContext: Sendable, Equatable, Hashable {
    case none
    case project(id: UUID, label: String)
    case task(id: UUID, projectID: UUID?, label: String)

    public static func derive(project: (id: UUID, name: String)?, card: (id: UUID, title: String, projectID: UUID?)?) -> AssistantViewContext {
        if let card { return .task(id: card.id, projectID: card.projectID ?? project?.id, label: card.title) }
        if let project { return .project(id: project.id, label: project.name) }
        return .none
    }

    public var projectID: UUID? {
        switch self {
        case .none: nil
        case .project(let id, _): id
        case .task(_, let projectID, _): projectID
        }
    }

    /// Three questions to tap in an empty conversation.
    public var suggestions: [AssistantSuggestion] {
        switch self {
        case .task: [.summaryCard, .openPoints, .today]
        case .project(_, let name): [.today, .summaryProject(name), .overdue]
        case .none: [.today, .overdue, .week]
        }
    }
}

public struct AssistantAsk: Encodable, Sendable, Equatable {
    public struct Context: Encodable, Sendable, Equatable {
        public var projectID: UUID?
        public var taskID: UUID?
        public var linkedTaskIDs: [UUID]?
    }
    public let text: String
    public let conversationID: UUID?
    /// Same value on every retry, so a lost answer never doubles the question.
    public let clientUUID: UUID
    public let context: Context?
    /// The way the person saw when sending; nil for a server without routes.
    public let route: AssistantRoute?

    public init(text: String, conversationID: UUID?, clientUUID: UUID, context view: AssistantViewContext, route: AssistantRoute? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var context = Context()
        context.projectID = view.projectID
        if case .task(let id, _, _) = view { context.taskID = id }
        var linked: [UUID] = []
        for segment in ChatRefs.parse(trimmed) {
            if case .card(_, let raw) = segment, let id = UUID(uuidString: raw), id != context.taskID, !linked.contains(id) { linked.append(id) }
        }
        if !linked.isEmpty { context.linkedTaskIDs = linked }
        self.text = trimmed
        self.conversationID = conversationID
        self.clientUUID = clientUUID
        self.context = context == Context() ? nil : context
        self.route = route
    }
}

public enum AssistantWording {
    /// "2.12." from the date of a project chat source.
    public static func shortDate(_ value: String?) -> String? {
        guard let parts = value?.prefix(10).split(separator: "-"), parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        return "\(day).\(month)."
    }

    public static func messageCount(_ count: Int) -> String { count == 1 ? "1 Nachricht" : "\(count) Nachrichten" }
}

public struct AssistantAccessRequest: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let userID: UUID
    public let name: String
}

extension APIClient {
    /// `projectID` lets the server check the release of that project for the API.
    public func assistantStatus(projectID: UUID? = nil) async throws -> AssistantStatus {
        let query = projectID.map { [URLQueryItem(name: "projectID", value: $0.uuidString)] } ?? []
        return try await send("GET", "v1/assistant/status", query: query)
    }

    public func setAssistantRoute(_ route: AssistantRoute) async throws {
        struct Body: Codable { let route: AssistantRoute }
        let _: Body = try await send("PUT", "v1/assistant/route", body: Body(route: route))
    }

    public func requestAssistantAccess() async throws {
        struct Reply: Decodable { let requested: Bool? }
        let _: Reply = try await send("POST", "v1/assistant/access-requests")
    }

    /// Newest first.
    public func assistantConversations() async throws -> [AssistantConversation] { try await send("GET", "v1/assistant/conversations") }

    public func assistantMessages(_ conversationID: UUID) async throws -> [AssistantMessage] {
        struct Reply: Decodable { let messages: [AssistantMessage] }
        let reply: Reply = try await send("GET", "v1/assistant/conversations/\(conversationID.uuidString)")
        return reply.messages
    }

    public func deleteAssistantConversation(_ id: UUID) async throws {
        try await sendNoContent("DELETE", "v1/assistant/conversations/\(id.uuidString)")
    }

    public struct AssistantSent: Decodable, Sendable { public let conversationID: UUID; public let message: AssistantMessage }

    public func askAssistant(_ ask: AssistantAsk) async throws -> AssistantSent {
        try await send("POST", "v1/assistant/messages", body: ask)
    }

    public func withdrawAssistantQuestion(_ id: UUID) async throws -> AssistantMessage {
        try await send("POST", "v1/assistant/messages/\(id.uuidString)/withdraw")
    }

    public func retryAssistantQuestion(_ id: UUID) async throws -> AssistantMessage {
        try await send("POST", "v1/assistant/messages/\(id.uuidString)/retry")
    }

    /// "Kommentar senden" / "An das Brain senden", "Verwerfen", "Zurückziehen".
    public func assistantAction(_ messageID: UUID, _ verb: AssistantActionVerb, text: String? = nil) async throws -> AssistantMessage {
        try await send("POST", verb.path(messageID), body: AssistantActionBody(text: text))
    }

    public func assistantActionTarget(_ messageID: UUID, taskID: UUID) async throws -> AssistantMessage {
        try await send("POST", AssistantActionTargetBody.path(messageID), body: AssistantActionTargetBody(taskID: taskID))
    }

    /// Administrators only: open "Bei Lino anfragen" requests.
    public func assistantAccessRequests() async throws -> [AssistantAccessRequest] {
        struct Reply: Decodable { let requests: [AssistantAccessRequest] }
        let reply: Reply = try await send("GET", "v1/admin/assistant-access")
        return reply.requests
    }

    public func decideAssistantRequest(_ id: UUID, approve: Bool) async throws {
        struct Body: Encodable { let approve: Bool }
        struct Reply: Decodable { let approved: Bool? }
        let _: Reply = try await send("POST", "v1/admin/assistant-access/requests/\(id.uuidString)/decide", body: Body(approve: approve))
    }
}
