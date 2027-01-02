import Foundation

// The decision stack (card 8D7100AF, contract decision-stack.yaml in the main repository): everything that waits for the
// person's decision, newest first. The server only lists; "Später" and "Rückgängig" live in the running view.

/// A kind of entry this app can decide. Entries of an unknown kind are left out of the list.
public enum DecisionKind: String, Sendable, Codable { case question, review, plan }

public struct DecisionItem: Sendable, Equatable, Identifiable, Decodable {
    /// Stable per object: `question:<uuid>`, `review:<uuid>`, `plan:<taskID>:<version>`.
    public let id: String
    public let kind: DecisionKind
    public let projectID: UUID
    public let projectName: String
    public let taskID: UUID
    public let taskTitle: String
    public let title: String
    public let detail: String?
    public let recommendation: String?
    public let options: [String]
    public let blocking: Bool
    public let questionID: UUID?
    public let reviewID: UUID?
    public let planVersion: Int?
    public let variants: [ReviewVariant]
    public let attachmentIDs: [UUID]
    public let images: [FeedImage]
    public let actor: FeedActor
    public let createdAt: Date?
    public let waitingAgents: Int
    /// Upload, deletion, cost or a plan approval may be at stake: never decided by a swipe.
    public let tapOnly: Bool
    public let concernsMe: Bool
    public let assigneeID: UUID?
    public let assigneeName: String?

    private enum CodingKeys: String, CodingKey {
        case id, kind, projectID, projectName, taskID, taskTitle, title, detail, recommendation, options, blocking, questionID,
             reviewID, planVersion, variants, attachmentIDs, images, actor, createdAt, waitingAgents, tapOnly, concernsMe,
             assigneeID, assigneeName
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(DecisionKind.self, forKey: .kind)
        projectID = try c.decode(UUID.self, forKey: .projectID)
        projectName = try c.decode(String.self, forKey: .projectName)
        taskID = try c.decode(UUID.self, forKey: .taskID)
        taskTitle = try c.decode(String.self, forKey: .taskTitle)
        title = try c.decode(String.self, forKey: .title)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        recommendation = try c.decodeIfPresent(String.self, forKey: .recommendation)
        options = try c.decodeIfPresent([String].self, forKey: .options) ?? []
        blocking = try c.decodeIfPresent(Bool.self, forKey: .blocking) ?? false
        questionID = try c.decodeIfPresent(UUID.self, forKey: .questionID)
        reviewID = try c.decodeIfPresent(UUID.self, forKey: .reviewID)
        planVersion = try c.decodeIfPresent(Int.self, forKey: .planVersion)
        variants = LenientVariants.decode(from: c, forKey: .variants)
        attachmentIDs = try c.decodeIfPresent([UUID].self, forKey: .attachmentIDs) ?? []
        images = try c.decodeIfPresent([FeedImage].self, forKey: .images) ?? []
        actor = try c.decode(FeedActor.self, forKey: .actor)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        waitingAgents = try c.decodeIfPresent(Int.self, forKey: .waitingAgents) ?? 0
        // Missing means "not said": then only a tap decides.
        tapOnly = try c.decodeIfPresent(Bool.self, forKey: .tapOnly) ?? true
        concernsMe = try c.decodeIfPresent(Bool.self, forKey: .concernsMe) ?? true
        assigneeID = try c.decodeIfPresent(UUID.self, forKey: .assigneeID)
        assigneeName = try c.decodeIfPresent(String.self, forKey: .assigneeName)
    }
}

public struct DecisionStackPage: Sendable, Equatable, Decodable {
    /// Everything that waits; `items` holds at most 100 of it.
    public let total: Int
    public let items: [DecisionItem]

    private enum CodingKeys: String, CodingKey { case total, items }
    private struct Slot: Decodable {
        let value: DecisionItem?
        init(from decoder: any Decoder) { value = try? DecisionItem(from: decoder) }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        total = try c.decode(Int.self, forKey: .total)
        items = try c.decode([Slot].self, forKey: .items).compactMap(\.value)
    }
}

extension APIClient {
    /// `GET /v1/decision-stack`. Throws `APIError.notFound` on servers without the stack (or an invisible project).
    public func decisionStack(projectID: UUID? = nil) async throws -> DecisionStackPage {
        try await send("GET", "v1/decision-stack",
                       query: projectID.map { [URLQueryItem(name: "projectID", value: $0.uuidString.lowercased())] } ?? [])
    }
}

/// What the order of the pile needs from an entry.
public struct DecisionStackRef: Sendable, Equatable {
    public let id: String
    public let createdAt: Date?
    public init(id: String, createdAt: Date?) { self.id = id; self.createdAt = createdAt }
}

/// One thing "Rückgängig" can take back.
public enum DecisionStep: Sendable, Equatable {
    case later(String)
    /// Decided, but not sent yet.
    case held(String)
    /// A sent review decision; the server can still undo it (ADR 0027).
    case sent(String, task: UUID)

