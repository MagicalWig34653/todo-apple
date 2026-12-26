import XCTest
@testable import TodoCore

/// Card 7BB1167B: open role requests on "Für dich" (contract `chat.yaml` 1.4.0) and the tap on their notification.
final class RoleAskTests: XCTestCase {
    private let project = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let person = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let request = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    private func client() -> APIClient {
        MockURLProtocol.seen = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return APIClient(baseURL: URL(string: "https://example.test")!, session: URLSession(configuration: config),
                         tokenStore: InMemoryTokenStore(token: "t"))
    }

    private func json(id: Bool) -> String {
        let idField = id ? "\"id\":\"\(request.uuidString)\"," : ""
        return "[{\(idField)\"projectID\":\"\(project.uuidString)\",\"projectName\":\"Gartenfest\",\"userID\":\"\(person.uuidString)\",\"userName\":\"Ben\",\"role\":\"comment\",\"createdAt\":\"2026-12-18T04:00:00Z\"}]"
    }

    func testOpenRequestsAreListedAndCanBeDeclined() async throws {
        let c = client()
        let body = json(id: true)
        MockURLProtocol.handler = { _ in (200, Data(body.utf8)) }
        let asks = try await c.roleAsks()
        XCTAssertEqual(asks.map(\.requestID), [request])
        XCTAssertEqual(asks.first?.userName, "Ben")
        XCTAssertEqual(asks.first?.role, .comment)
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/me/role-requests")

        MockURLProtocol.handler = { _ in (204, Data()) }
        try await c.declineRoleAsk(projectID: project, userID: person)
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "DELETE")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/projects/\(project.uuidString)/role-requests/\(person.uuidString)")
    }

    func testServerWithoutRequestIDStillDecodes() async throws {
        let c = client()
        let body = json(id: false)
        MockURLProtocol.handler = { _ in (200, Data(body.utf8)) }
        let asks = try await c.roleAsks()
        XCTAssertEqual(asks.count, 1)
        XCTAssertNil(asks.first?.requestID)
    }

    /// Phone mark: every part of `attentionCount` of the web app (deploys are added by the app).
    func testWebCountIncludesEveryWaitingKind() throws {
        let base = "\"running\":0,\"question\":0,\"review\":0,\"ready\":0,\"blocked\":0,\"done\":0,\"backlog\":0,\"openQuestions\":5,\"pendingReviews\":4,\"features\":0,\"activeAgents\":0"
        func count(_ extra: String) throws -> Int {
            try JSONDecoder().decode(CommandSummary.self, from: Data("{\(base)\(extra)}".utf8)).waitingForMeAsWeb
        }
        XCTAssertEqual(try count(""), 9, "older server")
        XCTAssertEqual(try count(",\"concerningQuestions\":1,\"concerningReviews\":2,\"plansWaiting\":7,\"concerningPlans\":3"), 6)
        XCTAssertEqual(try count(",\"plansWaiting\":1,\"pendingConfirmations\":2,\"pendingAccessRequests\":3,\"pendingRoleRequests\":4,\"pendingAssistantRequests\":5"), 24)
    }

    /// The mark on "Für dich" counts them like the web app (`summary.pendingRoleRequests`, command-center 1.17.0).
    func testSummaryCountsOpenRoleRequests() throws {
        let base = #""running":0,"question":0,"review":0,"ready":0,"blocked":0,"done":0,"backlog":0,"openQuestions":2,"pendingReviews":1,"features":0,"activeAgents":0"#
        XCTAssertEqual(try JSONDecoder().decode(CommandSummary.self, from: Data("{\(base),\"pendingRoleRequests\":3}".utf8)).waitingForMe, 6)
        XCTAssertEqual(try JSONDecoder().decode(CommandSummary.self, from: Data("{\(base)}".utf8)).waitingForMe, 3, "older server")
    }

    /// The notification is `kind: comment` without a task: only the category tells it apart from a project comment.
    func testTapOnTheNotificationLeadsToTheRequest() {
        let payload = PushPayload(userInfo: ["kind": "comment", "projectID": project.uuidString, "subjectID": request.uuidString,
                                             "aps": ["category": "TODO_ROLE_REQUEST", "thread-id": project.uuidString]])
        XCTAssertEqual(payload.link, .roleAsk(requestID: request, projectID: project))
        XCTAssertNil(payload.link?.requiredProjectID, "Für dich exists for every account")
        let comment = PushPayload(userInfo: ["kind": "comment", "projectID": project.uuidString, "aps": ["category": "TODO_COMMENT"]])
        XCTAssertEqual(comment.link, .project(project))
    }

    /// The tapped request is found by its id; a server without ids leaves the project of the notification.
    func testTheTappedRequestIsFoundInTheList() throws {
        let other = UUID()
        func ask(_ id: UUID?, _ projectID: UUID, _ userID: UUID) -> RoleAsk {
            RoleAsk(requestID: id, projectID: projectID, projectName: "P", userID: userID, userName: "U", role: .edit)
        }
        let list = [ask(other, project, UUID()), ask(request, project, person)]
        XCTAssertEqual(RoleAsk.tapped(in: list, requestID: request, projectID: project)?.userID, person)
        XCTAssertNil(RoleAsk.tapped(in: list, requestID: UUID(), projectID: project), "answered meanwhile: not another person's")
        let old = [ask(nil, UUID(), UUID()), ask(nil, project, person)]
        XCTAssertEqual(RoleAsk.tapped(in: old, requestID: request, projectID: project)?.userID, person)
    }
}
