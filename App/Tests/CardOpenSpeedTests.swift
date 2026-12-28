import XCTest
@testable import TodoApp
@testable import TodoCore

/// Answers every GET by path after `delay` seconds; other paths get a 404 then, paths in `open` stay open forever.
private final class SlowProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answers: [String: Data] = [:]
    nonisolated(unsafe) static var delay: TimeInterval = 0
    nonisolated(unsafe) static var open: (String) -> Bool = { _ in false }
    nonisolated(unsafe) private static var paths: [String] = []
    private static let lock = NSLock()
    static var requested: [String] { lock.withLock { paths } }
    static func reset() { lock.withLock { paths = [] }; answers = [:]; delay = 0; open = { _ in false } }

    private let stopped = NSLock()
    private var isStopped = false

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.withLock { Self.paths.append(url.path) }
        let data = Self.answers[url.path]
        guard !Self.open(url.path),
              let response = HTTPURLResponse(url: url, statusCode: data == nil ? 404 : 200, httpVersion: nil, headerFields: nil) else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.delay) { [self] in
            guard !stopped.withLock({ isStopped }) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data ?? Data("{}".utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { stopped.withLock { isStopped = true } }
}

/// Card C7C51871: a tapped question or review push must not wait for attachments, chat or activity, and the card is read
/// once, however many places ask while it opens. All with 2 s of artificial delay per request.
@MainActor
final class CardOpenSpeedTests: XCTestCase {
    private var app: AppModel!
    private let task = TodoTask(id: UUID(), projectID: UUID(), title: "Card", description: "")
    private var contextPath: String { "/v1/tasks/\(task.id.uuidString.lowercased())/context" }

    override func setUp() async throws {
        SlowProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SlowProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://slow.invalid"
        app.cache = ResponseCache(directory: nil)
        app.phase = .signedIn
        try answerFastPaths()
    }

    override func tearDown() async throws { SlowProtocol.reset() }

    /// The card's agent work and its planning.
    private func answerFastPaths() throws {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let question = "\(UUID().uuidString)"
        let taskJSON = String(data: try encoder.encode(task), encoding: .utf8)!
        SlowProtocol.answers[contextPath] = Data("""
        {"task":\(taskJSON),"projectID":"\(task.projectID.uuidString)",
         "workflow":{"taskID":"\(task.id.uuidString)","kind":"task","isFeature":false},
         "progress":{"percent":0,"source":"none","subtasksDone":0,"subtasksTotal":0,"criteriaDone":0,"criteriaTotal":0},
         "progressNotes":[],"criteria":[],"subtasks":[],"comments":[],"builds":[],
         "questions":[{"id":"\(question)","taskID":"\(task.id.uuidString)","askedByType":"Integration","prompt":"Which one?",
                       "options":["A","B"],"blocking":false,"state":"open","version":1}]}
        """.utf8)
        SlowProtocol.answers["/v1/planning/tasks/\(task.id.uuidString)"] = try encoder.encode(PlanningTask(task: task, position: 0, planning: PlanningData()))
    }

    /// Seconds until `done`, or at most six.
    private func seconds(since start: Date, until done: () -> Bool) async throws -> TimeInterval {
        while !done(), Date().timeIntervalSince(start) < 6 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(done())
        return Date().timeIntervalSince(start)
    }

    /// The question is what a notification was tapped for: nothing but its own read stands before it.
    func testTheQuestionIsThereWhileEverythingElseIsStillOnTheWay() async throws {
        SlowProtocol.delay = 2
        let context = contextPath
        SlowProtocol.open = { $0 != context }
        let model = TaskDetailModel(task: task)
        let loading = Task { await model.load(app) }
        defer { loading.cancel() }
        let waited = try await seconds(since: Date()) { model.contextFresh }
        XCTAssertEqual(model.context?.questions.first?.prompt, "Which one?")
        XCTAssertLessThan(waited, 3, "one round trip of 2 s, nothing on top")
    }

    func testTheCardStandsWithoutAttachments() async throws {
        SlowProtocol.delay = 2
        SlowProtocol.open = { $0.hasSuffix("/attachments") }
        let model = TaskDetailModel(task: task)
        let loading = Task { await model.load(app) }
        defer { loading.cancel() }
        let waited = try await seconds(since: Date()) { model.ready }
        XCTAssertFalse(model.filesKnown)
        XCTAssertLessThan(waited, 3)
    }

    func testOpeningReadsTheCardOnce() async throws {
        SlowProtocol.delay = 2
        let model = TaskDetailModel(task: task)
        let loading = Task { await model.load(app) }
        defer { loading.cancel() }
        let answered = await model.openContext(app)  // what the push focus asks while the card loads
        XCTAssertTrue(answered)
        let start = Date()
        while !model.ready, Date().timeIntervalSince(start) < 6 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(SlowProtocol.requested.filter { $0 == contextPath }.count, 1)
    }

    /// The tap switches to the project list, whose row for this card would fetch it ahead a second time.
    func testTheRowOfTheOpenCardDoesNotReadItAgain() async throws {
        app.path = [task]
        await app.prefetch(task.id)
        XCTAssertEqual(SlowProtocol.requested.filter { $0 == contextPath }, [])
    }

    /// Card open or app in the background, question already on the device: readable at once, however slow the server is.
    func testAQuestionKnownOnTheDeviceIsReadableAtOnce() async throws {
        let first = TaskDetailModel(task: task)
        await first.openContext(app)  // fills the cache of the account
        SlowProtocol.delay = 2
        let model = TaskDetailModel(task: task)
        let start = Date()
        let loading = Task { await model.load(app) }
        defer { loading.cancel() }
        let waited = try await seconds(since: start) { model.context != nil }
        XCTAssertLessThan(waited, 0.3)
    }

    /// A question of a project this device does not know yet: the card opens with the tap, no full sync in between.
    func testAQuestionOfAnUnknownProjectOpensAtOnce() async throws {
        SlowProtocol.delay = 2
        let start = Date()
        PushCoordinator.shared.model = app
        defer { PushCoordinator.shared.model = nil; PushCoordinator.shared.pendingLink = nil }
        PushCoordinator.shared.pendingNotice = PushNotice(title: "Rückfrage: Card", text: "Which one?")
        PushCoordinator.shared.open(.card(taskID: task.id, projectID: task.projectID, focus: .question(nil)))
        XCTAssertEqual(app.path.map(\.id), [task.id])
        XCTAssertEqual(app.cardFocus?.notice?.text, "Which one?", "what the notification said stands before the server answers")
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.3)
    }
}
