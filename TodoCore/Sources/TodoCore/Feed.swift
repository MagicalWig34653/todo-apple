import Foundation

// "Für dich" feed (backend ADR 0023, contracts/feed.yaml in the main repository).

public struct FeedActor: Codable, Sendable, Equatable, Hashable {
    /// `Person`, `Integration` or `Run`.
    public let type: String
    public let id: UUID
    public let name: String?
    public var isAgent: Bool { type != "Person" }
}

public struct FeedImage: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let attachmentID: UUID
    public let buildArtifactID: UUID?
    public let filename: String
    public let mediaType: String
    public let previewURL: String
    public let buildID: String?
    public let label: String?
    public let platform: String?
    public var id: UUID { attachmentID }
}

public struct FeedPost: Codable, Sendable, Equatable, Hashable, Identifiable {
    public enum Kind: String, Sendable { case progress, build, done, review, question, comment, agentRun = "agent_run" }
    public let id: UUID
    public let kind: String
    public let event: String
    /// started | finished | stopped | failed (agent runs), accepted | changes_requested (reviews).
    public let state: String?
    public let projectID: UUID
    public let projectName: String
    public let taskID: UUID
    public let taskTitle: String
    public let actor: FeedActor
    public let text: String?
    public let detail: String?
    public let percent: Int?
    public let images: [FeedImage]
    public let createdAt: Date?
    public var postKind: Kind? { Kind(rawValue: kind) }
}

/// Request body of a feed action; sent unchanged (plus the user's text in `inputField`).
public struct FeedActionBody: Codable, Sendable, Equatable, Hashable {
    public var answer: String?
    public var decision: String?
    public var note: String?
    public var status: String?
    public var version: Int?
}

public struct FeedAction: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let key: String
    public let label: String
    public let method: String
    public let path: String
    public let body: FeedActionBody?
    public let requiresInput: Bool
    public let inputField: String?
    public var id: String { key + "|" + label }
}

public struct FeedNeedsYou: Codable, Sendable, Equatable, Hashable, Identifiable {
    /// question | review | blocked | overdue | due
    public let id: String
    public let kind: String
    public let projectID: UUID
    public let projectName: String
    public let taskID: UUID
    public let taskTitle: String
    public let taskVersion: Int
    public let title: String
    public let detail: String?
    public let options: [String]
    public let blocking: Bool
    public let questionID: UUID?
    public let reviewID: UUID?
    public let dueAt: Date?
    public let actor: FeedActor?
    public let createdAt: Date?
    public let actions: [FeedAction]
    /// False when somebody else is responsible (feed.yaml 1.3.0); nil on older servers.
    public var concernsMe: Bool?
    public var assigneeID: UUID?
    public var assigneeName: String?
}

public struct FeedPage: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public let mode: String
    public let projectID: UUID?
    public let needsYou: [FeedNeedsYou]
    public let needsYouTotal: Int
    /// Pending confirmation requests of agents (ADR 0026); empty on older servers.
    public let confirmations: [FeedConfirmation]
    public let posts: [FeedPost]
    public let nextCursor: String?

    public init(generatedAt: Date, mode: String, projectID: UUID?, needsYou: [FeedNeedsYou], needsYouTotal: Int,
                confirmations: [FeedConfirmation] = [], posts: [FeedPost], nextCursor: String?) {
        self.generatedAt = generatedAt; self.mode = mode; self.projectID = projectID; self.needsYou = needsYou
        self.needsYouTotal = needsYouTotal; self.confirmations = confirmations; self.posts = posts; self.nextCursor = nextCursor
    }

    private enum CodingKeys: String, CodingKey { case generatedAt, mode, projectID, needsYou, needsYouTotal, confirmations, posts, nextCursor }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = try c.decode(Date.self, forKey: .generatedAt)
        mode = try c.decode(String.self, forKey: .mode)
        projectID = try c.decodeIfPresent(UUID.self, forKey: .projectID)
        needsYou = try c.decode([FeedNeedsYou].self, forKey: .needsYou)
        needsYouTotal = try c.decode(Int.self, forKey: .needsYouTotal)
        confirmations = try c.decodeIfPresent([FeedConfirmation].self, forKey: .confirmations) ?? []
        posts = try c.decode([FeedPost].self, forKey: .posts)
        nextCursor = try c.decodeIfPresent(String.self, forKey: .nextCursor)
    }
}

public enum FeedMode: String, Sendable { case all, classic, management }

/// A confirmation card of "Für dich": pending (`result == nil`) or decided here with its outcome.
public struct FeedConfirmationCard: Sendable, Equatable {
    public let item: FeedConfirmation
    public let result: ActionRequest?
}

