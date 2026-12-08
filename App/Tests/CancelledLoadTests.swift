import XCTest
import TodoCore
@testable import TodoApp

/// Holds every request until it is cancelled.
final class SilentAppProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var started: (@Sendable () -> Void)?
    /// Set: every request fails with it at once (a real network problem).
    nonisolated(unsafe) static var failure: URLError?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        if let failure = Self.failure { client?.urlProtocol(self, didFailWithError: failure) }
        Self.started?()
    }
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

    override func tearDown() async throws { SilentAppProtocol.started = nil; SilentAppProtocol.failure = nil }

    /// Starts `work`, cancels its task as soon as the first request is on the way and waits for the end.
    private func cancelWhileLoading(_ work: @escaping @MainActor () async -> Void, during: () -> Void = {}) async {
        let arrived = expectation(description: "request on the way")
        arrived.assertForOverFulfill = false
        SilentAppProtocol.started = { arrived.fulfill() }
        let running = Task { await work() }
        await fulfillment(of: [arrived], timeout: 5)
        during()
        running.cancel()
        await running.value
    }

    func testFeed() async {
        let model = FeedModel()
        await cancelWhileLoading { await model.load(self.app) }
        XCTAssertNil(model.errorKey)
        XCTAssertFalse(model.failed)
        XCTAssertFalse(model.loading, "the loading indicator ends")
        XCTAssertNil(app.noticeKey)
    }

    /// Card E0BAE513: "Wird ausgeführt …" of a bundle card is `decidingBundles`. It is on while the call runs and goes away
    /// when the call is cancelled; the cancellation shows no error.
    func testBundleDecisionCancelled() async {
        let model = FeedModel(), bundle = deletionBundle()
        await cancelWhileLoading({ await model.decide(bundle, .confirm, self.app) }) {
            XCTAssertTrue(model.decidingBundles.contains(bundle.key), "indicator while running")
        }
        XCTAssertFalse(model.decidingBundles.contains(bundle.key), "the indicator ends")
        XCTAssertNil(model.bundleErrors[bundle.key])
    }

    /// Card E0BAE513: the whole call fails. The indicator goes away and the card says why.
    func testBundleDecisionWholeCallFails() async {
        SilentAppProtocol.failure = URLError(.notConnectedToInternet)
        let model = FeedModel(), bundle = deletionBundle()
        await model.decide(bundle, .confirm, app)
        XCTAssertFalse(model.decidingBundles.contains(bundle.key), "the indicator ends")
        XCTAssertNotNil(model.bundleErrors[bundle.key])
    }

    private func deletionBundle() -> ConfirmationBundle {
        ConfirmationBundle(key: "k", tool: "delete_comment", projectID: UUID(), projectName: "P", taskID: UUID(), taskTitle: "T",
                           agentLabel: "A", reason: "R", expiresAt: .distantFuture,
                           items: [.init(id: UUID(), name: "a", createdAt: nil), .init(id: UUID(), name: "b", createdAt: nil)])
    }

    func testBrain() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = BrainModel(pendingRoot: root)
        await cancelWhileLoading { await model.load(self.app) }
        XCTAssertNil(model.errorKey)
        XCTAssertFalse(model.failed)
        XCTAssertFalse(model.loading, "the loading indicator ends")
    }

    func testCommandCenter() async {
        let model = CommandCenterModel(projectID: nil)
        await cancelWhileLoading { await model.refresh(self.app) }
        XCTAssertNil(model.errorKey)
        XCTAssertFalse(model.loadFailed)
        XCTAssertFalse(model.loading, "the loading indicator ends")
    }

    func testOverviewNow() async {
        let model = OverviewNowModel()
        await cancelWhileLoading { await model.refresh(self.app) }
        XCTAssertFalse(model.loadFailed)
        XCTAssertFalse(model.loading, "the loading indicator ends")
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

    func testProjectChatActivityAndAgents() async {
        let chat = ProjectChatModel(projectID: UUID())
        await cancelWhileLoading { await chat.load(self.app) }
        XCTAssertFalse(chat.loaded)
        XCTAssertFalse(chat.loadFailed)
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

    /// Counter-check: a real network problem is still reported, and the loading indicator ends with it.
    func testRealNetworkFailureIsStillReportedAndEndsLoading() async {
        SilentAppProtocol.failure = URLError(.notConnectedToInternet)
        let feed = FeedModel()
        await feed.load(app)
        XCTAssertEqual(feed.errorKey, "error.network")
        XCTAssertTrue(feed.failed)
        XCTAssertFalse(feed.loading)
        let center = CommandCenterModel(projectID: nil)
        await center.refresh(app)
        XCTAssertEqual(center.errorKey, "error.network")
        XCTAssertTrue(center.loadFailed)
        XCTAssertFalse(center.loading)
        let now = OverviewNowModel()
        await now.refresh(app)
        XCTAssertTrue(now.loadFailed)
        XCTAssertFalse(now.loading)
        let chat = ConversationModel(taskID: UUID(), thread: .task)
        await chat.load(app)
        XCTAssertTrue(chat.failed)
        XCTAssertTrue(chat.loaded)
    }

    func testSignIn() async {
        await cancelWhileLoading { await self.app.loginWithPassword(username: "a", password: "b") }
        XCTAssertNil(app.errorKey)
    }
}
