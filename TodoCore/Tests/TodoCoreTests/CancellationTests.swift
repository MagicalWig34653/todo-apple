import XCTest
@testable import TodoCore

/// Answers every request with silence (or with `failure`), so a test can cancel it while it is on the way.
final class SilentURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var failure: URLError?
    nonisolated(unsafe) static var started: (@Sendable () -> Void)?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        if let failure = Self.failure { client?.urlProtocol(self, didFailWithError: failure) }
        Self.started?()
    }
    override func stopLoading() {}
}

/// Card A8BCD1F3: SwiftUI cancels the `.task` of a screen on a tab switch. URLSession answers with `URLError(.cancelled)`,
/// which must not become "the server is not reachable".
final class CancellationTests: XCTestCase {
    private var client: APIClient!

    override func setUp() {
        SilentURLProtocol.failure = nil
        SilentURLProtocol.started = nil
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SilentURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: InMemoryTokenStore())
    }

    private static func outcome(of work: @Sendable () async throws -> Void) async -> (any Error)? {
        do { try await work(); return nil } catch { return error }
    }

    func testRequestOfACancelledTaskThrowsCancellationErrorNotTransport() async {
        let arrived = expectation(description: "request on the way")
        SilentURLProtocol.started = { arrived.fulfill() }
        let client = client!
        let running = Task { await Self.outcome { _ = try await client.projects() } }
        await fulfillment(of: [arrived], timeout: 5)
        running.cancel()
        let error = await running.value
        XCTAssertTrue(error is CancellationError, "got \(String(describing: error))")
    }

    func testRequestCancelledByTheSessionThrowsCancellationErrorNotTransport() async {
        SilentURLProtocol.failure = URLError(.cancelled)
        let client = client!
        let error = await Self.outcome { _ = try await client.feed(limit: 30) }
        XCTAssertTrue(error is CancellationError, "got \(String(describing: error))")
    }

    func testRealNetworkFailureStaysATransportError() async {
        SilentURLProtocol.failure = URLError(.notConnectedToInternet)
        let client = client!
        let error = await Self.outcome { _ = try await client.projects() }
        guard case .transport? = error as? APIError else { return XCTFail("got \(String(describing: error))") }
    }

    /// A start whose request was cancelled may have reached the server: the retry must use the same id.
    func testCancelledPipelineStartKeepsItsID() {
        var attempt = PipelineStartAttempt()
        let task = UUID(), binding = UUID()
        let first = attempt.id(taskID: task, bindingID: binding)
        attempt.finished(with: CancellationError())
        XCTAssertEqual(attempt.id(taskID: task, bindingID: binding), first)
    }
}
