import XCTest
@testable import TodoCore

/// Agent office (card 7BBD6482): the seat report of the Brain (`GET /v1/seats`) turned into rooms and figures.
final class OfficeTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-23T12:12:00Z")!

    private func response(seats: [[String: Any]], header: [String: Any] = [:], stale: Bool = false,
                          updatedAt: String = "2026-12-23T12:10:00Z", shared: [[String: Any]] = []) throws -> SeatsResponse {
        let json: [String: Any] = [
            "serverTime": "2026-12-23T12:12:00Z",
            "snapshot": ["updatedAt": updatedAt, "stale": stale, "header": header, "seats": seats, "queue": [], "orders": []],
            "shared": shared,
        ]
        return try SeatsResponse.decode(JSONSerialization.data(withJSONObject: json))
    }

    private func seat(_ id: String, _ state: String = "running", _ extra: [String: Any] = [:]) -> [String: Any] {
        var s: [String: Any] = ["id": id, "kind": id.hasPrefix("codex") ? "codex" : "claude", "state": state]
        for (k, v) in extra { s[k] = v }
        return s
    }

    func testEveryProjectGetsARoomThenBreakCornerAndBlocked() throws {
        let office = Office(try response(seats: [
            seat("claude-1", "running", ["project": "Newsletter", "card": "Passkey"]),
            seat("claude-2", "free"),
            seat("codex-1", "running", ["project": "Torwache", "card": "DNS"]),
            seat("claude-3", "running", ["project": "Newsletter", "card": "Unsubscribed"]),
            seat("codex-3", "blocked", ["blockReason": "Wochenziel"]),
            seat("claude-4", "running", ["job": "f-abc"]),
        ]), now: now)
        XCTAssertEqual(office.rooms.map(\.kind), [.project("Newsletter"), .project("Torwache"), .noProject, .breakCorner, .blocked])
        XCTAssertEqual(office.rooms[0].figures.map(\.name), ["Claude 1", "Claude 3"])
        XCTAssertEqual(office.rooms[2].figures.first?.title, "f-abc")
        XCTAssertEqual(office.rooms[4].figures.first?.blockReason, "Wochenziel")
    }

    func testStateFollowsTheVerdictOfTheBrain() throws {
        let office = Office(try response(seats: [
            seat("claude-1", "running", ["verdict": ["kind": "working"]]),
            seat("claude-2", "running", ["verdict": ["kind": "waiting", "text": "Lino"]]),
            seat("claude-3", "running", ["verdict": ["kind": "stuck", "text": "no sign of life"]]),
            seat("claude-4", "running", ["verdict": ["kind": "idle"]]),
            seat("claude-5", "running", ["waitingFor": ["person": "Lino", "kind": "question", "text": "Which port?"]]),
            seat("claude-6"),
            seat("claude-7", "free"),
            seat("codex-1", "blocked"),
        ]), now: now)
        let states = Dictionary(uniqueKeysWithValues: office.figures.map { ($0.name, $0.state) })
        XCTAssertEqual(states, ["Claude 1": .working, "Claude 2": .waiting, "Claude 3": .stuck, "Claude 4": .idle,
                                "Claude 5": .waiting, "Claude 6": .busy, "Claude 7": .free, "Codex 1": .blocked])
        XCTAssertEqual(office.figures.first { $0.name == "Claude 2" }?.reason, "Lino")
        XCTAssertEqual(office.figures.first { $0.name == "Claude 5" }?.reason, "Which port?")
        XCTAssertEqual(office.count(.working), 1)
        XCTAssertEqual(office.count(.waiting), 2)
        XCTAssertEqual(office.count(.stuck), 1)
        XCTAssertEqual(office.count(.free), 1)
        XCTAssertEqual(office.count(.blocked), 1)
    }

    func testFactsOfAFigureAndTheUnusedInstantSeat() throws {
        let task = UUID(), project = UUID()
        let office = Office(try response(seats: [
            seat("claude-2", "running", ["project": "Newsletter", "projectID": project.uuidString, "card": "Sign up again",
                                         "taskID": task.uuidString, "activity": "Tests are running.", "job": "f-1",
                                         "since": "2026-12-23T11:38:00Z", "lastSign": "2026-12-23T12:10:00Z",
                                         "deadline": "2026-12-23T09:00:00Z"]),
            ["id": "sofort", "kind": "instant", "state": "free"],
        ], header: ["hiddenRunning": 3, "hiddenFree": 1]), now: now)
        XCTAssertEqual(office.figures.count, 1, "the person's own free instant seat is not an agent")
        let f = office.figures[0]
        XCTAssertEqual(f.title, "Sign up again")
        XCTAssertEqual(f.doing, "Tests are running.")
        XCTAssertEqual(f.taskID, task)
        XCTAssertEqual(f.projectID, project)
        XCTAssertEqual(f.minutes(now), 34)
        XCTAssertTrue(f.isOverdue(now))
        XCTAssertEqual(office.hiddenRunning, 3)
        XCTAssertEqual(office.hiddenFree, 1)
    }

    /// The report names a card by its short id; unless the server put the title in, that is no title.
    func testAShortIDIsNoCardTitle() throws {
        let task = "D8A5B081-49C1-4801-8A12-E327037483F3"
        let f = Office(try response(seats: [seat("Newsletter 2", "running", ["card": "D8A5B081", "taskID": task, "job": "waiting for CI"])]), now: now).figures[0]
        XCTAssertNil(f.title)
        XCTAssertEqual(f.doing, "waiting for CI")
        XCTAssertEqual(f.name, "Newsletter 2")
    }

    func testAFigureKeepsItsLookWhenItsSeatNumberChanges() throws {
        let a = Office(try response(seats: [seat("claude-1", "running", ["job": "f-1"])]), now: now).figures[0]
        let b = Office(try response(seats: [seat("claude-4", "running", ["job": "f-1"])]), now: now).figures[0]
        XCTAssertEqual(a.look, b.look)
    }

    func testReportOlderThanFifteenMinutesIsStale() throws {
        XCTAssertFalse(Office(try response(seats: [seat("claude-1")]), now: now).stale)
        XCTAssertTrue(Office(try response(seats: [seat("claude-1")], stale: true), now: now).stale)
        XCTAssertTrue(Office(try response(seats: [seat("claude-1")], updatedAt: "2026-12-23T11:50:00Z"), now: now).stale)
    }

    func testAMemberWithoutOwnReportSeesTheSharedSeats() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "serverTime": "2026-12-23T12:12:00Z", "snapshot": NSNull(),
            "shared": [["ownerID": UUID().uuidString, "ownerName": "Anna", "teamID": UUID().uuidString, "teamName": "LAB",
                        "updatedAt": "2026-12-23T12:10:00Z", "stale": false, "counts": ["total": 2, "free": 0, "running": 2, "blocked": 0],
                        "seats": [["id": "claude-1", "kind": "claude", "state": "running", "otherProject": true],
                                  ["id": "claude-2", "kind": "claude", "state": "blocked", "otherProject": false, "blockCategory": "weeklyGoal"]]]],
        ])
        let office = Office(try SeatsResponse.decode(data), now: now)
        XCTAssertEqual(office.sharedOwner, "Anna")
        XCTAssertEqual(office.rooms.map(\.kind), [.otherProject, .blocked])
        XCTAssertEqual(office.figures.last?.blockCategory, "weeklyGoal")
    }

    func testNothingReportedIsEmpty() throws {
        let data = Data(#"{"serverTime":"2026-12-23T12:12:00Z","snapshot":null}"#.utf8)
        let office = Office(try SeatsResponse.decode(data), now: now)
        XCTAssertFalse(office.reported)
        XCTAssertTrue(office.rooms.isEmpty)
    }

    /// Lenient like the server: an unknown kind or verdict never drops the whole report.
    func testUnknownValuesDoNotBreakTheReport() throws {
        let office = Office(try response(seats: [["id": "x", "kind": "gemini", "state": "running", "verdict": ["kind": "new"]]]), now: now)
        XCTAssertEqual(office.figures.map(\.state), [.busy])
        XCTAssertEqual(office.figures.map(\.name), ["x"])
    }

    /// The time behind a state counts from the state, not from the start of the job (acceptance B1).
    func testDurationCountsFromTheStateNotFromTheJob() throws {
        let start = "2026-12-22T12:00:00Z", judged = "2026-12-23T12:00:00Z"
        func f(_ extra: [String: Any]) throws -> Office.Figure {
            var all: [String: Any] = ["since": start]
            all.merge(extra) { _, new in new }
            return Office(try response(seats: [seat("claude-1", "running", all)]), now: now).figures[0]
        }
        let stuck: [String: Any] = ["kind": "stuck", "since": judged]
        XCTAssertEqual(try f(["verdict": stuck]).minutes(now), 12)
        XCTAssertEqual(try f(["verdict": stuck, "lastSign": "2026-12-23T11:12:00Z"]).minutes(now), 60, "no hang starts after the last sign")
        XCTAssertEqual(try f(["verdict": ["kind": "stuck"], "lastSign": "2026-12-23T11:42:00Z"]).minutes(now), 30)
        XCTAssertEqual(try f(["verdict": ["kind": "waiting", "since": "2026-12-23T12:06:00Z"]]).minutes(now), 6)
        XCTAssertNil(try f(["verdict": ["kind": "waiting"]]).minutes(now), "unknown is not the job start")
        XCTAssertNil(try f(["verdict": ["kind": "idle"]]).minutes(now))
        XCTAssertEqual(try f(["verdict": ["kind": "working"]]).minutes(now), 24 * 60 + 12)
    }

    func testAgentKindAndBlockReasonInPlainWords() throws {
        let office = Office(try response(seats: [
            ["id": "Konto #4", "kind": "claude", "state": "running"],
            ["id": "Newsletter 2", "kind": "codex", "state": "running"],
            seat("claude-1"),
            seat("codex-1", "blocked", ["blockReason": "Maschine belastet: Load 90,9 ≥ 2×14 Kerne"]),
        ], header: ["hiddenRunning": 18, "hiddenBlocked": 1]), now: now)
        XCTAssertEqual(office.figures.map(\.agent), ["Claude", "Codex", nil, nil])
        XCTAssertEqual(office.figures.last?.blockCategory, "machineLoad")
        XCTAssertEqual(office.hidden, 19)
    }

    /// Card C8F91EFD: a waiting seat already says in "Gerade" what it waits for; the verdict's short word adds nothing.
    func testAWaitingReasonThatOnlyRepeatsTheSentenceIsLeftOut() throws {
        func reason(_ job: String, _ verdict: String, _ extra: [String: Any] = [:]) throws -> String? {
            var all: [String: Any] = ["job": job, "card": "Sign up again", "verdict": ["kind": "waiting", "text": verdict]]
            all.merge(extra) { _, new in new }
            return Office(try response(seats: [seat("claude-1", "running", all)]), now: now).figures[0].reason
        }
        XCTAssertNil(try reason("Wartet auf ein Ergebnis", "Ergebnis eines Schritts"))
        XCTAssertNil(try reason("Fertig, wartet auf die Prüfung", "Prüfung"))
        XCTAssertNil(try reason("Wartet auf Linos Antwort", "Lino"))
        XCTAssertEqual(try reason("Writes the tests", "Ergebnis eines Schritts"), "Ergebnis eines Schritts")
        XCTAssertEqual(try reason("Prüft das erwartete Ergebnis", "CI-Lauf"), "CI-Lauf", "\"erwartete\" is not \"wartet\"")
        let question: [String: Any] = ["waitingFor": ["person": "Lino", "text": "Which port?"]]
        XCTAssertEqual(try reason("Wartet auf Linos Antwort", "Lino", question), "Which port?")
        let repeated: [String: Any] = ["waitingFor": ["text": "Wartet auf Linos Antwort"]]
        XCTAssertNil(try reason("Wartet auf Linos Antwort", "Lino", repeated))
    }

    func testOfficeLinkOpensTheOffice() {
        XCTAssertTrue(OfficeLink.matches(URL(string: "todolino://office")!))
        XCTAssertFalse(OfficeLink.matches(URL(string: "todolino://frage/1")!))
        XCTAssertFalse(OfficeLink.matches(URL(string: "https://office")!))
    }
}
