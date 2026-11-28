import Foundation

// Responsibility (backend ADR 0043, contracts/assignments.yaml). STUB: tests first.

public enum AssignmentKind: String, Sendable { case task, question, review }

public struct Assignee: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let userID: UUID
    public let displayName: String
    public let assignableTo: [String]
    public let isMe: Bool
    public var id: UUID { userID }
    public init(userID: UUID, displayName: String, assignableTo: [String], isMe: Bool) {
        self.userID = userID; self.displayName = displayName; self.assignableTo = assignableTo; self.isMe = isMe
    }
}

extension Array where Element == Assignee {
    public func candidates(for kind: AssignmentKind) -> [Assignee] { [] }
}

public struct ForMe: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public var tasks: [TodoTask]
    public var questions: [Question]
    public var reviews: [Review]
    public let truncated: Bool
    public var count: Int { 0 }
    public var isEmpty: Bool { true }
}

public enum AssignmentRules {
    public static func mayDecideReview(reviewerID: UUID?, me: UUID?, role: ShareRole?) -> Bool { false }
    public static func mayHandOver(_ kind: AssignmentKind, reviewerID: UUID?, me: UUID?, role: ShareRole?, runner: Bool) -> Bool { false }
    public static func name(of id: UUID?, serverName: String?, people: [Assignee], me: (id: UUID, name: String)? = nil) -> String? { nil }
}

extension APIClient {
    public func forMe() async throws -> ForMe { throw APIError.notFound }
    public func assignees(projectID: UUID) async throws -> [Assignee] { throw APIError.notFound }
    public func setTaskAssignee(_ id: UUID, to assignee: UUID?) async throws -> TodoTask { throw APIError.notFound }
    public func setQuestionAssignee(_ id: UUID, to assignee: UUID?) async throws -> Question { throw APIError.notFound }
    public func setReviewAssignee(_ id: UUID, to assignee: UUID?) async throws -> Review { throw APIError.notFound }
}
