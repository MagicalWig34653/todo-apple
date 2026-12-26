import Foundation

// Responsibility (backend ADR 0043, contracts/assignments.yaml in the main repository). The server decides every right;
// the rules here only mirror it, so the apps offer what will work (like `web/src/lib/assignment.ts`).

public enum AssignmentKind: String, Sendable { case task, question, review }

/// Somebody who can be made responsible in a project (`GET /v1/projects/{id}/assignees`, needs `edit`).
public struct Assignee: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let userID: UUID
    public let displayName: String
    /// Subset of `task`, `question`, `review`; unknown kinds of newer servers stay readable.
    public let assignableTo: [String]
    public let isMe: Bool
    public var id: UUID { userID }
    public init(userID: UUID, displayName: String, assignableTo: [String], isMe: Bool) {
        self.userID = userID; self.displayName = displayName; self.assignableTo = assignableTo; self.isMe = isMe
    }
}

extension Array where Element == Assignee {
    public func candidates(for kind: AssignmentKind) -> [Assignee] { filter { $0.assignableTo.contains(kind.rawValue) } }
}

/// Everything open that this account is responsible for (`GET /v1/for-me`); unassigned entries are deliberately missing.
public struct ForMe: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public var tasks: [TodoTask]
    public var questions: [Question]
    public var reviews: [Review]
    /// A list was cut at the server's limit.
    public let truncated: Bool
    public var count: Int { tasks.count + questions.count + reviews.count }
    public var isEmpty: Bool { count == 0 }

    /// Same entries, whatever the time of the answer (a poll must not redraw the screen).
    public func sameContent(as other: ForMe) -> Bool {
        tasks == other.tasks && questions == other.questions && reviews == other.reviews && truncated == other.truncated
    }
}

public enum AssignmentRules {
    /// A named review (`reviewerID`) is decided by that person or the project management only (`not_the_reviewer`).
    public static func mayDecideReview(reviewerID: UUID?, me: UUID?, role: ShareRole?) -> Bool {
        reviewerID == nil || reviewerID == me || role == .manage
    }

    /// Handing over needs `edit`; a named review only by its person or the management; entries of runner jobs never.
    public static func mayHandOver(_ kind: AssignmentKind, reviewerID: UUID?, me: UUID?, role: ShareRole?, runner: Bool) -> Bool {
        guard !runner, let role, role >= .edit else { return false }
        return kind != .review || mayDecideReview(reviewerID: reviewerID, me: me, role: role)
    }

    /// Name of a responsible person: what the server sent, else the list of assignable people (readable with `edit` only),
    /// else the own name. nil = nobody, or a person this account cannot name.
    public static func name(of id: UUID?, serverName: String?, people: [Assignee], me: (id: UUID, name: String)? = nil) -> String? {
        guard let id else { return nil }
        if let name = serverName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty { return name }
        return people.first { $0.userID == id }?.displayName ?? (me?.id == id ? me?.name : nil)
    }
}

/// The key is always sent: `null` removes the person, a missing key is refused (`assignee_required`).
private struct AssigneeBody: Encodable {
    let assigneeID: UUID?
    private enum CodingKeys: String, CodingKey { case assigneeID }
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(assigneeID, forKey: .assigneeID)
    }
}

extension APIClient {
    /// 404 on a server without responsibility.
    public func forMe() async throws -> ForMe { try await send("GET", "v1/for-me") }

    public func assignees(projectID: UUID) async throws -> [Assignee] {
        try await send("GET", "v1/projects/\(projectID.uuidString.lowercased())/assignees")
    }

    public func setTaskAssignee(_ id: UUID, to assignee: UUID?) async throws -> TodoTask {
        try await send("PUT", "v1/tasks/\(id.uuidString.lowercased())/assignee", body: AssigneeBody(assigneeID: assignee))
    }

    public func setQuestionAssignee(_ id: UUID, to assignee: UUID?) async throws -> Question {
        try await send("PUT", "v1/questions/\(id.uuidString.lowercased())/assignee", body: AssigneeBody(assigneeID: assignee))
    }

    public func setReviewAssignee(_ id: UUID, to assignee: UUID?) async throws -> Review {
        try await send("PUT", "v1/reviews/\(id.uuidString.lowercased())/assignee", body: AssigneeBody(assigneeID: assignee))
    }
}

extension ForMe {
    /// Whether "Für mich" stands at the top of "Für dich". "Nothing waits for you" is only said once the page below is
    /// known and really has nothing waiting; otherwise the section would appear and vanish again.
    public static func showsSection(isEmpty: Bool, hasRequests: Bool, feedLoaded: Bool, hasOtherWaiting: Bool) -> Bool {
        !isEmpty || hasRequests || (feedLoaded && !hasOtherWaiting)
    }
}
