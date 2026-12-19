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
    /// Deploys waiting for approval, part of `count`.
    public let deploys: Int

    public init(count: Int = 0, blocking: Int = 0, reviews: Int = 0, deploys: Int = 0) {
        self.count = count; self.blocking = blocking; self.reviews = reviews; self.deploys = deploys
    }

    /// The quiet part beside the blocking one, so the strong number never stands for more than what blocks.
    public var open: Int { max(0, count - blocking - deploys) }
    public var openKind: Kind {
        let r = min(reviews, open)
        return r == 0 ? .question : r == open ? .review : .mixed
    }

    /// Sum over several projects, e.g. a collapsed parent with its sub-projects.
    public static func sum(_ ids: [UUID], in marks: [UUID: AttentionMark]) -> AttentionMark {
        ids.compactMap { marks[$0] }.reduce(AttentionMark()) {
            AttentionMark(count: $0.count + $1.count, blocking: $0.blocking + $1.blocking, reviews: $0.reviews + $1.reviews,
                          deploys: $0.deploys + $1.deploys)
        }
    }

    /// Phone tab badge (one per tab on iOS): while something blocks only that number, with the warning sign, on red;
    /// otherwise the total on the quiet colour. So red never stands for more than what blocks.
    public var tabBadge: String? {
        if blocking > 0 { return "⚠︎ " + Self.capped(blocking, max: 9) }
        return count > 0 ? Self.capped(count, max: 9) : nil
    }

    /// Above `max` a mark reads "max+" so it keeps its width; spoken words keep the exact number.
    public static func capped(_ n: Int, max: Int) -> String { n > max ? "\(max)+" : String(n) }
}

/// Colours of the marks as 0xRRGGBB, here so their contrast is tested.
public enum AttentionPalette {
    public static let blockingFill: UInt32 = 0xC2211C
    /// Quiet tab badge behind white text.
    public static let quietFill: UInt32 = 0x0A56B0
    public static let quietLight: UInt32 = 0x0A56B0
    public static let quietLightHighContrast: UInt32 = 0x003F88
    public static let quietDark: UInt32 = 0x6CB2FF
    public static let quietDarkHighContrast: UInt32 = 0x9CCBFF
    /// Row, canvas and sidebar grounds the quiet mark sits on.
    public static let lightGrounds: [UInt32] = [0xFFFFFF, 0xF7F7F7, 0xF2F2F7]
    public static let darkGrounds: [UInt32] = [0x1C1C1E, 0x262628, 0x2C2C2E]

    /// Ground of the selected sidebar row (iPad, Mac): neutral, so red stays reserved for what blocks.
    public static let selectedLight: UInt32 = 0xE5E5EA
    public static let selectedDark: UInt32 = 0x3A3A3C

    /// WCAG 2 contrast ratio.
    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ c: UInt32) -> Double {
            let l = [16, 8, 0].map { shift -> Double in
                let v = Double((c >> UInt32(shift)) & 0xFF) / 255
                return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}

extension AttentionMark {
    /// "Für dich" (`forYouTotal` of the PWA): the conversations that concern the person count next to questions and
    /// reviews; only questions block.
    public static func forYou(attention: Int, blocking: Int, unread: ChatUnread?) -> AttentionMark {
        AttentionMark(count: attention + (unread?.forYou.count ?? 0), blocking: min(blocking, attention))
    }
}

extension ChatUnread {
    /// Badge of the "Projekte" tab: the new messages over all projects, nil without any (`tab-chat-new` of the PWA).
    public var tabBadge: String? { total > 0 ? AttentionMark.capped(total, max: 99) : nil }
}

extension CommandSummary {
    /// Projects without anything open are left out.
    public var attentionByProject: [UUID: AttentionMark] {
        var out: [UUID: AttentionMark] = [:]
        for e in concerningByProject ?? [] where e.questions + e.reviews > 0 {
            let count = e.questions + e.reviews
            out[e.projectID] = AttentionMark(count: count, blocking: min(e.blocking, count), reviews: e.reviews)
        }
        for d in waiting(at: Date()) {
            let mark = out[d.projectID] ?? AttentionMark()
            out[d.projectID] = AttentionMark(count: mark.count + 1, blocking: mark.blocking, reviews: mark.reviews, deploys: mark.deploys + 1)
        }
        return out
    }
}
