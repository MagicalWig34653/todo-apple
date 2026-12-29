import TodoDates
import XCTest
@testable import TodoCore
@testable import TodoRunner

/// One date rule for the app and the runner: the same table runs against both decoders.
final class DateRuleTests: XCTestCase {
    /// Input and expected seconds since 1970; nil means "not a date".
    private let table: [(String, TimeInterval?)] = [
        ("2026-12-14T10:00:00Z", 1_797_242_400),
        ("2026-12-14T10:00:00.123Z", 1_797_242_400.123),
        ("2026-12-14T11:00:00+01:00", 1_797_242_400),
        ("2026-12-14T09:00:00-01:00", 1_797_242_400),
        ("2026-12-14T11:00:00.123+01:00", 1_797_242_400.123),
        ("2026-12-14T05:00:00.500-05:00", 1_797_242_400.5),
        ("2026-12-14T10:00:00", nil),
        ("2026-12-14", nil),
        ("yesterday", nil),
        ("", nil),
    ]

    private func check(_ decoder: JSONDecoder, _ name: String) throws {
        for (text, expected) in table {
            let data = try JSONEncoder().encode([text])
            let date = try? decoder.decode([Date].self, from: data).first
            guard let expected else { XCTAssertNil(date, "\(name) accepted '\(text)'"); continue }
            XCTAssertEqual(try XCTUnwrap(date, "\(name) rejected '\(text)'").timeIntervalSince1970, expected,
                           accuracy: 0.0005, "\(name) '\(text)'")
        }
    }

    func testAppDecoder() throws { try check(APIClient.decoder, "APIClient") }

    func testRunnerDecoder() throws { try check(URLSessionRunnerServer.makeDecoder(), "RunnerServer") }

    func testSharedRule() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .serverDate
        try check(decoder, "TodoDates")
    }

    func testSharedWriting() {
        let date = Date(timeIntervalSince1970: 1_797_242_400.123)
        XCTAssertEqual(ISODate.string(date), "2026-12-14T10:00:00Z")
        XCTAssertEqual(ISODate.string(date, milliseconds: true), "2026-12-14T10:00:00.123Z")
    }
}

/// Real backend, no `claude`: the dates of a claimed run pass the runner decoder.
final class LiveDateRuleTests: XCTestCase {
    func testClaimedRunDatesFromRealBackend() async throws {
        try XCTSkipUnless(LiveBackend.configured, "needs RUNNER_LIVE_BASE_URL (fresh backend)")
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let admin = try await LiveBackend.register(baseURL: LiveBackend.fromEnvironment(), token: "dev-bootstrap-only",
                                                   displayName: "Date E2E")
        let world = try await LiveWorld.make(fixture: fixture, admin: admin)
        let (_, jobID) = try await world.release(title: "Dates", mode: .clarify, scope: "none")
        let run = try await world.server.claim(jobID: XCTUnwrap(UUID(uuidString: jobID)))
        XCTAssertEqual(run.leaseUntil.timeIntervalSinceNow, 90, accuracy: 60)
    }
}
