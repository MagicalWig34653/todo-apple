import Foundation

// MARK: Confirmation requests (backend ADR 0026, contracts/action-requests.yaml)
//
// Large or irreversible MCP actions (delete_project, delete_task, transfer_project_owner, ...) are not executed but
// stored as a request. Only the account whose connection triggered it sees and decides it. The feed delivers the
// pending ones in `confirmations[]`.

/// What the action would touch. `destructive` = clients ask for a second step (type the name or tick a box).
public struct ActionImpact: Codable, Sendable, Equatable, Hashable {
    public let targetType: String
    public let targetID: UUID
    public let targetName: String
    public let subprojects: Int
    public let tasks: Int
    public let newOwnerName: String?
    public let destructive: Bool

    public init(targetType: String, targetID: UUID, targetName: String, subprojects: Int = 0, tasks: Int = 0, newOwnerName: String? = nil, destructive: Bool) {
        self.targetType = targetType; self.targetID = targetID; self.targetName = targetName
        self.subprojects = subprojects; self.tasks = tasks; self.newOwnerName = newOwnerName; self.destructive = destructive
    }

    private enum CodingKeys: String, CodingKey { case targetType, targetID, targetName, subprojects, tasks, newOwnerName, destructive }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetType = try c.decode(String.self, forKey: .targetType)
        targetID = try c.decode(UUID.self, forKey: .targetID)
        targetName = try c.decode(String.self, forKey: .targetName)
        subprojects = try c.decodeIfPresent(Int.self, forKey: .subprojects) ?? 0
        tasks = try c.decodeIfPresent(Int.self, forKey: .tasks) ?? 0
        newOwnerName = try c.decodeIfPresent(String.self, forKey: .newOwnerName)
        destructive = try c.decodeIfPresent(Bool.self, forKey: .destructive) ?? true
    }
}

/// State of a request; unknown values from newer servers stay readable.
public enum ActionRequestState: Codable, Sendable, Equatable, Hashable {
    case pending, confirmed, rejected, expired, executed, failed
    case other(String)

    public init(raw: String) {
        switch raw {
        case "pending": self = .pending
        case "confirmed": self = .confirmed
        case "rejected": self = .rejected
        case "expired": self = .expired
        case "executed": self = .executed
        case "failed": self = .failed
        default: self = .other(raw)
        }
    }

    public var raw: String {
        switch self {
        case .pending: "pending"
        case .confirmed: "confirmed"
        case .rejected: "rejected"
        case .expired: "expired"
        case .executed: "executed"
        case .failed: "failed"
        case .other(let s): s
        }
    }

    public init(from decoder: any Decoder) throws { self.init(raw: try decoder.singleValueContainer().decode(String.self)) }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(raw) }
}

public struct ActionResult: Codable, Sendable, Equatable, Hashable {
    public let ok: Bool
    /// `deleted`, `owner_changed`, or the error reason (`forbidden`, `not_found`, `version_conflict`, `connection_revoked`).
    public let code: String
}

public struct ActionRequest: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let tool: String
    public let state: ActionRequestState
    /// German sentence of what would happen (written by the server).
    public let summary: String
    public let impact: ActionImpact
    public let agentLabel: String?
    public let result: ActionResult?
    public let createdAt: Date?
    public let decidedAt: Date?
    public let executedAt: Date?
    public let expiresAt: Date
}

/// A pending request as the feed lists it (same fields plus the paths the card posts to).
public struct FeedConfirmation: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: UUID
    public let tool: String
    public let summary: String
    public let impact: ActionImpact
    public let agentLabel: String?
    public let createdAt: Date?
    public let expiresAt: Date
    public let confirmPath: String?
    public let rejectPath: String?

    public init(id: UUID, tool: String, summary: String, impact: ActionImpact, agentLabel: String? = nil, createdAt: Date? = nil,
                expiresAt: Date, confirmPath: String? = nil, rejectPath: String? = nil) {
        self.id = id; self.tool = tool; self.summary = summary; self.impact = impact; self.agentLabel = agentLabel
        self.createdAt = createdAt; self.expiresAt = expiresAt; self.confirmPath = confirmPath; self.rejectPath = rejectPath
    }
}

