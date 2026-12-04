import XCTest
@testable import TodoCore

/// Card 652BCAD4: sidebar marks from `summary.concerningByProject` (command-center 1.13.0), same rules as the PWA.
final class SidebarAttentionTests: XCTestCase {
    private let a = UUID(), b = UUID(), c = UUID()

    private func summary(_ entries: String?) throws -> CommandSummary {
        let list = entries.map { ",\"concerningByProject\":[\($0)]" } ?? ""
        let json = "{\"running\":0,\"question\":0,\"review\":0,\"ready\":0,\"blocked\":0,\"done\":0,\"backlog\":0,\"openQuestions\":0,\"pendingReviews\":0,\"features\":0,\"activeAgents\":0\(list)}"
        return try JSONDecoder().decode(CommandSummary.self, from: Data(json.utf8))
    }
    private func entry(_ id: UUID, q: Int, r: Int, blocking: Int) -> String {
        "{\"projectID\":\"\(id)\",\"questions\":\(q),\"reviews\":\(r),\"blocking\":\(blocking)}"
    }

    func testCountsOpenAndBlockingPerProject() throws {
        let s = try summary([entry(a, q: 3, r: 1, blocking: 2), entry(b, q: 0, r: 0, blocking: 0)].joined(separator: ","))
        XCTAssertEqual(s.attentionByProject, [a: AttentionMark(count: 4, blocking: 2, reviews: 1)])
    }

    func testSumsSeveralProjectsAndWholeAccount() throws {
        let s = try summary([entry(a, q: 1, r: 0, blocking: 1), entry(b, q: 2, r: 3, blocking: 0)].joined(separator: ","))
        XCTAssertEqual(AttentionMark.sum([a, b, c], in: s.attentionByProject), AttentionMark(count: 6, blocking: 1, reviews: 3))
        XCTAssertEqual(AttentionMark.sum([c], in: s.attentionByProject), AttentionMark())
    }

    func testBlockingNeverExceedsCount() throws {
        XCTAssertEqual(try summary(entry(a, q: 1, r: 0, blocking: 5)).attentionByProject[a]?.blocking, 1)
    }

    func testOpenPartAndKind() {
        XCTAssertEqual(AttentionMark(count: 3, blocking: 1, reviews: 0).open, 2)
        XCTAssertEqual(AttentionMark(count: 3, blocking: 1, reviews: 0).openKind, .question)
        XCTAssertEqual(AttentionMark(count: 3, blocking: 1, reviews: 2).openKind, .review)
        XCTAssertEqual(AttentionMark(count: 3, blocking: 1, reviews: 1).openKind, .mixed)
        XCTAssertEqual(AttentionMark.capped(10, max: 9), "9+")
        XCTAssertEqual(AttentionMark.capped(9, max: 9), "9")
    }

    func testOlderServerHasNoMarks() throws {
        XCTAssertEqual(try summary(nil).attentionByProject, [:])
    }
}