struct DecidedConfirmation: Sendable, Equatable {
    let item: FeedConfirmation
    let result: ActionRequest
    /// The cards shown above it when it was decided; it is shown below them again (card B6D004D4).
    let above: [UUID]
}

/// The paged feed state: page 1 replaces everything, later pages append (deduplicated by post id).
public struct FeedState: Sendable, Equatable {
    public private(set) var needsYou: [FeedNeedsYou] = []
    public private(set) var needsYouTotal = 0
    public private(set) var confirmations: [FeedConfirmation] = []
    public private(set) var posts: [FeedPost] = []
    public private(set) var nextCursor: String?
    public private(set) var loaded = false

    public init() {}

    public mutating func replace(with page: FeedPage) {
        needsYou = page.needsYou; needsYouTotal = page.needsYouTotal; confirmations = page.confirmations; posts = page.posts; nextCursor = page.nextCursor; loaded = true
    }

    public mutating func append(_ page: FeedPage) {
        let known = Set(posts.map(\.id))
        posts += page.posts.filter { !known.contains($0.id) }
        nextCursor = page.nextCursor
    }

    /// Drops a handled item immediately (before the refetch confirms it).
    public mutating func remove(needsYouID id: String) {
        needsYou.removeAll { $0.id == id }
        needsYouTotal = max(0, needsYouTotal - 1)
    }

    /// Drops a decided confirmation immediately.
    public mutating func remove(confirmationID id: UUID) {
        confirmations.removeAll { $0.id == id }
    }

    /// Confirmations decided here, kept with their outcome line (survive refetches of page 1).
    private var decided: [DecidedConfirmation] = []

    /// Records the outcome of a confirmation decided here; it leaves the pending list and shows its result instead.
    /// The cards shown above this one; capture it before the request, a refetch may drop the card before the answer is there.
    public func cardsAbove(confirmationID id: UUID) -> [UUID] {
        Array(confirmationCards.map(\.item.id).prefix { $0 != id })
    }

    /// The card keeps its place, so its outcome stays where the person looked.
    public mutating func decide(_ item: FeedConfirmation, result: ActionRequest, below above: [UUID]? = nil) {
        let above = above ?? cardsAbove(confirmationID: item.id)
        decided.removeAll { $0.item.id == item.id }
        decided.append(DecidedConfirmation(item: item, result: result, above: above))
        remove(confirmationID: item.id)
    }

    /// Pending confirmations plus the ones decided here (outcome line), each of those below the cards that were above it.
    public var confirmationCards: [FeedConfirmationCard] {
        let done = Set(decided.map(\.item.id))
        var cards = confirmations.filter { !done.contains($0.id) }.map { FeedConfirmationCard(item: $0, result: nil) }
        for d in decided {
            let index = cards.lastIndex { d.above.contains($0.item.id) }.map { $0 + 1 } ?? 0
            cards.insert(FeedConfirmationCard(item: d.item, result: d.result), at: index)
        }
        return cards
    }

    public var isEmpty: Bool { loaded && needsYou.isEmpty && confirmations.isEmpty && posts.isEmpty }
}

extension APIClient {
    /// `GET /v1/feed`. Throws `APIError.notFound` on servers without the feed (or an invisible project).
    public func feed(cursor: String? = nil, limit: Int? = nil, projectID: UUID? = nil, mode: FeedMode? = nil) async throws -> FeedPage {
        var query: [URLQueryItem] = []
        if let cursor { query.append(.init(name: "cursor", value: cursor)) }
        if let limit { query.append(.init(name: "limit", value: String(limit))) }
        if let projectID { query.append(.init(name: "projectID", value: projectID.uuidString.lowercased())) }
        if let mode { query.append(.init(name: "mode", value: mode.rawValue)) }
        return try await send("GET", "v1/feed", query: query)
    }

    /// Performs a feed action as the server described it. `input` fills `inputField` when `requiresInput`.
    public func perform(_ action: FeedAction, input: String? = nil) async throws {
        var body = action.body ?? FeedActionBody()
        if action.requiresInput {
            let text = input?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            switch action.inputField {
            case "answer": guard !text.isEmpty else { throw APIError.invalidInput(reason: "answer_required") }; body.answer = text
            case "note": body.note = text.isEmpty ? nil : text
            default: break
            }
        }
        let path = action.path.hasPrefix("/") ? String(action.path.dropFirst()) : action.path
        let _: EmptyReply = try await send(action.method, path, body: body)
    }
}

private struct EmptyReply: Decodable {
    init(from decoder: any Decoder) throws {}
}