/// Client rules of the confirmation card, the same as the PWA (`forYou.ts`): deleting a project asks for its name,
/// everything else destructive for a tick; outcome and failure texts by state, tool and result code.
public enum ConfirmationRules {
    public enum Gate: Sendable, Equatable { case typeName, tick }

    public static func gate(tool: String) -> Gate { tool == "delete_project" ? .typeName : .tick }

    /// The typed text must equal the name (surrounding blanks ignored, case counts).
    public static func nameMatches(_ typed: String, _ name: String) -> Bool {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !n.isEmpty && typed.trimmingCharacters(in: .whitespacesAndNewlines) == n
    }

    /// Whether "Endgültig ausführen" may be pressed.
    public static func ready(destructive: Bool, tool: String, typed: String, ticked: Bool, name: String = "") -> Bool {
        guard destructive else { return true }
        switch gate(tool: tool) {
        case .typeName: return nameMatches(typed, name)
        case .tick: return ticked
        }
    }

    /// Localization key of the outcome line of a decided request.
    public static func outcomeKey(tool: String, state: ActionRequestState, code: String?) -> String {
        switch state {
        case .rejected: return "confirm.done.rejected"
        case .expired: return "confirm.done.expired"
        case .failed: return failureKey(code)
        case .executed:
            switch tool {
            case "delete_project": return "confirm.done.projectDeleted"
            case "delete_task": return "confirm.done.taskDeleted"
            case "transfer_project_owner": return "confirm.done.ownerChanged"
            default: return "confirm.done.executed"
            }
        default: return "confirm.done.executed"
        }
    }

    public static func failureKey(_ code: String?) -> String {
        switch code {
        case "forbidden": "confirm.fail.forbidden"
        case "not_found": "confirm.fail.notFound"
        case "version_conflict": "confirm.fail.conflict"
        case "connection_revoked": "confirm.fail.revoked"
        case "request_expired": "confirm.done.expired"
        case "server_error": "confirm.fail.server"
        default: "confirm.fail.other"
        }
    }
}

public enum ActionRequestFilter: String, Sendable { case all, pending, confirmed, rejected, expired, executed, failed }

extension APIClient {
    /// Own requests, newest first (at most 100).
    public func actionRequests(state: ActionRequestFilter? = nil) async throws -> [ActionRequest] {
        try await send("GET", "v1/action-requests", query: state.map { [.init(name: "state", value: $0.rawValue)] } ?? [])
    }

    public func actionRequest(_ id: UUID) async throws -> ActionRequest {
        try await send("GET", "v1/action-requests/\(id.uuidString)")
    }

    /// Confirms and executes. Returns `executed` (result.ok) or `failed` (result.code); idempotent for decided requests.
    /// 409 `already_decided` after a rejection, 410 `request_expired`.
    public func confirmActionRequest(_ id: UUID) async throws -> ActionRequest {
        try await send("POST", "v1/action-requests/\(id.uuidString)/confirm")
    }

    /// Rejects; nothing is executed.
    public func rejectActionRequest(_ id: UUID) async throws -> ActionRequest {
        try await send("POST", "v1/action-requests/\(id.uuidString)/reject")
    }
}

// MARK: Bundled deletion requests (card E0BAE513)

/// Several pending deletion requests of one agent for the same card and kind, shown as one card.
public struct ConfirmationBundle: Codable, Sendable, Equatable, Hashable, Identifiable {
    public struct Item: Codable, Sendable, Equatable, Hashable, Identifiable {
        public let id: UUID
        public let name: String
        public let createdAt: Date?
        /// Only for attachments (server contract feed 1.4.0): what to show as a preview.
        public let attachmentID: UUID?
        public let mediaType: String?
        public var isImage: Bool { mediaType?.hasPrefix("image/") == true }
        public init(id: UUID, name: String, createdAt: Date?, attachmentID: UUID? = nil, mediaType: String? = nil) {
            self.id = id; self.name = name; self.createdAt = createdAt; self.attachmentID = attachmentID; self.mediaType = mediaType
        }
    }

