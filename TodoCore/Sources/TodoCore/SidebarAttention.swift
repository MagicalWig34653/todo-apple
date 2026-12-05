import Foundation

// Sidebar marks (card 652BCAD4). Same rules as the PWA (web/src/lib/sidebarAttention.ts in the main repository).

public struct ProjectAttention: Codable, Sendable, Equatable {
    public let projectID: UUID
    public let questions: Int
    public let reviews: Int
    /// Of `questions`: marked blocking.
    public let blocking: Int
}

/// Open questions plus reviews; `blocking` and `reviews` are parts of `count` (reviews never block).
public struct AttentionMark: Sendable, Equatable {
    public enum Kind: Sendable, Equatable { case question, review, mixed }

    public let count: Int
    public let blocking: Int
    public let reviews: Int

    public init(count: Int = 0, blocking: Int = 0, reviews: Int = 0) {
        self.count = count; self.blocking = blocking; self.reviews = reviews
    }

    /// The quiet part beside the blocking one, so the strong number never stands for more than what blocks.
    public var open: Int { max(0, count - blocking) }
    public var openKind: Kind {
        let r = min(reviews, open)
        return r == 0 ? .question : r == open ? .review : .mixed
    }

    /// Sum over several projects, e.g. a collapsed parent with its sub-projects.
    public static func sum(_ ids: [UUID], in marks: [UUID: AttentionMark]) -> AttentionMark {
        ids.compactMap { marks[$0] }.reduce(AttentionMark()) {
            AttentionMark(count: $0.count + $1.count, blocking: $0.blocking + $1.blocking, reviews: $0.reviews + $1.reviews)
        }
    }

    /// Above `max` a mark reads "max+" so it keeps its width; spoken words keep the exact number.
    public static func capped(_ n: Int, max: Int) -> String { n > max ? "\(max)+" : String(n) }
}

extension CommandSummary {
    /// Projects without anything open are left out.
    public var attentionByProject: [UUID: AttentionMark] {
        var out: [UUID: AttentionMark] = [:]
        for e in concerningByProject ?? [] where e.questions + e.reviews > 0 {
            let count = e.questions + e.reviews
            out[e.projectID] = AttentionMark(count: count, blocking: min(e.blocking, count), reviews: e.reviews)
        }
        return out
    }
}
