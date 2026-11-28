import XCTest
import TodoCore
@testable import TodoApp

/// Card A8BCD1F3: the loading indicator (`loading`) is on while a request is on the way and goes away again, also when the
/// answer brings nothing new. The real models run against the real `APIClient`; only the server answer is given.
@MainActor
final class LoadingIndicatorTests: XCTestCase {
    private var app: AppModel!

    override func setUp() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReviewURLProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://nothing-new.invalid"
    }

    override func tearDown() async throws { ReviewURLProtocol.handler = nil }

    func testCommandCenterIndicatorGoesAwayWhenNothingIsNew() async throws {
        let model = CommandCenterModel(projectID: nil)
        let center = #"{"generatedAt":"2026-11-28T10:00:00Z","scope":"account","projectID":null,"view":"kanban","summary":{"running":1,"question":0,"review":0,"ready":0,"blocked":0,"done":0,"backlog":0,"openQuestions":0,"pendingReviews":0,"features":0,"activeAgents":1},"lanes":[],"updates":[],"builds":[]}"#
        var seenWhileLoading: [Bool] = []
        ReviewURLProtocol.handler = { request in
            let on = await MainActor.run { model.loading }
            await MainActor.run { seenWhileLoading.append(on) }
            return Data((request.url!.path.hasSuffix("command-center") ? center : "[]").utf8)
        }
        await model.refresh(app)
        let first = try XCTUnwrap(model.data, "first answer decoded")
        XCTAssertFalse(model.loading)

        seenWhileLoading = []
        await model.refresh(app)
        XCTAssertFalse(seenWhileLoading.isEmpty, "the second refresh asked the server")
        XCTAssertFalse(seenWhileLoading.contains(false), "the indicator is on while the request is on the way")
        XCTAssertEqual(model.data, first, "nothing new")
        XCTAssertFalse(model.loading, "the indicator is gone")
        XCTAssertFalse(model.loadFailed)
        XCTAssertNil(model.errorKey)
    }
}
