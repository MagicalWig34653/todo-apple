import XCTest

@testable import TodoCore

/// Card BE8064D1: which attachments of a card count, which are folded away (same rule as the PWA).
final class AttachmentGroupsTests: XCTestCase {
    private static func file(_ name: String, sum: String, id: UUID = UUID(), superseded: Bool = false) throws -> TaskAttachment {
        var json: [String: Any] = [
            "id": id.uuidString, "taskID": UUID().uuidString, "filename": name, "role": "result",
            "mediaType": "application/pdf", "size": 10, "checksum": sum, "status": "ready",
        ]
        if superseded { json["supersededAt"] = "2026-12-15T03:00:00Z" }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(TaskAttachment.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testReviewFileMarkedByHandLeavesTheValidOnes() throws {
        let kept = UUID(), marked = UUID()
        let files = [try Self.file("a.pdf", sum: "a", id: kept), try Self.file("b.pdf", sum: "b", id: marked, superseded: true)]
        let groups = AttachmentGroups(files, named: [kept, marked])
        XCTAssertEqual(groups.valid.map(\.filename), ["a.pdf"])
        XCTAssertEqual(groups.superseded.map(\.filename), ["b.pdf"], "marked by hand: folded under Überholt, not among the valid ones")
    }

    func testDecodesSupersededAt() throws {
        XCTAssertNotNil(try Self.file("a.pdf", sum: "1", superseded: true).supersededAt)
        XCTAssertNil(try Self.file("a.pdf", sum: "1").supersededAt)
    }

    func testReviewFilesAreValidAndTheRestIsOlder() throws {
        let named = UUID()
        let files = [
            try Self.file("v10.pdf", sum: "c"), try Self.file("v2.pdf", sum: "b"),
            try Self.file("final.pdf", sum: "a", id: named), try Self.file("alt.pdf", sum: "d", superseded: true),
        ]
        let groups = AttachmentGroups(files, named: [named])
        XCTAssertEqual(groups.valid.map(\.filename), ["final.pdf"])
        XCTAssertEqual(groups.older.map(\.filename), ["v2.pdf", "v10.pdf"], "by name, numbers in order")
        XCTAssertEqual(groups.superseded.map(\.filename), ["alt.pdf"])
    }

    func testEqualChecksumShowsOnceAndACopyOfAReviewFileCountsAsIt() throws {
        let named = UUID()
        let files = [
            try Self.file("copy.pdf", sum: "a"), try Self.file("final.pdf", sum: "a", id: named),
            try Self.file("x.pdf", sum: "b", superseded: true), try Self.file("y.pdf", sum: "b"),
        ]
        let groups = AttachmentGroups(files, named: [named])
        XCTAssertEqual(groups.valid.map(\.filename), ["final.pdf"])
        XCTAssertEqual(groups.older.map(\.filename), ["y.pdf"], "the valid copy wins over the superseded one")
        XCTAssertTrue(groups.superseded.isEmpty)
    }

    func testWithoutReviewFilesNothingIsFolded() throws {
        let files = [try Self.file("b.pdf", sum: "2"), try Self.file("a.pdf", sum: "1"), try Self.file("c.pdf", sum: "3", superseded: true)]
        let groups = AttachmentGroups(files, named: [])
        XCTAssertEqual(groups.valid.map(\.filename), ["a.pdf", "b.pdf"])
        XCTAssertTrue(groups.older.isEmpty)
        XCTAssertEqual(groups.superseded.map(\.filename), ["c.pdf"])
    }

    func testPendingReviewNamesItsFilesAndVariantFiles() throws {
        let file = UUID(), variant = UUID()
        func review(_ state: String) throws -> Review {
            let json = """
                {"id":"\(UUID())","taskID":"\(UUID())","state":"\(state)","requestedByType":"Integration","summary":"s","version":1,
                 "attachmentIDs":["\(file.uuidString)"],
                 "variants":[{"id":"a","label":"A","attachmentID":"\(variant.uuidString)"},{"id":"b","label":"B"}]}
                """
            return try JSONDecoder().decode(Review.self, from: Data(json.utf8))
        }
        XCTAssertEqual(try review("pending").namedAttachmentIDs, [file, variant])
        XCTAssertEqual(try review("accepted").namedAttachmentIDs, [])
    }
}
