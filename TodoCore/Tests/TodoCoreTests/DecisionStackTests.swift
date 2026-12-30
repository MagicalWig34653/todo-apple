import XCTest
@testable import TodoCore

/// Card 8D7100AF: the decision stack (contract decision-stack.yaml). The order, "Später", "Rückgängig" and what
/// "Ja"/"Nein" mean are the same rules as in the web app.
final class DecisionStackTests: XCTestCase {
    private func ref(_ id: String, _ minute: Int?) -> DecisionStackRef {
        DecisionStackRef(id: id, createdAt: minute.map { Date(timeIntervalSince1970: Double($0) * 60) })
    }

    func testNewestIsOnTopAndEntriesWithoutTimeAreLast() {
        let state = DecisionStackState()
        XCTAssertEqual(state.order(of: [ref("old", 1), ref("new", 30), ref("mid", 10)]), ["new", "mid", "old"])
        // Equal times (the wire has whole seconds only) keep the server's order, as in the web app.
        XCTAssertEqual(state.order(of: [ref("a", 1), ref("b", 1), ref("z", nil)]), ["a", "b", "z"])
        XCTAssertEqual(state.order(of: [ref("b", 1), ref("a", 1)]), ["b", "a"])
    }

    func testLaterPutsTheCardBehindInTheOrderItWasPostponed() {
        let all = [ref("old", 1), ref("new", 30), ref("mid", 10)]
        var state = DecisionStackState()
        state.postpone("new")
        XCTAssertEqual(state.order(of: all), ["mid", "old", "new"])
        state.postpone("mid")
        XCTAssertEqual(state.order(of: all), ["old", "new", "mid"])
    }

    func testTakingBackBringsThePostponedCardToTheFront() {
        let all = [ref("old", 1), ref("new", 30), ref("mid", 10)]
        var state = DecisionStackState()
        state.postpone("mid")
        state.postpone("new")
        XCTAssertEqual(state.takeBack(), .later("new"))
        XCTAssertEqual(state.order(of: all), ["new", "old", "mid"])
        XCTAssertEqual(state.takeBack(), .later("mid"))
        XCTAssertEqual(state.order(of: all), ["mid", "new", "old"])
        XCTAssertNil(state.takeBack())
    }

    func testAHeldDecisionLeavesThePileAndComesBackToTheFront() {
        let all = [ref("old", 1), ref("new", 30)]
        var state = DecisionStackState()
        state.hold("old", review: nil)
        XCTAssertEqual(state.order(of: all), ["new"])
        XCTAssertEqual(state.takeBack(), .held("old"))
        XCTAssertEqual(state.order(of: all), ["old", "new"])
    }

    func testOnlyASentReviewCanStillBeTakenBack() {
        let task = UUID()
        var state = DecisionStackState()
        state.hold("question:1", review: nil)
        state.hold("review:2", review: task)
        state.beginSend("question:1")
        state.beginSend("review:2")
        XCTAssertFalse(state.canTakeBack, "nothing to take back while the request is on its way")
        state.didSend("question:1")
        state.didSend("review:2")
        XCTAssertEqual(state.takeBack(), .sent("review:2", task: task))
        XCTAssertEqual(state.order(of: [ref("question:1", 1), ref("review:2", 2)]), [], "stays gone until the server undid it")
        state.revive("review:2")
        XCTAssertEqual(state.order(of: [ref("question:1", 1), ref("review:2", 2)]), ["review:2"])
        XCTAssertNil(state.takeBack(), "a sent answer cannot be taken back")
    }

    func testAFailedSendBringsTheCardBackOnTop() {
        var state = DecisionStackState()
        state.hold("old", review: nil)
        state.didFail("old")
        XCTAssertEqual(state.order(of: [ref("old", 1), ref("new", 30)]), ["old", "new"])
        XCTAssertFalse(state.canTakeBack)
    }

    func testYesAndNoExistForAPlainReviewAndForAJaNeinQuestionOnly() {
        func pair(_ kind: DecisionKind, _ options: [String] = [], tapOnly: Bool = false, variants: Bool = false) -> DecisionYesNo? {
            DecisionYesNo(kind: kind, options: options, tapOnly: tapOnly, hasVariants: variants)
        }
        XCTAssertEqual(pair(.review), DecisionYesNo(yes: "accept", no: "request_changes"))
        XCTAssertNotNil(pair(.question, [" Ja", "nein, lieber nicht"]), "leading space, as in the web app")
        XCTAssertNil(pair(.question, ["Ja2", "Nein"]), "a digit continues the word")
        XCTAssertEqual(pair(.question, ["Ja, gleich", "Nein"]), DecisionYesNo(yes: "Ja, gleich", no: "Nein"))
        for options in [["Blau", "Grün"], ["Ja", "Nein", "Später"], [], ["Nein", "Ja"], ["Januar", "Nie"]] {
            XCTAssertNil(pair(.question, options), "\(options)")
        }
        XCTAssertNil(pair(.review, variants: true))
        XCTAssertNil(pair(.plan))
        XCTAssertNil(pair(.review, tapOnly: true))
        XCTAssertNil(pair(.question, ["Ja", "Nein"], tapOnly: true))
    }

    func testSwipeRightYesLeftNoDownLater() {
        XCTAssertEqual(DecisionSwipe(x: 120, y: 5), .yes)
        XCTAssertEqual(DecisionSwipe(x: -120, y: 5), .no)
        XCTAssertEqual(DecisionSwipe(x: 10, y: 120), .later)
        XCTAssertNil(DecisionSwipe(x: 10, y: -120))
        XCTAssertNil(DecisionSwipe(x: 40, y: 10))
    }

    func testDecodesTheStackOfTheContract() async throws {
        let store = InMemoryTokenStore()
        try store.save("tok")
        MockURLProtocol.seen = []
        let task = UUID(), project = UUID(), question = UUID(), attachment = UUID()
        MockURLProtocol.handler = { _ in (200, Data(#"""
        {"generatedAt":"2026-12-26T10:00:00Z","total":2,"items":[
          {"id":"question:\#(question)","kind":"question","projectID":"\#(project)","projectName":"Verein","taskID":"\#(task)","taskTitle":"Saal",
           "title":"Saal reservieren?","options":["Ja","Nein"],"blocking":true,"questionID":"\#(question)",
           "images":[{"attachmentID":"\#(attachment)","filename":"a.png","mediaType":"image/png","previewURL":"/p"}],
           "actor":{"type":"Integration","id":"\#(UUID())","name":"Claude"},"createdAt":"2026-12-26T09:00:00Z",
           "waitingAgents":1,"tapOnly":false,"concernsMe":true,"recommendation":"Ja"},
          {"id":"something:1","kind":"later-kind"}
        ]}
        """#.utf8)) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
        let page = try await client.decisionStack(projectID: project)
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/decision-stack")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.query, "projectID=\(project.uuidString.lowercased())")
        XCTAssertEqual(page.total, 2)
        XCTAssertEqual(page.items.map(\.kind), [.question], "a kind this app does not know is left out, not a failed load")
        XCTAssertEqual(page.items.first?.waitingAgents, 1)
        XCTAssertEqual(page.items.first?.images.first?.attachmentID, attachment)
        XCTAssertNil(page.items.first?.variants.first)
    }
}
