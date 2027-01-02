import XCTest
@testable import TodoCore

/// Card 5A6D2F68: the web app's "start automatically at the planned start" on the iPhone card (ADR 0033 stage C).
final class AutoStartTests: XCTestCase {
    private let store = InMemoryTokenStore()
    private var client: APIClient!

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    func testSwitchSendsVersionChoiceAndDevice() async throws {
        let task = UUID(), project = UUID(), device = UUID()
        MockURLProtocol.handler = { _ in (200, Data(#"{"task":{"id":"\#(task)","projectID":"\#(project)","title":"T","description":"","status":"open","version":4},"position":0,"priority":0,"reminders":[],"plannedAllDay":false,"autoStart":true}"#.utf8)) }
        let answer = try await client.setAutoStart(taskID: task, version: 3, enabled: true, deviceID: device)
        let request = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.path, "/v1/tasks/\(task.uuidString)/auto-start")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(body["version"] as? Int, 3)
        XCTAssertEqual(body["enabled"] as? Bool, true)
        XCTAssertEqual(body["deviceID"] as? String, device.uuidString)
        XCTAssertTrue(answer.planning.autoStart)
        XCTAssertEqual(answer.task.version, 4)
    }

    func testAccountSwitchIsRead() async throws {
        MockURLProtocol.handler = { _ in (200, Data(#"{"allowed":false}"#.utf8)) }
        let allowed = try await client.autoStartAllowed()
        XCTAssertFalse(allowed)
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/settings/auto-start")
    }

    func testWhyItCannotBeTurnedOn() {
        let at = Date()
        func reason(_ status: String = "open", _ start: Date? = at, _ allDay: Bool = false, _ owner: Bool = true, _ bindings: Int = 1) -> AutoStartBlock? {
            AutoStartBlock.check(status: status, plannedAt: start, allDay: allDay, isOwner: owner, bindings: bindings)
        }
        XCTAssertNil(reason())
        XCTAssertEqual(reason("done", nil, true, false, 0), .owner)
        XCTAssertEqual(reason("done"), .done)
        XCTAssertEqual(reason("open", nil), .noStart)
        XCTAssertEqual(reason("open", at, true), .allDay)
        XCTAssertEqual(reason("open", at, false, true, 0), .noBinding)
    }

    func testBindingsKnowTheirDevice() throws {
        let project = UUID(), a = UUID(), b = UUID()
        func device(_ id: UUID) -> RunnerDevice {
            RunnerDevice(id: id, label: "Mac", paired: true, revokedAt: nil, activeRunCount: 0,
                         bindings: [RunnerBinding(id: UUID(), projectID: project, deviceID: id, repositoryKey: UUID().uuidString, label: "r")])
        }
        let found = PipelineStartBinding.forProject(project, devices: [device(a), device(b)])
        XCTAssertEqual(found.map(\.deviceID), [a, b])
    }
}
