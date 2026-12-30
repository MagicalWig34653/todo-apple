import XCTest
@testable import TodoCore

/// Card 0D43EA32: the seats on top of "Jetzt" (contracts/seats.yaml), as the web app's seats.ts reads them.
final class SeatsPageTests: XCTestCase {
    private func page(_ json: String) throws -> SeatsPage { try SeatsPage.decode(Data(json.utf8)) }

    private let report = """
    {"serverTime":"2026-12-29T08:00:00Z",
     "snapshot":{"updatedAt":"2026-12-29T07:54:00Z","stale":false,
       "header":{"ampel":"gruen","freeForBrain":1.5,"hiddenFree":1},
       "seats":[
         {"id":"claude-1","kind":"claude","state":"running","project":"Garten","card":"Beet","tags":["x"]},
         {"id":"claude-2","kind":"claude","state":"free"},
         {"id":"codex-2","kind":"codex","state":"blocked","blockReason":"Wochenziel"},
         {"broken":true}]},
     "visibleTo":[{"teamID":"00000000-0000-0000-0000-000000000001","teamName":"Haus","memberCount":1,"visible":true,"isDefault":true}],
     "instant":null}
    """

    func testCountsAndTotalsIncludeTheHiddenSeats() throws {
        let counts = try XCTUnwrap(page(report).counts)
        XCTAssertEqual([counts.free, counts.running, counts.blocked, counts.total], [2, 1, 1, 4])
    }

    func testABrokenSeatNeverDropsTheOthers() throws {
        XCTAssertEqual(try page(report).snapshot?.seats.map(\.id), ["claude-1", "claude-2", "codex-2"])
    }

    func testTheInstantSeatIsAddedAsFreeWhenTheReportHasNone() throws {
        let seats = try page(report).ownSeats
        XCTAssertEqual(seats.map(\.kind), ["claude", "claude", "codex", "instant"])
        XCTAssertEqual(seats.last?.state, "free")
    }

    func testAWaitingCardSitsOnTheInstantSeat() throws {
        let json = report.replacingOccurrences(of: "\"instant\":null", with: """
        "instant":{"taskID":"00000000-0000-0000-0000-000000000009","projectID":"00000000-0000-0000-0000-000000000008","projectName":"Garten","title":"Zaun","assignedAt":"2026-12-29T07:00:00Z"}
        """)
        XCTAssertEqual(try page(json).instant?.title, "Zaun")
    }

    func testNoReportAndNoTeamIsEmpty() throws {
        let empty = try page("{\"serverTime\":\"2026-12-29T08:00:00Z\",\"snapshot\":null}")
        XCTAssertNil(empty.counts)
        XCTAssertTrue(empty.ownSeats.isEmpty)
        XCTAssertTrue(empty.shared.isEmpty)
    }
}
