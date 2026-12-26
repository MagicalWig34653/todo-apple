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
    public enum Kind: String, Sendable { case progress, build, done, review, question, comment, plan, agentRun = "agent_run" }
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
    /// Localization key of a plan post's verb, by the event behind it.
    public var planTitleKey: String {
        switch event {
        case "plan.written": "feed.post.planWritten"
        case "plan.approved": "feed.post.planApproved"
        case "plan.changes_requested": "feed.post.planChanges"
        default: "feed.post.plan"
        }
    }
}

/// Request body of a feed action; sent unchanged (plus the user's text in `inputField`).
public struct FeedActionBody: Codable, Sendable, Equatable, Hashable {
    public var answer: String?
    public var decision: String?
    public var note: String?
    public var status: String?
    public var version: Int?
    public var comment: String?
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
    /// Security alarm (feed.yaml 1.5.0); true or absent.
    public let alarm: Bool?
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

/// A connection wanted a project (ADR 0028); the card allows or ignores it.
public struct FeedAccessRequest: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let connectionName: String
    public let projectName: String
    /// The connection is capped by this role of its owner.
    public let role: String
    public let count: Int
    public let lastAt: Date
}

public struct FeedPage: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public let mode: String
    public let projectID: UUID?
    public let needsYou: [FeedNeedsYou]
    public let needsYouTotal: Int
    /// Pending confirmation requests of agents (ADR 0026); empty on older servers.
    public let confirmations: [FeedConfirmation]
    /// Card E0BAE513: deletion requests bundled per card; empty on older servers.
    public let confirmationBundles: [ConfirmationBundle]
    public let posts: [FeedPost]
    public let nextCursor: String?
    /// Empty on older servers.
    public private(set) var accessRequests: [FeedAccessRequest] = []

    public init(generatedAt: Date, mode: String, projectID: UUID?, needsYou: [FeedNeedsYou], needsYouTotal: Int,
                confirmations: [FeedConfirmation] = [], confirmationBundles: [ConfirmationBundle] = [], posts: [FeedPost], nextCursor: String?) {
        self.generatedAt = generatedAt; self.mode = mode; self.projectID = projectID; self.needsYou = needsYou
        self.needsYouTotal = needsYouTotal; self.confirmations = confirmations; self.confirmationBundles = confirmationBundles; self.posts = posts; self.nextCursor = nextCursor
    }

    private enum CodingKeys: String, CodingKey { case generatedAt, mode, projectID, needsYou, needsYouTotal, confirmations, confirmationBundles, posts, nextCursor, accessRequests }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = try c.decode(Date.self, forKey: .generatedAt)
        mode = try c.decode(String.self, forKey: .mode)
        projectID = try c.decodeIfPresent(UUID.self, forKey: .projectID)
        needsYou = try c.decode([FeedNeedsYou].self, forKey: .needsYou)
        needsYouTotal = try c.decode(Int.self, forKey: .needsYouTotal)
        confirmations = try c.decodeIfPresent([FeedConfirmation].self, forKey: .confirmations) ?? []
        confirmationBundles = try c.decodeIfPresent([ConfirmationBundle].self, forKey: .confirmationBundles) ?? []
        posts = try c.decode([FeedPost].self, forKey: .posts)
        nextCursor = try c.decodeIfPresent(String.self, forKey: .nextCursor)
        accessRequests = try c.decodeIfPresent([FeedAccessRequest].self, forKey: .accessRequests) ?? []
    }
}

public enum FeedMode: String, Sendable { case all, classic, management }

/// A confirmation card of "Für dich": pending (`result == nil`) or decided here with its outcome.
public struct FeedConfirmationCard: Sendable, Equatable {
    public let item: FeedConfirmation
    public let result: ActionRequest?
}

