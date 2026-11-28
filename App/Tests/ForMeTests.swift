import XCTest
import TodoCore
@testable import TodoApp

/// Answers every request with the handler's status and body.
final class ForMeProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, text) = Self.handler?(request) ?? (404, "{}")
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