    public let key: String
    /// `delete_attachment`, `delete_comment` or `delete_criterion`.
    public let tool: String
    public let projectID: UUID
    public let projectName: String
    public let taskID: UUID
    public let taskTitle: String
    public let agentLabel: String?
    public let reason: String?
    public let count: Int
    public let createdAt: Date?
    public let expiresAt: Date
    public let items: [Item]
    public var id: String { key }

    public init(key: String, tool: String, projectID: UUID, projectName: String, taskID: UUID, taskTitle: String, agentLabel: String? = nil,
                reason: String? = nil, createdAt: Date? = nil, expiresAt: Date, items: [Item]) {
        self.key = key; self.tool = tool; self.projectID = projectID; self.projectName = projectName; self.taskID = taskID
        self.taskTitle = taskTitle; self.agentLabel = agentLabel; self.reason = reason; self.count = items.count
        self.createdAt = createdAt; self.expiresAt = expiresAt; self.items = items
    }

    /// The same bundle with only these items.
    public func keeping(_ items: [Item]) -> ConfirmationBundle {
        ConfirmationBundle(key: key, tool: tool, projectID: projectID, projectName: projectName, taskID: taskID, taskTitle: taskTitle,
                           agentLabel: agentLabel, reason: reason, createdAt: createdAt, expiresAt: expiresAt, items: items)
    }
}

public enum BundleDecision: String, Codable, Sendable { case confirm, reject }

/// Answer for one id of a bundled decision; `state` is missing when the request could not be decided at all.
public struct BundleDecideResult: Codable, Sendable, Equatable {
    public let id: UUID
    public let state: ActionRequestState?
    public let code: String
    public init(id: UUID, state: ActionRequestState?, code: String) { self.id = id; self.state = state; self.code = code }
}

/// What is ticked in a bundle card: everything except what the person unticked.
public struct BundleSelection: Sendable, Equatable {
    public let ids: [UUID]
    public let total: Int
    public init(bundle: ConfirmationBundle, deselected: Set<UUID>) {
        ids = bundle.items.map(\.id).filter { !deselected.contains($0) }
        total = bundle.items.count
    }
    public var remaining: Int { total - ids.count }
    public var canDecide: Bool { !ids.isEmpty }
}

public struct BundleOutcome: Sendable, Equatable {
    public let decision: BundleDecision
    public let done: Int
    public let failed: Int
    /// Reasons of the failures, each once, in the order they appeared.
    public let codes: [String]

    public init(decision: BundleDecision, done: Int, failed: Int, codes: [String]) {
        self.decision = decision; self.done = done; self.failed = failed; self.codes = codes
    }

    public init(decision: BundleDecision, results: [BundleDecideResult]) {
        let wanted: ActionRequestState = decision == .confirm ? .executed : .rejected
        let misses = results.filter { $0.state != wanted }
        self.init(decision: decision, done: results.count - misses.count, failed: misses.count,
                  codes: misses.reduce(into: []) { if !$0.contains($1.code) { $0.append($1.code) } })
    }
}

/// A localized text of a bundle card: string catalog key plus arguments, so the wording lives in the catalog only.
public struct BundleText: Sendable, Equatable {
    public enum Argument: Sendable, Equatable {
        case number(Int)
        case text(String)
        /// A catalog key that is looked up first.
        case key(String)
    }
    public let key: String
    public let arguments: [Argument]
    public init(_ key: String, _ arguments: [Argument] = []) { self.key = key; self.arguments = arguments }