/// A bundle card of "Für dich": pending (`outcome == nil`) or decided here.
public struct FeedBundleCard: Sendable, Equatable {
    /// The bundle key while pending; unique per decision afterwards (the open rest keeps the key).
    public let id: String
    public let bundle: ConfirmationBundle
    public let outcome: BundleOutcome?
    /// Decided cards: how many entries of the bundle are still undecided.
    public var stillOpen = 0
}

/// One entry of the "Bestätigung nötig" section: a single request or a bundle.
public enum FeedDecisionCard: Sendable, Equatable, Identifiable {
    case single(FeedConfirmationCard)
    case bundle(FeedBundleCard)

    public var id: String {
        switch self {
        case .single(let card): card.item.id.uuidString
        case .bundle(let card): card.id
        }
    }
    public var single: FeedConfirmationCard? { if case .single(let card) = self { card } else { nil } }
    public var bundle: FeedBundleCard? { if case .bundle(let card) = self { card } else { nil } }
}

struct DecidedCard: Sendable, Equatable {
    let card: FeedDecisionCard
    /// The ids of the cards shown above it when it was decided; it is shown below them again (card B6D004D4).
    let above: [String]
}

/// The paged feed state: page 1 replaces everything, later pages append (deduplicated by post id).
public struct FeedState: Sendable, Equatable {
    public private(set) var needsYou: [FeedNeedsYou] = []
    public private(set) var needsYouTotal = 0
    public private(set) var confirmations: [FeedConfirmation] = []
    public private(set) var confirmationBundles: [ConfirmationBundle] = []
    public private(set) var posts: [FeedPost] = []
    public private(set) var nextCursor: String?
    public private(set) var accessRequests: [FeedAccessRequest] = []
    public private(set) var loaded = false

    public init() {}

