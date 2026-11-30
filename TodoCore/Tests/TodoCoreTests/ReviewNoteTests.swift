import XCTest

@testable import TodoCore

/// Card 05B87E9E: with free text in the note field a review can only be sent back, never accepted.
final class ReviewNoteTests: XCTestCase {
    private let blank = ["", " ", "   ", "\n", " \n\t ", "\u{00A0}", "\r\n"]
    private let text = ["x", " x ", "Bitte noch ändern", "\nAbsatz\n", ".", "👍"]

    func testAcceptIsAllowedWithoutText() {
        for draft in blank { XCTAssertTrue(ReviewNote.allows(.accept, draft: draft), "blank \(draft.debugDescription)") }
    }

    func testAcceptIsLockedWithText() {
        for draft in text { XCTAssertFalse(ReviewNote.allows(.accept, draft: draft), "text \(draft.debugDescription)") }
    }

    func testRequestChangesNeedsText() {
        for draft in blank { XCTAssertFalse(ReviewNote.allows(.requestChanges, draft: draft), "blank \(draft.debugDescription)") }
        for draft in text { XCTAssertTrue(ReviewNote.allows(.requestChanges, draft: draft), "text \(draft.debugDescription)") }
    }

    /// Exactly one of the two decisions is open for any content of the field.
    func testExactlyOneDecisionIsOpen() {
        for draft in blank + text {
            XCTAssertNotEqual(ReviewNote.allows(.accept, draft: draft), ReviewNote.allows(.requestChanges, draft: draft), draft.debugDescription)
        }
    }
}
