import XCTest
@testable import TodoApp
@testable import TodoCore

/// Answers GET requests from `answers` (by path) and records every path; a path without an answer stays open.
final class RememberingProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answers: [String: Data] = [:]
    nonisolated(unsafe) private static var paths: [String] = []
    private static let lock = NSLock()
    static var requested: [String] { lock.withLock { paths } }
    static func reset() { lock.withLock { paths = [] }; answers = [:] }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.withLock { Self.paths.append(url.path) }
        guard let data = Self.answers[url.path],
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// Card C5E985D4: after a restart the counters stand with their final value in the first frame, and the pictures of a
/// card arrive from the top.
@MainActor
final class ColdStartTests: XCTestCase {
    private var app: AppModel!

    override func setUp() async throws {
        RememberingProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RememberingProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://cold.invalid"
        app.cache = ResponseCache(directory: nil)
        app.phase = .signedIn
    }

    override func tearDown() async throws { RememberingProtocol.reset() }

    func testOverdueCountIsThereBeforeTheFirstScreen() async throws {
        let task = TodoTask(id: UUID(), projectID: UUID(), title: "Late", description: "")
        let late = PlanningTask(task: task, position: 0, planning: PlanningData(dueAt: Date(timeIntervalSinceNow: -3 * 86_400)))
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        RememberingProtocol.answers["/v1/planning/up-next"] = try encoder.encode([late])
        _ = try await XCTUnwrap(app.client).upNext()  // what the last run received
        RememberingProtocol.answers = [:]

        await app.showRemembered()

        XCTAssertEqual(app.coldStart.meta?.overdue.map(\.id), [task.id], "the number at \"Aufgaben\" does not change later")
    }

    func testThePicturesAtTheTopAreRequestedFirst() async throws {
        let files = try (1...12).map { try picture($0) }
        app.warmThumbnails(files)
        var seen = 0
        for _ in 0..<100 where RememberingProtocol.requested.count == 0 || RememberingProtocol.requested.count != seen {
            seen = RememberingProtocol.requested.count
            try await Task.sleep(for: .milliseconds(100))
        }
        let requested = Set(RememberingProtocol.requested)
        XCTAssertFalse(requested.isEmpty)
        let top = Set(files.prefix(requested.count).map { "/v1/attachments/\($0.id.uuidString)/preview" })
        XCTAssertEqual(requested, top, "the downloads running first are those of the top rows")
    }

    private func picture(_ number: Int) throws -> TaskAttachment {
        let json = """
        {"id":"\(UUID().uuidString)","taskID":"\(UUID().uuidString)","filename":"\(number).png","role":"reference",
         "mediaType":"image/png","size":1,"checksum":"\(number)","status":"complete","createdAt":"2026-12-25T00:00:00Z"}
        """
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(TaskAttachment.self, from: Data(json.utf8))
    }
}
