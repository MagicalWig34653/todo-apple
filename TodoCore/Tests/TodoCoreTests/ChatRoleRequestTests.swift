import XCTest
@testable import TodoCore

/// Abnahme f-f5d4c9d7, Nachforderung 2 und 3: „Rolle ‚Bearbeiten‘/‚Kommentieren‘ anfragen“ wie in der PWA (PR #117,
/// `chat.roleRequest.*`, Vertrag `chat/role-request`), und die Rückfrage einer Person mit Rolle „Lesen“ wartet nicht auf deren Entscheidung.
final class ChatRoleRequestTests: XCTestCase {
    private let project = "6F1D9B7A-1111-4222-8333-444455556666"

    private func thread(card: Bool, canWrite: Bool) -> ChatThread {
        ChatThread(key: card ? "task:\(project)" : ChatThread.projectKey, kind: card ? .card : .project, taskID: card ? UUID(uuidString: project) : nil,
                   title: "T", lastMessage: nil, unread: 0, openQuestions: 0, openQuestionForMe: false, canWrite: canWrite)
    }

    func testThreadsCarryTheOpenRoleRequest() throws {
        func decode(_ extra: String) throws -> ChatThreads {
            let json = #"{"projectID":"\#(project)","role":"read","canWriteProjectChat":false,"canWriteCards":false,"unreadTotal":0\#(extra),"threads":[]}"#
            return try APIClient.decoder.decode(ChatThreads.self, from: Data(json.utf8))
        }
        XCTAssertEqual(try decode(#","roleRequest":"edit""#).roleRequest, .edit)
        XCTAssertEqual(try decode(#","roleRequest":"comment""#).roleRequest, .comment)
        XCTAssertNil(try decode("").roleRequest, "no open request")
    }

    func testRoleRequestAnswerDecodes() throws {
        XCTAssertEqual(try APIClient.decoder.decode(ChatRoleRequest.self, from: Data(#"{"role":"edit"}"#.utf8)).role, .edit)
        XCTAssertNil(try APIClient.decoder.decode(ChatRoleRequest.self, from: Data("{}".utf8)).role)
    }

    /// The web app asks for "Bearbeiten" in the project chat and for "Kommentieren" at cards; where writing is allowed there is nothing to ask.
    func testRoleAsk() {
        XCTAssertEqual(ChatWording.roleAsk(thread(card: false, canWrite: false)), .edit)
        XCTAssertEqual(ChatWording.roleAsk(thread(card: true, canWrite: false)), .comment)
        XCTAssertNil(ChatWording.roleAsk(thread(card: false, canWrite: true)))
        XCTAssertNil(ChatWording.roleAsk(thread(card: true, canWrite: true)))
    }

    func testRoleAskWordsAreThoseOfTheWebApp() {
        XCTAssertEqual(ChatWording.roleAskLabel(.edit), "Rolle ‚Bearbeiten‘ anfragen")
        XCTAssertEqual(ChatWording.roleAskLabel(.comment), "Rolle ‚Kommentieren‘ anfragen")
        XCTAssertEqual(ChatWording.roleAsked(.comment), "Angefragt: Rolle ‚Kommentieren‘. Die Verwaltung des Projekts sieht deine Anfrage.")
        XCTAssertEqual(ChatWording.roleAsked(.edit), "Angefragt: Rolle ‚Bearbeiten‘. Die Verwaltung des Projekts sieht deine Anfrage.")
        XCTAssertEqual(ChatWording.roleAskFailed, "Die Anfrage konnte nicht gesendet werden.")
    }

    /// 409 `role_already_granted` (Vertrag `chat/role-request`) is no failure: the person has the role, the view reloads.
    func testRoleAlreadyGrantedIsNoFailureWording() {
        XCTAssertEqual(ChatWording.roleAlreadyGranted, "Diese Rolle hast du schon. Die Ansicht wird aktualisiert.")
        XCTAssertNotEqual(ChatWording.roleAlreadyGranted, ChatWording.roleAskFailed)
    }

    /// "wartet auf deine Entscheidung" only for someone who can decide.
    func testQuestionHeadWaitsForTheReaderOnlyWhenTheReaderMayAnswer() {
        XCTAssertTrue(ChatWording.questionIsForMe(addressedToMe: true, canAnswer: true))
        XCTAssertFalse(ChatWording.questionIsForMe(addressedToMe: true, canAnswer: false), "role Lesen: not their decision")
        XCTAssertFalse(ChatWording.questionIsForMe(addressedToMe: false, canAnswer: true))
    }
}