    public func resolved(_ lookup: (String) -> String) -> String {
        let values: [any CVarArg] = arguments.map { argument -> any CVarArg in
            switch argument {
            case .number(let n): return n
            case .text(let s): return s
            case .key(let key): return lookup(key)
            }
        }
        return String(format: lookup(key), arguments: values)
    }
}

/// Texts of the bundle card, the same wording as the PWA.
public enum BundleRules {
    private static func plural(_ count: Int) -> String { count == 1 ? "one" : "other" }

    public static func title(tool: String, count: Int, taskTitle: String) -> BundleText {
        let kind = ["delete_attachment", "delete_comment", "delete_criterion"].contains(tool) ? tool : "other"
        return BundleText("bundle.title.\(kind).\(plural(count))", [.number(count), .text(taskTitle)])
    }

    /// What a decided card says about the entries the person left open; nil when all were decided.
    public static func leftOpen(_ open: Int) -> BundleText? {
        return open <= 0 ? nil : BundleText("bundle.left.\(plural(open))", [.number(open)])
    }

    public static func showList(_ count: Int) -> BundleText { BundleText("bundle.list.show", [.number(count)]) }
    public static func deleteButton(_ count: Int) -> BundleText { BundleText("bundle.delete", [.number(count)]) }

    /// "Ablehnen" while everything is ticked, otherwise the number that will be rejected.
    public static func rejectButton(selected: Int, total: Int) -> BundleText {
        selected == total ? BundleText("confirm.reject") : BundleText("bundle.reject", [.number(selected)])
    }

    public static func remaining(_ count: Int) -> BundleText { BundleText("bundle.remaining.\(plural(count))", [.number(count)]) }

    /// Same rules as the PWA: only "already decided" misses are no failure; otherwise the first other reason is named.
    public static func outcome(_ o: BundleOutcome) -> BundleText {
        let confirm = o.decision == .confirm
        let plain = BundleText(confirm ? "bundle.done.deleted" : "bundle.done.rejected", [.number(o.done)])
        if o.failed == 0 { return plain }
        guard let code = o.codes.first(where: { $0 != "already_decided" }) else {
            return o.done > 0 ? plain : BundleText("bundle.done.already")
        }
        return BundleText(confirm ? "bundle.done.deletedPartly" : "bundle.done.rejectedPartly",
                          [.number(o.done), .number(o.failed), .key(ConfirmationRules.failureKey(code))])
    }

    /// An outcome is shown as a failure only when something other than "already decided" went wrong.
    public static func failed(_ o: BundleOutcome) -> Bool { o.codes.contains { $0 != "already_decided" } }

    /// The server failed for the whole call: part of it may have run, so "did not get through" would be wrong.
    public static func serverFailure(_ error: any Error) -> BundleText? {
        guard case .server(let status, _) = error as? APIError, status >= 500 else { return nil }
        return BundleText("bundle.error.server", [.number(status)])
    }

    public static func sendError(_ reason: String) -> BundleText { BundleText("bundle.error.send", [.text(reason)]) }
}

extension APIClient {
    /// Decides several requests at once; each id has its own result. The server takes at most 500 per call.
    public func decideActionRequests(_ ids: [UUID], _ decision: BundleDecision) async throws -> [BundleDecideResult] {
        struct Body: Encodable { let decision: BundleDecision; let ids: [UUID] }
        struct Response: Decodable { let results: [BundleDecideResult] }
        var results: [BundleDecideResult] = []
        for start in stride(from: 0, to: ids.count, by: 500) {
            let chunk = Array(ids[start..<min(start + 500, ids.count)])
            do {
                let response: Response = try await send("POST", "v1/action-requests/decide", body: Body(decision: decision, ids: chunk))
                results += response.results
            } catch where !results.isEmpty {
                // An earlier call of this tap went through: report what it did, the rest stays open.
                return results + ids[start...].map { BundleDecideResult(id: $0, state: nil, code: "server_error") }
            }
        }
        return results
    }
}
