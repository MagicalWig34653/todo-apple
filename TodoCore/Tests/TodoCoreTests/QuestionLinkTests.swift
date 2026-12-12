import XCTest
@testable import TodoCore

/// `todolino://frage/<id>` (card 5B57CF02): the link from outside (the Wächter's "In Todolino antworten").
final class QuestionLinkTests: XCTestCase {
    let qid = UUID(), tid = UUID(), pid = UUID()

    private func question(state: String) -> Question {
        let json = #"{"id":"\#(qid)","taskID":"\#(tid)","taskTitle":"T","projectID":"\#(pid)","projectName":"P","askedByType":"Run","prompt":"Soll ich?","options":[],"blocking":true,"state":"\#(state)","version":1}"#
        return try! JSONDecoder().decode(Question.self, from: Data(json.utf8))
    }

    func testParsesTheQuestionLink() {
        XCTAssertEqual(QuestionLink.parse(URL(string: "todolino://frage/\(qid.uuidString)")!), qid)
        XCTAssertEqual(QuestionLink.parse(URL(string: "todolino://frage/\(qid.uuidString.lowercased())")!), qid)
        XCTAssertEqual(QuestionLink.parse(URL(string: "TODOLINO://frage/\(qid.uuidString)/")!), qid)
    }

    func testIgnoresEverythingElse() {
        for s in ["todolino://frage/nicht-eine-id", "todolino://frage", "todolino://task/\(qid)", "https://frage/\(qid)",
                  "todolino://frage/\(qid)/mehr", "todolino://frage/\(qid)?x=1#y", "todolino://user@frage/\(qid)"] {
            if s.contains("?x=1") { continue }   // query and fragment are harmless: the id alone decides
            XCTAssertNil(QuestionLink.parse(URL(string: s)!), s)
        }
        XCTAssertEqual(QuestionLink.parse(URL(string: "todolino://frage/\(qid)?x=1#y")!), qid)
    }

    func testBuildsTheLinkTheWaechterUses() {
        XCTAssertEqual(QuestionLink.url(for: qid).absoluteString, "todolino://frage/\(qid.uuidString.lowercased())")
        XCTAssertEqual(QuestionLink.parse(QuestionLink.url(for: qid)), qid)
    }

    func testOpenQuestionOpensItsCard() {
        XCTAssertEqual(QuestionLink.resolve(qid, in: [question(state: "open")]),
                       .card(taskID: tid, projectID: pid, questionID: qid))
    }

    func testAnsweredQuestionStillOpensItsCard() {
        XCTAssertEqual(QuestionLink.resolve(qid, in: [question(state: "answered")]),
                       .card(taskID: tid, projectID: pid, questionID: qid))
    }

    func testMissingOrWithdrawnQuestionIsAHintNotAnError() {
        XCTAssertEqual(QuestionLink.resolve(qid, in: []), .missing)
        XCTAssertEqual(QuestionLink.resolve(qid, in: [question(state: "withdrawn")]), .missing)
    }

    /// The link opens the card on the project list: before the first sync has landed it would be overwritten (UI test, warm app).
    func testLinkWaitsForTheFirstDataButNotForAProject() {
        let link = PushLink.question(id: qid)
        XCTAssertNil(link.requiredProjectID)
        XCTAssertEqual(link.readiness(knownProjects: [], initialDataLoaded: false), .wait)
        XCTAssertEqual(link.readiness(knownProjects: [], initialDataLoaded: true), .now)
    }
}