    public mutating func replace(with page: FeedPage) {
        needsYou = page.needsYou; needsYouTotal = page.needsYouTotal; confirmations = page.confirmations; posts = page.posts; nextCursor = page.nextCursor; loaded = true
        confirmationBundles = page.confirmationBundles
        accessRequests = page.accessRequests
        dropDecidedBundleItems()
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

    public mutating func remove(accessRequestID id: UUID) {
        accessRequests.removeAll { $0.id == id }
    }

    /// Drops a decided confirmation immediately.
    public mutating func remove(confirmationID id: UUID) {
        confirmations.removeAll { $0.id == id }
    }

    /// Requests and bundles decided here, kept with their outcome line (survive refetches of page 1).
    private var decided: [DecidedCard] = []
    /// Ids a bundled decision answered; a refetch that started earlier must not bring them back.
    private var answered: Set<UUID> = []

    private mutating func dropDecidedBundleItems() {
        confirmationBundles = confirmationBundles.compactMap { bundle in
            let open = bundle.items.filter { !answered.contains($0.id) }
            if open.count == bundle.items.count { return bundle }
            return open.isEmpty ? nil : bundle.keeping(open)
        }
    }

    /// The cards shown above this one; capture it before the request, a refetch may drop the card before the answer is there.
    public func cardsAbove(cardID id: String) -> [String] {
        Array(decisionCards.map(\.id).prefix { $0 != id })
    }

    public func cardsAbove(confirmationID id: UUID) -> [String] { cardsAbove(cardID: id.uuidString) }

    /// Records the outcome of a confirmation decided here; it leaves the pending list and shows its result instead.
    /// The card keeps its place, so its outcome stays where the person looked.
    public mutating func decide(_ item: FeedConfirmation, result: ActionRequest, below above: [String]? = nil) {
        let above = above ?? cardsAbove(confirmationID: item.id)
        decided.removeAll { $0.card.id == item.id.uuidString }
        answered.insert(item.id)
        decided.append(DecidedCard(card: .single(FeedConfirmationCard(item: item, result: result)), above: above))
        remove(confirmationID: item.id)
    }

    /// Records a bundled decision: the card shows the outcome, the unticked items stay open as a bundle below it.
    /// `bundle` is the card as it was when the person decided.
    public mutating func decide(_ bundle: ConfirmationBundle, _ decision: BundleDecision, results: [BundleDecideResult], below above: [String]? = nil) {
        let above = above ?? cardsAbove(cardID: bundle.key)
        guard let first = results.first else { return }
        // `server_error` entries are still open on the server (card DCF70AB8).
        answered.formUnion(results.filter { $0.code != "server_error" }.map(\.id))
        dropDecidedBundleItems()
        let card = FeedBundleCard(id: "\(bundle.key)#\(first.id.uuidString)", bundle: bundle,
                                  outcome: BundleOutcome(decision: decision, results: results))
        decided.removeAll { $0.card.id == card.id }
        decided.append(DecidedCard(card: .bundle(card), above: above))
    }

    /// Pending single requests and bundles, newest first (each list keeps the server's order), plus the ones decided here,
    /// each of those below the cards that were above it.
    public var decisionCards: [FeedDecisionCard] {
        let done = Set(decided.map(\.card.id))
        var singles = confirmations.filter { !done.contains($0.id.uuidString) }[...]
        var bundles = confirmationBundles[...]
        var cards: [FeedDecisionCard] = []
        while !singles.isEmpty || !bundles.isEmpty {
            let single = singles.first, bundle = bundles.first
            if let bundle, single == nil || (bundle.createdAt ?? .distantPast) > (single?.createdAt ?? .distantPast) {
                cards.append(.bundle(FeedBundleCard(id: bundle.key, bundle: bundle, outcome: nil)))
                bundles.removeFirst()
            } else if let single {
                cards.append(.single(FeedConfirmationCard(item: single, result: nil)))
                singles.removeFirst()
            }
        }
        for d in decided {
            let index = cards.lastIndex { d.above.contains($0.id) }.map { $0 + 1 } ?? 0
            var card = d.card
            if case .bundle(var b) = card {
                b.stillOpen = b.bundle.items.filter { !answered.contains($0.id) }.count
                card = .bundle(b)
            }
            cards.insert(card, at: index)
        }
        return cards
    }

    /// The single confirmation cards of `decisionCards`.
    public var confirmationCards: [FeedConfirmationCard] { decisionCards.compactMap(\.single) }

    public var isEmpty: Bool { loaded && needsYou.isEmpty && decisionCards.isEmpty && posts.isEmpty }
}

extension APIClient {
    /// `GET /v1/feed`. Throws `APIError.notFound` on servers without the feed (or an invisible project).
    public func feed(cursor: String? = nil, limit: Int? = nil, projectID: UUID? = nil, mode: FeedMode? = nil) async throws -> FeedPage {
        var query: [URLQueryItem] = []
        if let cursor { query.append(.init(name: "cursor", value: cursor)) }
        if let limit { query.append(.init(name: "limit", value: String(limit))) }
        if let projectID { query.append(.init(name: "projectID", value: projectID.uuidString.lowercased())) }
        if let mode { query.append(.init(name: "mode", value: mode.rawValue)) }
        // Card E0BAE513: deletion requests come bundled per card; older servers ignore the parameter.
        query.append(.init(name: "bundled", value: "true"))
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
            case "comment": guard !text.isEmpty else { throw APIError.invalidInput(reason: "comment_required") }; body.comment = text
            default: break
            }
        }
        let path = action.path.hasPrefix("/") ? String(action.path.dropFirst()) : action.path
        let _: EmptyReply = try await send(action.method, path, body: body)
    }
}

extension APIClient {
    /// Allows (adds the project to the connection) or ignores an access request.
    public func decideAccessRequest(_ id: UUID, allow: Bool) async throws {
        let _: EmptyReply = try await send("POST", "v1/connection-access-requests/\(id.uuidString.lowercased())/\(allow ? "allow" : "ignore")", body: FeedActionBody())
    }
}

private struct EmptyReply: Decodable {
    init(from decoder: any Decoder) throws {}
}
