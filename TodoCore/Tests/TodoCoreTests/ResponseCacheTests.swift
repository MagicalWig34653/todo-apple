import XCTest
@testable import TodoCore

/// Answers every GET with `body` and counts the requests.
final class CountingURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var body = Data()
    nonisolated(unsafe) static var requests = 0

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests += 1
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// Card C5E985D4: what was shown before is there again at once, per account, and gone after sign-out.
final class ResponseCacheTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appending(path: "cache-\(UUID().uuidString)")
        CountingURLProtocol.requests = 0
        CountingURLProtocol.body = Data(#"{"unread":3}"#.utf8)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private func client(_ cache: ResponseCache) -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CountingURLProtocol.self]
        var client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config),
                               tokenStore: InMemoryTokenStore())
        client.cache = cache
        return client
    }

    func testRememberedAnswerComesWithoutARequestAndSurvivesARestart() async throws {
        let live = client(ResponseCache(directory: directory))
        _ = try await live.send("GET", "v1/probe") as [String: Int]
        XCTAssertEqual(CountingURLProtocol.requests, 1)

        let restarted = client(ResponseCache(directory: directory))
        let remembered = try await restarted.remembered.send("GET", "v1/probe") as [String: Int]
        XCTAssertEqual(remembered, ["unread": 3])
        XCTAssertEqual(CountingURLProtocol.requests, 1, "no request for a remembered answer")
    }

    func testNothingRememberedNeverAsksTheServer() async {
        let fresh = client(ResponseCache(directory: directory))
        do {
            _ = try await fresh.remembered.send("GET", "v1/probe") as [String: Int]
            XCTFail("there is nothing to show")
        } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
        XCTAssertEqual(CountingURLProtocol.requests, 0)
    }

    func testRemoveClearsDiskAndIgnoresLateAnswers() {
        let cache = ResponseCache(directory: directory)
        cache.store(Data("a".utf8), for: "k")
        cache.setSettled(["q"])
        cache.remove()
        cache.store(Data("late".utf8), for: "k")
        XCTAssertNil(cache.data(for: "k"))
        XCTAssertTrue(cache.settled.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        XCTAssertNil(ResponseCache(directory: directory).data(for: "k"))
    }

    func testSettledItemsSurviveARestart() {
        ResponseCache(directory: directory).setSettled(["q1"])
        XCTAssertEqual(ResponseCache(directory: directory).settled, ["q1"])
    }
}
