import XCTest
@testable import TodoCore

/// Card BD823DC0: what VoiceOver says for messages that arrive in an open conversation (`announceNew` of the PWA).
final class ChatAnnouncementTests: XCTestCase {
    private let me = UUID(), bob = UUID()

    private func message(_ author: UUID, _ name: String?, agent: Bool = false) -> ChatMessage {
        ChatMessage(id: UUID(), authorID: author, authorName: name, isAgent: agent, agentName: agent ? "claude@mac" : nil,
                    body: "Hallo", createdAt: nil)
    }

    func testNewMessagesOfOthersAreAnnounced() {
        let old = message(bob, "Bob"), fresh = message(bob, "Bob")
        XCTAssertEqual(ChatWording.announceNew(known: [old], next: [old, fresh], me: me), "Neue Nachricht von Bob")
        XCTAssertEqual(ChatWording.announceNew(known: [], next: [old, fresh], me: me), "2 neue Nachrichten")
        XCTAssertEqual(ChatWording.announceNew(known: [], next: [message(bob, " ")], me: me), "Neue Nachricht von Jemand")
        // An agent writing for this account is not the person: it is announced.
        XCTAssertEqual(ChatWording.announceNew(known: [], next: [message(me, "Alice", agent: true)], me: me),
                       "Neue Nachricht von claude@mac (Agent)")
    }

    func testNothingNewOrOwnMessagesStaySilent() {
        let old = message(bob, "Bob")
        XCTAssertNil(ChatWording.announceNew(known: [old], next: [old], me: me))
        XCTAssertNil(ChatWording.announceNew(known: [old], next: [old, message(me, "Alice")], me: me))
        XCTAssertNil(ChatWording.announceNew(known: [old], next: [], me: me), "a deletion is not announced")
    }
}
