import Foundation

// The note field of a pending review (card 05B87E9E): free text means "request changes", so it locks accepting.

public enum ReviewNote {
    /// Whether `decision` may be triggered while `draft` stands in the note field (blanks and line breaks count as empty):
    /// accepting, which includes choosing a variant, only without text; requesting changes only with text.
    public static func allows(_ decision: ReviewDecision, draft: String) -> Bool {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        switch decision {
        case .accept: return empty
        case .requestChanges: return !empty
        }
    }
}