    public var id: String {
        switch self {
        case .later(let id), .held(let id), .sent(let id, _): id
        }
    }
}

/// What the running view knows beyond the server's list. Nothing of this is stored or sent.
public struct DecisionStackState: Sendable, Equatable {
    private var later: [String] = []
    private var front: String?
    private var held: [String: UUID?] = [:]
    private var sent: Set<String> = []
    private var history: [DecisionStep] = []

    public init() {}

    public var canTakeBack: Bool { !history.isEmpty }

    /// The ids of the pile, top first: the one just taken back, then newest first, then "Später" in the order postponed.
    public func order(of entries: [DecisionStackRef]) -> [String] {
        let open = entries.filter { held[$0.id] == nil && !sent.contains($0.id) }
        // Equal times keep the given order: the server sorted with fractions the wire does not carry (as in the web app).
        let newest = open.enumerated().sorted { a, b in
            let x = a.element.createdAt ?? .distantPast, y = b.element.createdAt ?? .distantPast
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element.id)
        let ids = Set(newest)
        var result = newest.filter { !later.contains($0) } + later.filter(ids.contains)
        if let front, let index = result.firstIndex(of: front) {
            result.insert(result.remove(at: index), at: 0)
        }
        return result
    }

    public mutating func postpone(_ id: String) {
        later.removeAll { $0 == id }
        later.append(id)
        if front == id { front = nil }
        history.append(.later(id))
    }

    /// `review`: the card of a review decision, which can be undone after sending.
    public mutating func hold(_ id: String, review: UUID?) {
        held[id] = review
        if front == id { front = nil }
        history.removeAll { $0.id == id }
        history.append(.held(id))
    }

    /// The request is on its way: there is nothing to take back until it arrived.
    public mutating func beginSend(_ id: String) {
        history.removeAll { $0.id == id }
    }

    public mutating func didSend(_ id: String) {
        guard let review = held.removeValue(forKey: id) else { return }
        sent.insert(id)
        if let review { history.append(.sent(id, task: review)) }
    }

    public mutating func didFail(_ id: String) {
        held.removeValue(forKey: id)
        history.removeAll { $0.id == id }
        front = id
    }

    /// Takes the last step back. A `.sent` step stays hidden until the server undid it (`revive`).
    public mutating func takeBack() -> DecisionStep? {
        guard let step = history.popLast() else { return nil }
        switch step {
        case .later(let id):
            later.removeAll { $0 == id }
            front = id
        case .held(let id):
            held.removeValue(forKey: id)
            front = id
        case .sent: break
        }
        return step
    }

    public mutating func revive(_ id: String) {
        sent.remove(id)
        front = id
    }

    /// The server's undo did not happen: the step can be tried again.
    public mutating func restore(_ step: DecisionStep) {
        history.append(step)
    }

    /// Lets the newest card come up again.
    public mutating func showNewest() { front = nil }

    /// "Opened again" (Lino 26.12.2026): newest first once more; what was decided stays decided.
    public mutating func reopen() {
        later = []
        front = nil
        history.removeAll { if case .later = $0 { true } else { false } }
    }
}

/// What "Ja" and "Nein" send where they exist.
public struct DecisionYesNo: Sendable, Equatable {
    public let yes: String
    public let no: String
    public init(yes: String, no: String) { self.yes = yes; self.no = no }

    /// A review without variants, or a question answered with exactly "Ja…" and "Nein…"; never where only a tap decides.
    public init?(kind: DecisionKind, options: [String], tapOnly: Bool, hasVariants: Bool) {
        guard !tapOnly else { return nil }
        switch kind {
        case .review where !hasVariants:
            self.init(yes: ReviewDecision.accept.rawValue, no: ReviewDecision.requestChanges.rawValue)
        case .question where options.count == 2 && Self.starts(options[0], with: "ja") && Self.starts(options[1], with: "nein"):
            self.init(yes: options[0], no: options[1])
        default:
            return nil
        }
    }

    private static func starts(_ text: String, with word: String) -> Bool {
        let lower = text.lowercased().drop(while: \.isWhitespace)
        guard lower.hasPrefix(word) else { return false }
        let next = lower.dropFirst(word.count).first
        return !(next?.isLetter ?? false) && !(next?.isNumber ?? false)
    }
}

/// A finished drag: right is "Ja", left "Nein", down "Später".
public enum DecisionSwipe: Sendable, Equatable {
    case yes, no, later
    public static let distance = 90.0

    public init?(x: Double, y: Double) {
        if abs(x) > abs(y), abs(x) > Self.distance { self = x > 0 ? .yes : .no }
        else if y > Self.distance, y > abs(x) { self = .later }
        else { return nil }
    }
}
