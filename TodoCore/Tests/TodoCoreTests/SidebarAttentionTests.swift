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

/// Card 135EF4F8: the chat counts at the tabs, like the PWA (`forYouTotal`, `tab-chat-new`).
final class AttentionChatCountTests: XCTestCase {
    private func unread(total: Int, forYou: Int) throws -> ChatUnread {
        let entry = { (n: Int) in #"{"projectID":"\#(UUID())","projectName":"Gartenfest","key":"project","title":"Gartenfest","unread":2,"reason":"mention"}"# }
        let json = #"{"total":\#(total),"projects":[],"forYou":[\#((0..<forYou).map(entry).joined(separator: ","))]}"#
        return try APIClient.decoder.decode(ChatUnread.self, from: Data(json.utf8))
    }

    func testForYouAddsTheConversationsThatConcernThePerson() throws {
        let two = try unread(total: 5, forYou: 2)
        XCTAssertEqual(AttentionMark.forYou(attention: 3, blocking: 1, unread: two), AttentionMark(count: 5, blocking: 1))
        XCTAssertEqual(AttentionMark.forYou(attention: 0, blocking: 0, unread: two), AttentionMark(count: 2), "conversations alone, never blocking")
        XCTAssertEqual(AttentionMark.forYou(attention: 3, blocking: 9, unread: nil), AttentionMark(count: 3, blocking: 3))
    }

    func testProjectsTabCountsAllNewMessages() throws {
        XCTAssertEqual(try unread(total: 5, forYou: 2).tabBadge, "5")
        XCTAssertEqual(try unread(total: 120, forYou: 0).tabBadge, "99+")
        XCTAssertNil(try unread(total: 0, forYou: 0).tabBadge)
    }
}

/// Acceptance round 1: phone tab badge follows the row rule; the quiet colour is readable (WCAG 1.4.3).
final class AttentionStyleTests: XCTestCase {
    func testTabBadgeShowsTheTotalAndWarnsWhileSomethingBlocks() {
        XCTAssertEqual(AttentionMark(count: 5, blocking: 1).tabBadge, "⚠︎ 5", "all that waits, like the PWA's tab")
        XCTAssertEqual(AttentionMark(count: 4).tabBadge, "4")
        XCTAssertEqual(AttentionMark(count: 12, blocking: 1).tabBadge, "⚠︎ 9+")
        XCTAssertEqual(AttentionMark(count: 12).tabBadge, "9+")
        XCTAssertNil(AttentionMark().tabBadge)
    }

    func testQuietColourContrast() {
        let p = AttentionPalette.self
        for (text, grounds) in [(p.quietLight, p.lightGrounds), (p.quietLightHighContrast, p.lightGrounds),
                                (p.quietDark, p.darkGrounds), (p.quietDarkHighContrast, p.darkGrounds)] {
            for ground in grounds {
                let ratio = p.contrast(text, ground)
                print(String(format: "contrast %06X on %06X = %.2f", text, ground, ratio))
                XCTAssertGreaterThanOrEqual(ratio, 4.5)
            }
        }
        XCTAssertGreaterThanOrEqual(p.contrast(0xFFFFFF, p.quietFill), 4.5, "white on the quiet tab badge")
        XCTAssertGreaterThanOrEqual(p.contrast(0xFFFFFF, p.blockingFill), 4.5)
    }
}

/// Acceptance round 2: the selected sidebar row has its own neutral ground, so red stays reserved for what blocks and
/// the name and both marks keep 4.5:1 on it.
final class SidebarSelectionStyleTests: XCTestCase {
    func testSelectedRowIsNeutralAndReadable() {
        let p = AttentionPalette.self
        for (ground, name, quiets) in [(p.selectedLight, UInt32(0x000000), [p.quietLight, p.quietLightHighContrast]),
                                       (p.selectedDark, UInt32(0xFFFFFF), [p.quietDark, p.quietDarkHighContrast])] {
            let channels = [16, 8, 0].map { Int((ground >> UInt32($0)) & 0xFF) }
            XCTAssertLessThanOrEqual(channels.max()! - channels.min()!, 12, "neutral, not the accent colour")
            // The grey task count (`TextSecondary` of the asset catalog) sits on the selected row too.
            let count: UInt32 = name == 0 ? 0x666669 : 0xA8A8AB
            for text in [name, count] + quiets {
                let ratio = p.contrast(text, ground)
                print(String(format: "contrast %06X on selected %06X = %.2f", text, ground, ratio))
                XCTAssertGreaterThanOrEqual(ratio, 4.5)
            }
            print(String(format: "contrast blocking %06X on selected %06X = %.2f", p.blockingFill, ground, p.contrast(p.blockingFill, ground)))
        }
    }
}
