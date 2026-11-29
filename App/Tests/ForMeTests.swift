import XCTest
import TodoCore
@testable import TodoApp

/// Answers every request with the handler's status and body; a status of 0 never answers (until cancelled).
final class ForMeProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, text) = Self.handler?(request) ?? (404, "{}")
        guard status != 0 else { return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// Card E9300901: "Für mich" and the push target, against the real `APIClient`; only the server is replaced.
@MainActor
final class ForMeTests: XCTestCase {
    private var app: AppModel!
    private let tid = UUID(), pid = UUID(), qid = UUID(), other = UUID()

    override func setUp() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ForMeProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://forme.invalid"
    }

    override func tearDown() async throws { ForMeProtocol.handler = nil }

    private func answer(_ status: Int, _ body: String) { ForMeProtocol.handler = { _ in (status, body) } }
    private var empty: String { #"{"generatedAt":"2026-11-29T00:00:00Z","tasks":[],"questions":[],"reviews":[],"truncated":false}"# }
    private var one: String {
        #"{"generatedAt":"2026-11-29T00:00:00Z","tasks":[],"questions":[{"id":"\#(qid)","taskID":"\#(tid)","projectID":"\#(pid)","askedByType":"Person","prompt":"Womit?","options":[],"blocking":false,"state":"open","version":1}],"reviews":[],"truncated":false}"#
    }
    private func need(_ id: String, question: UUID) throws -> FeedNeedsYou {
        try JSONDecoder().decode(FeedNeedsYou.self, from: Data(#"{"id":"\#(id)","kind":"question","projectID":"\#(pid)","projectName":"G","taskID":"\#(tid)","taskTitle":"B","taskVersion":1,"title":"Womit?","options":[],"blocking":false,"questionID":"\#(question)","actions":[]}"#.utf8))
    }

    func testLoadingThenContentThenEmpty() async throws {
        let model = ForMeModel()
        XCTAssertEqual(model.phase, .loading, "before the first answer")
        answer(200, one)
        await model.load(app)
        XCTAssertEqual(model.phase, .content)
        XCTAssertEqual(model.data?.questions.map(\.id), [qid])
        XCTAssertFalse(model.loading)
        answer(200, empty)
        await model.load(app)
        XCTAssertEqual(model.phase, .empty)
    }

    func testAFailureIsShownAndALaterOneKeepsWhatIsThere() async throws {
        let model = ForMeModel()
        answer(500, #"{"reason":"boom"}"#)
        await model.load(app)
        XCTAssertEqual(model.phase, .failed)
        answer(200, one)
        await model.load(app)
        XCTAssertEqual(model.phase, .content)
        answer(500, "{}")
        await model.load(app)
        XCTAssertEqual(model.phase, .content, "a failed refresh keeps the entries")
        XCTAssertTrue(model.failed)
    }

    /// Starts a load that the server does not answer and waits until the request is on its way.
    private func hangingLoad(_ model: ForMeModel) async -> Task<Void, Never> {
        let asked = expectation(description: "request on its way")
        asked.assertForOverFulfill = false
        ForMeProtocol.handler = { request in
            if request.url!.path.hasSuffix("/for-me") { asked.fulfill() }
            return (0, "")
        }
        let task = Task { await model.load(app) }
        await fulfillment(of: [asked], timeout: 10)
        return task
    }

    func testACancelledLoadEndsLoadingWithoutAFailureAndTheNextOneShowsTheContent() async throws {
        let model = ForMeModel()
        let task = await hangingLoad(model)
        XCTAssertTrue(model.loading)
        task.cancel()
        await task.value
        XCTAssertFalse(model.loading, "no hanging indicator")
        XCTAssertFalse(model.failed, "leaving the screen is no failure")
        XCTAssertEqual(model.phase, .loading, "nothing shown yet, the next appearance loads")
        XCTAssertNil(app.noticeKey)
        answer(200, one)
        await model.load(app)
        XCTAssertEqual(model.phase, .content)
        XCTAssertFalse(model.loading)
        // With entries on screen a cancelled refresh keeps them as they are.
        let refresh = await hangingLoad(model)
        refresh.cancel()
        await refresh.value
        XCTAssertFalse(model.loading)
        XCTAssertFalse(model.failed)
        XCTAssertEqual(model.phase, .content)
    }

    func testASecondLoadWithNothingNewEndsLoadingAndKeepsTheContent() async throws {
        let model = ForMeModel()
        answer(200, one)
        await model.load(app)
        let shown = model.data
        let body = one
        let gate = DispatchSemaphore(value: 0)
        let asked = expectation(description: "second request")
        asked.assertForOverFulfill = false
        ForMeProtocol.handler = { _ in asked.fulfill(); _ = gate.wait(timeout: .now() + 10); return (200, body) }
        let task = Task { await model.load(app) }
        await fulfillment(of: [asked], timeout: 10)
        XCTAssertTrue(model.loading)
        XCTAssertEqual(model.phase, .content, "the entries stay while loading")
        gate.signal()
        await task.value
        XCTAssertFalse(model.loading)
        XCTAssertFalse(model.failed)
        XCTAssertEqual(model.phase, .content)
        XCTAssertEqual(model.data?.questions.map(\.id), shown?.questions.map(\.id))
    }

    func testTheStaleHintGoesAwayWithTheNextSuccess() async throws {
        let model = ForMeModel()
        answer(200, one)
        await model.load(app)
        answer(500, "{}")
        await model.load(app)
        XCTAssertTrue(model.failed, "entries are shown as not refreshed")
        XCTAssertEqual(model.phase, .content)
        answer(200, one)
        await model.load(app)
        XCTAssertFalse(model.failed)
        XCTAssertFalse(model.loading)
        XCTAssertEqual(model.phase, .content)
    }

    /// The spinner of an answer or decision ends also when the server refuses it.
    func testNothingStaysBusyAfterAnAnswerOrDecisionSucceedsOrFails() async throws {
        let model = ForMeModel()
        answer(200, one)
        await model.load(app)
        let question = try XCTUnwrap(model.data?.questions.first)
        let reviewJSON = #"{"id":"\#(other)","taskID":"\#(tid)","projectID":"\#(pid)","requestedByType":"Person","summary":"Fertig","state":"pending","version":1}"#
        let review = try JSONDecoder().decode(Review.self, from: Data(reviewJSON.utf8))
        let answered = String(try XCTUnwrap(String(data: JSONEncoder().encode(question), encoding: .utf8)))
        let decided = reviewJSON.replacingOccurrences(of: "pending", with: "accepted")
        let body = one
        for status in [500, 200] {
            let sent = expectation(description: "write \(status)")
            sent.expectedFulfillmentCount = 2
            sent.assertForOverFulfill = false
            ForMeProtocol.handler = { request in
                guard request.httpMethod != "GET" else { return (200, body) }
                sent.fulfill()
                guard status == 200 else { return (status, "{}") }
                return (200, request.url!.path.contains("question") ? answered : decided)
            }
            app.noticeKey = nil
            await model.answer(question, with: "Ja", app)
            XCTAssertTrue(model.busy.isEmpty, "answer \(status)")
            if status == 500 { XCTAssertNotNil(app.noticeKey, "refused answer is told") }
            app.noticeKey = nil
            await model.decide(review, .accept, note: nil, app)
            XCTAssertTrue(model.busy.isEmpty, "decision \(status)")
            if status == 500 { XCTAssertNotNil(app.noticeKey, "refused decision is told") }
            await fulfillment(of: [sent], timeout: 5)
            XCTAssertFalse(model.loading)
        }
    }

    func testAnOlderServerHidesTheSection() async throws {
        let model = ForMeModel()
        answer(404, "{}")
        await model.load(app)
        XCTAssertEqual(model.phase, .hidden)
    }

    func testWhatIsListedForMeIsNotRepeatedBelow() async throws {
        let model = ForMeModel()
        answer(200, one)
        await model.load(app)
        let needs = [try need("a", question: qid), try need("b", question: other)]
        XCTAssertEqual(model.remaining(needs).map(\.id), ["b"])
    }

    func testAPushOpensTheCardWithItsQuestion() throws {
        app.projects = [Project(id: pid, parentID: nil, name: "Garten", version: 1)]
        app.open(.card(taskID: tid, projectID: pid, focus: .question(qid)))
        XCTAssertEqual(app.path.map(\.id), [tid])
        XCTAssertEqual(app.selection, .project(pid))
        XCTAssertEqual(app.cardFocus, AppModel.CardFocusRequest(taskID: tid, focus: .question(qid)))
    }
}
