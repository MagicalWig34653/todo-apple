import Foundation

// The note field of a pending review (card 05B87E9E): free text means "request changes", so it locks accepting.

public enum ReviewNote {
    /// Whether `decision` may be triggered while `draft` stands in the note field. Choosing a variant is an `.accept`.
    public static func allows(_ decision: ReviewDecision, draft: String) -> Bool {
        true // placeholder for the red run
    }
}
