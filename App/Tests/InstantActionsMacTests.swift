import XCTest
import TodoCore
@testable import TodoApp

/// A server that takes 2 s for every answer; `refuse` answers 403 after that time.
final class SlowAppProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var refuse = false
    nonisolated(unsafe) static var bodies: [String: String] = [:]
    static let delay: TimeInterval = 2

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url!.path, method = request.httpMethod ?? "GET"
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.delay) { [self] in
            let writes = method != "GET"
            let status = writes && Self.refuse ? 403 : 200
            let body = status == 403 ? #"{"error":true,"reason":"forbidden"}"#
                : Self.bodies.first { "\(method) \(path)".hasSuffix($0.key) }?.value ?? (writes ? "{}" : "[]")
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

/// Card 4C2C3685: no button waits for the server. Every action shows its result within 100 ms although the server needs 2 s;
/// a refusal takes back only that entry and names it. The real models run against the real `APIClient` and `URLSession`.
@MainActor
final class InstantActionsMacTests: XCTestCase {
    private var app: AppModel!
    private let project = UUID(), card = UUID(), sub = UUID(), other = UUID(), criterion = UUID(), second = UUID(), person = UUID()

    override func setUp() async throws {
        SlowAppProtocol.refuse = false
        SlowAppProtocol.bodies = [:]
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SlowAppProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://slow.invalid"
    }

    private func task(_ id: UUID, _ title: String, status: String = "open", version: Int = 1) -> TodoTask {
        TodoTask(id: id, projectID: project, title: title, status: status, version: version)
    }

    private func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    private func detail() -> TaskDetailModel {
        let model = TaskDetailModel(task: task(card, "Karte"))
        model.subtasks = [task(sub, "Zelt packen"), task(other, "Kocher prüfen")]
        model.criteria = [TaskCriterion(id: criterion, taskID: card, text: "Beleg liegt bei", completed: false, version: 1),
                          TaskCriterion(id: second, taskID: card, text: "Foto liegt bei", completed: false, version: 1)]
        app.tasks = [model.task] + model.subtasks
        return model
    }

    /// Starts the action and returns once 100 ms have passed: far less than the server needs.
    private func tap(_ action: @escaping @MainActor () async -> Void) async throws -> Task<Void, Never> {
        let running = Task { await action() }
        try await Task.sleep(for: .milliseconds(100))
        return running
    }

    private func assertRefusal(_ entry: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.noticeKey, "error.forbidden", "the reason", file: file, line: line)
        XCTAssertTrue(app.noticeSubject?.contains(entry) == true, "names the entry: \(app.noticeSubject ?? "nil")", file: file, line: line)
    }

    func testSubtaskTickShowsAtOnce() async throws {
        let model = detail()
        SlowAppProtocol.bodies["PATCH /v1/tasks/\(sub.uuidString)"] = try json(task(sub, "Zelt packen", status: "done", version: 2))
        let running = try await tap { await model.toggleSubtask(model.subtasks[0], self.app) }
        XCTAssertEqual(model.subtasks.map(\.status), ["done", "open"])
        await running.value
        XCTAssertEqual(model.subtasks.map(\.status), ["done", "open"])
    }

    func testRefusedSubtaskTickTakesBackOnlyThatEntry() async throws {
        let model = detail()
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.toggleSubtask(model.subtasks[0], self.app) }
        // Something typed meanwhile on another entry stays.
        model.subtasks[1] = task(other, "Kocher prüfen", status: "done")
        await running.value
        XCTAssertEqual(model.subtasks.map(\.status), ["open", "done"])
        assertRefusal("Zelt packen")
    }

    func testNewSubtaskShowsAtOnceAndLeavesAlone() async throws {
        let model = detail()
        SlowAppProtocol.refuse = true
        var kept: Bool?
        let running = try await tap { kept = await model.addSubtask("Pfand mitnehmen", self.app) }
        XCTAssertEqual(model.subtasks.map(\.title), ["Zelt packen", "Kocher prüfen", "Pfand mitnehmen"])
        await running.value
        XCTAssertEqual(model.subtasks.map(\.title), ["Zelt packen", "Kocher prüfen"])
        XCTAssertEqual(kept, false, "the view puts the text back")
        assertRefusal("Pfand mitnehmen")
    }

    func testCriterionTickShowsAtOnce() async throws {
        let model = detail()
        SlowAppProtocol.bodies["PATCH /v1/tasks/\(card.uuidString)/acceptance-criteria/\(criterion.uuidString)"] =
            try json(TaskCriterion(id: criterion, taskID: card, text: "Beleg liegt bei", completed: true, version: 2))
        let running = try await tap { await model.updateCriterion(model.criteria[0], completed: true, self.app) }
        XCTAssertEqual(model.criteria.map(\.completed), [true, false])
        await running.value
        XCTAssertEqual(model.criteria.map(\.completed), [true, false])
        XCTAssertNil(app.noticeKey)
    }

    func testRefusedCriterionTickTakesBackOnlyThatEntry() async throws {
        let model = detail()
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.updateCriterion(model.criteria[0], completed: true, self.app) }
        XCTAssertEqual(model.criteria.map(\.completed), [true, false])
        await running.value
        XCTAssertEqual(model.criteria.map(\.completed), [false, false])
        assertRefusal("Beleg liegt bei")
    }

    func testNewCriterionShowsAtOnce() async throws {
        let model = detail()
        SlowAppProtocol.refuse = true
        var kept: Bool?
        let running = try await tap { kept = await model.addCriterion("Kassenzettel", self.app) }
        XCTAssertEqual(model.criteria.map(\.text), ["Beleg liegt bei", "Foto liegt bei", "Kassenzettel"])
        await running.value
        XCTAssertEqual(model.criteria.map(\.text), ["Beleg liegt bei", "Foto liegt bei"])
        XCTAssertEqual(kept, false)
        assertRefusal("Kassenzettel")
    }

    func testStatusShowsAtOnce() async throws {
        let model = detail()
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.setStatus(.done, self.app) }
        XCTAssertEqual(model.task.status, "done")
        await running.value
        XCTAssertEqual(model.task.status, "open")
        assertRefusal("Karte")
    }

    func testAssigneeShowsAtOnce() async throws {
        let model = detail()
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.assign(to: self.person, title: "Karte", description: "", self.app) }
        XCTAssertEqual(model.responsible(in: app).id, person)
        XCTAssertEqual(app.tasks.first { $0.id == card }?.assigneeID, person, "the list behind the card shows it too")
        await running.value
        XCTAssertNil(model.responsible(in: app).id)
        XCTAssertNil(app.tasks.first { $0.id == card }?.assigneeID)
        assertRefusal("Karte")
    }

    func testHandoverShowsAtOnce() async throws {
        let question = UUID()
        SlowAppProtocol.refuse = true
        let running = try await tap { await self.app.handOver(.question, id: question, to: self.person, named: "Welches Zelt?") }
        XCTAssertEqual(app.handedOver[question], .some(person))
        await running.value
        XCTAssertNil(app.handedOver[question])
        assertRefusal("Welches Zelt?")
    }

    func testCommentLeavesTheFieldAtOnce() async throws {
        let model = ConversationModel(taskID: card, thread: .task)
        model.loaded = true
        model.draft = "Ich bringe Brot mit"
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.send(self.app) }
        XCTAssertEqual(model.draft, "", "the field is free for the next one")
        XCTAssertEqual(model.outgoing.map(\.body), ["Ich bringe Brot mit"])
        await running.value
        XCTAssertEqual(model.outgoing, [])
        XCTAssertEqual(model.draft, "Ich bringe Brot mit", "typed text is never lost")
        assertRefusal("Ich bringe Brot mit")
    }

    /// Text typed while a refused message was on its way stays, the refused one stands above it.
    func testRefusedCommentKeepsTheTextTypedMeanwhile() async throws {
        let model = ConversationModel(taskID: card, thread: .task)
        model.loaded = true
        model.draft = "erste"
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.send(self.app) }
        model.draft = "zweite"
        await running.value
        XCTAssertEqual(model.draft, "erste\nzweite")
    }

    func testAnswerInTheCardIsGoneAtOnce() async throws {
        let model = detail()
        let question = try JSONDecoder().decode(Question.self, from: Data(#"{"id":"\#(UUID())","taskID":"\#(card)","askedByType":"Run","askedByLabel":"Claude","prompt":"Welches Zelt?","options":["Blau"],"blocking":false,"state":"open","version":1}"#.utf8))
        SlowAppProtocol.refuse = true
        let running = try await tap { await model.answer(question, with: "Blau", self.app) }
        XCTAssertTrue(app.isSettled(question.id))
        await running.value
        XCTAssertFalse(app.isSettled(question.id), "back after the refusal")
    }
}
