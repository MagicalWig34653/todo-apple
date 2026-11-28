import XCTest
import TodoCore
@testable import TodoApp

/// Holds every request until it is cancelled.
final class SilentAppProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var started: (@Sendable () -> Void)?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { Self.started?() }
    override func stopLoading() {}
}

/// Card A8BCD1F3: a tab switch cancels the `.task` of the screen. No screen may report this as a problem.
/// The real models run against the real `APIClient` and `URLSession`; only the server never answers.
@MainActor
final class CancelledLoadTests: XCTestCase {
    private var app: AppModel!

    override func setUp() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SilentAppProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://cancelled.invalid"
    }

    override func tearDown() async throws { SilentAppProtocol.started = nil }

    /// Starts `work`, cancels its task as soon as the first request is on the way and waits for the end.
    private func cancelWhileLoading(_ work: @escaping @MainActor () async -> Void) async {
        let arrived = expectation(description: "request on the way")
        arrived.assertForOverFulfill = false
        SilentAppProtocol.started = { arrived.fulfill() }
        let running = Task { await work() }
        await fulfillment(of: [arrived], timeout: 5)
        running.cancel()
        await running.value
    }

    func testFeed() async {
        let model = FeedModel()
        await cancelWhileLoading { await model.load(self.app) }
        XCTAssertNil(model.errorKey)
        XCTAssertFalse(model.failed)
        XCTAssertNil(app.noticeKey)
    }

    func testBrain() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = BrainModel(pendingRoot: root)
        await cancelWhileLoading { await model.load(self.app) }
        XCTAssertNil(model.errorKey)
        XCTAssertFalse(model.failed)
    }

    func testCommandCenter() async {
        let model = CommandCenterModel(projectID: nil)
        await cancelWhileLoading { await model.refresh(self.app) }
        XCTAssertNil(model.errorKey)
        XCTAssertFalse(model.loadFailed)
    }

    func testOverviewNow() async {
        let model = OverviewNowModel()
        await cancelWhileLoading { await model.refresh(self.app) }
        XCTAssertFalse(model.loadFailed)
        XCTAssertNil(app.noticeKey)
    }

    func testBoard() async {
        let model = BoardModel(projectID: UUID())
        await cancelWhileLoading { await model.load(self.app) }
        XCTAssertFalse(model.loadFailed)
    }

    /// Not "loaded": the screen must not claim an empty list, and the next appearance loads again.
    func testChat() async {
        let model = ConversationModel(taskID: UUID(), thread: .task)
        await cancelWhileLoading { await model.load(self.app) }
        XCTAssertFalse(model.failed)
        XCTAssertFalse(model.loaded)
        XCTAssertNil(app.noticeKey)
    }

    func testProjectCommentsActivityAndAgents() async {
        let comments = ProjectCommentsModel(projectID: UUID())
        await cancelWhileLoading { await comments.load(self.app) }
        XCTAssertFalse(comments.loaded)
        let activity = ActivityModel()
        await cancelWhileLoading { await activity.load(self.app) }
        XCTAssertFalse(activity.loaded)
        let agents = AgentsModel()
        await cancelWhileLoading { await agents.load(self.app) }
        XCTAssertFalse(agents.loaded)
        XCTAssertNil(app.noticeKey)
    }

    func testAttachmentUpload() async {
        let model = AttachmentsModel()
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])
        await cancelWhileLoading { await model.upload(data: png, filename: "a.png", taskID: UUID(), list: .constant([]), self.app) }
        XCTAssertNil(model.errorKey)
    }

    /// Pull to refresh, then another tab: the sync is cancelled. Neither "offline" nor a spinner that never ends.
    func testSyncCancelledByLeavingTheScreen() async throws {
        app.engine = try SyncEngine(client: XCTUnwrap(app.client), store: InMemorySyncStore())
        await cancelWhileLoading { await self.app.syncNow() }
        XCTAssertEqual(app.syncStatus, .idle)
        XCTAssertNil(app.noticeKey)
    }

    /// The queued change stays queued; nothing is wrong with the local store.
    func testCancelledOutboxSend() async throws {
        let outbox = PlanningOutbox(store: InMemoryOutboxStore())
        try await outbox.setPlanning(taskID: UUID(), PlanningData(priority: 3))
        app.outbox = outbox
        await cancelWhileLoading { await self.app.flushOutbox() }
        XCTAssertNil(app.noticeKey)
        let pending = await outbox.snapshot().pending
        XCTAssertEqual(pending, 1)
    }

    /// A recovery code that is cancelled on the way shows no failure.
    func testRecovery() async {
        await cancelWhileLoading { await self.app.recover(code: "ABCD-EFGH-IJKL-MNOP", passkeyName: "") }
        XCTAssertNil(app.errorKey)
    }

    func testLoginScreenCapabilities() async {
        await cancelWhileLoading { await self.app.refreshCapabilities() }
        XCTAssertNil(app.errorKey)
    }

    func testSignIn() async {
        await cancelWhileLoading { await self.app.loginWithPassword(username: "a", password: "b") }
        XCTAssertNil(app.errorKey)
    }
}
