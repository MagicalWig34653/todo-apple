import XCTest
@testable import TodoCore

/// „Dieser Mac“ (Karte 1A4018E5): Stand der Menüleiste lesen und Aufträge einordnen.
final class ThisMacTests: XCTestCase {
    private let device = "11111111-1111-1111-1111-111111111111"
    private let binding = UUID(), other = UUID()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func job(_ state: String, binding: UUID? = nil, id: UUID = UUID(), progress: String? = nil) -> AgentJobListItem {
        AgentJobListItem(job: AgentJob(id: id, taskID: UUID(), projectID: UUID(), bindingID: binding ?? self.binding,
                                       mode: "implement", state: state, progress: progress, result: nil),
                         taskTitle: "Auftrag \(state)", projectName: "Todolino", createdAt: now.addingTimeInterval(-720))
    }

    private func snapshot(runs: [(job: UUID, phase: String)] = [], extra: String = "", paired: Bool = true) throws -> ThisMacSnapshot {
        let list = runs.map {
            #"{"runID":"\#(UUID().uuidString)","jobID":"\#($0.job.uuidString.lowercased())","taskID":"\#(UUID().uuidString)","phase":"\#($0.phase)","folder":"/tmp/repo","leaseUntil":"2027-01-15T08:10:00Z","steps":[{"at":"2027-01-15T07:48:00Z","text":"Gestartet"},{"at":"2027-01-15T07:54:00Z","text":"Tests laufen"}]}"#
        }.joined(separator: ",")
        let json = #"{"checkedAt":"2027-01-15T08:00:00Z","accounts":3,"accountsLevel":"gruen","diskFreeGB":86,"diskLevel":"gruen","loadPct":36,"loadLevel":"gruen","events":[],"plannedStarts":false,"pCores":2,"powerLimit":true,"autostart":true,"signedIn":true,"signInState":"verbunden"\#(extra),"runner":{"paired":\#(paired),"deviceID":"\#(device)","runs":[\#(list)]}}"#
        return try ThisMacSnapshot.decode(Data(json.utf8))
    }

    func testDecodesMenuBarSnapshot() throws {
        let id = UUID()
        let s = try snapshot(runs: [(id, "running")], extra: #","pausedSince":"2027-01-15T07:00:00Z""#)
        XCTAssertEqual(s.accounts, 3)
        XCTAssertEqual(s.checkedAt, now)
        XCTAssertNotNil(s.pausedSince)
        XCTAssertEqual(s.runner?.runs.first?.jobID, id)
        XCTAssertEqual(s.runner?.runs.first?.steps.map(\.text), ["Gestartet", "Tests laufen"])
    }

    func testGroupsOnlyTheJobsOfThisMac() throws {
        let running = job("running"), waiting = job("waiting_for_answer"), review = job("awaiting_review"),
            queued = job("queued"), elsewhere = job("running", binding: other), done = job("succeeded")
        let s = try snapshot(runs: [(running.id, "running")])
        let board = ThisMacBoard(jobs: [running, waiting, review, queued, elsewhere, done], snapshot: s,
                                 deviceBindings: [binding], cancelRequested: [])
        XCTAssertEqual(board.running.map(\.id), [running.id])
        XCTAssertEqual(board.waiting.map(\.id), [waiting.id])
        XCTAssertEqual(board.queued.map(\.id), [queued.id])
        XCTAssertEqual(board.finished.map(\.id), [review.id, done.id])
        XCTAssertEqual(board.running.first?.line, .running(since: now.addingTimeInterval(-720), step: "Tests laufen"))
    }

    func testWithoutMenuBarEveryJobStaysVisible() {
        let a = job("running"), b = job("running", binding: other)
        let board = ThisMacBoard(jobs: [a, b], snapshot: nil, deviceBindings: nil, cancelRequested: [])
        XCTAssertEqual(board.running.count, 2)
    }

    func testCancellingUntilTheMacConfirms() throws {
        let cancelled = job("cancelled")
        let open = ThisMacBoard(jobs: [cancelled], snapshot: try snapshot(runs: [(cancelled.id, "running")]),
                                deviceBindings: [binding], cancelRequested: [cancelled.id])
        XCTAssertEqual(open.row(cancelled.id)?.cancel, .cancelling)
        XCTAssertEqual(open.running.map(\.id), [cancelled.id], "bis zur Bestätigung läuft er noch")
        let done = ThisMacBoard(jobs: [cancelled], snapshot: try snapshot(runs: [(cancelled.id, "closed")]),
                                deviceBindings: [binding], cancelRequested: [cancelled.id])
        XCTAssertEqual(done.row(cancelled.id)?.cancel, .confirmed)
        XCTAssertEqual(done.stopped.map(\.id), [cancelled.id])
        XCTAssertFalse(done.row(cancelled.id)!.canCancel)
    }

    func testUnclearRunStaysCancellableAndAsksForHelp() throws {
        let j = job("running")
        let board = ThisMacBoard(jobs: [j], snapshot: try snapshot(runs: [(j.id, "needsReconciliation")]),
                                 deviceBindings: [binding], cancelRequested: [])
        XCTAssertTrue(board.row(j.id)!.canCancel)
        XCTAssertEqual(board.row(j.id)!.line, .unclear(last: now.addingTimeInterval(-360)))
        XCTAssertNotNil(board.row(j.id)!.runID)
    }

    func testCancelledAndFailedAreNeverListedAsFinished() {
        let cancelled = job("cancelled"), failed = job("failed"), done = job("succeeded")
        let board = ThisMacBoard(jobs: [cancelled, failed, done], snapshot: nil, deviceBindings: nil, cancelRequested: [])
        XCTAssertEqual(board.finished.map(\.id), [done.id])
        XCTAssertEqual(board.stopped.map(\.id), [cancelled.id, failed.id])
        XCTAssertNotNil(board.row(failed.id))
        XCTAssertFalse(board.isEmpty)
    }

    func testQueuedJobShowsItsPlannedStart() {
        let later = job("queued"), now_ = job("queued")
        let board = ThisMacBoard(jobs: [later, now_], snapshot: nil, deviceBindings: nil, cancelRequested: [],
                                 planned: [later.job.taskID: now])
        XCTAssertEqual(board.row(later.id)?.line, .planned(now))
        XCTAssertEqual(board.row(now_.id)?.line, .queued)
    }

    func testStaleStateHasItsOwnBanner() throws {
        let stale = try snapshot(extra: #","statusProblem":"Statusdatei ist 42 min alt""#)
        let status = ThisMacStatus(snapshot: stale, offline: false)
        XCTAssertEqual(status.headline, .stale)
        XCTAssertEqual(status.banner, .stale)
    }

    func testHeadlineAndOneBanner() throws {
        let ok = try snapshot()
        XCTAssertEqual(ThisMacStatus(snapshot: ok, offline: false).headline, .allRunning)
        XCTAssertNil(ThisMacStatus(snapshot: ok, offline: false).banner)
        let offline = ThisMacStatus(snapshot: ok, offline: true)
        XCTAssertEqual(offline.headline, .offline)
        XCTAssertEqual(offline.banner, .offline)
        let full = try snapshot(extra: #","diskFreeGB_unused":0"#)
        var tight = full; tight.diskLevel = "rot"; tight.diskFreeGB = 9
        XCTAssertEqual(ThisMacStatus(snapshot: tight, offline: false).headline, .needsYou)
        XCTAssertEqual(ThisMacStatus(snapshot: tight, offline: false).banner, .diskFull(9))
        tight.diskLevel = "gelb"; tight.diskFreeGB = 38
        XCTAssertEqual(ThisMacStatus(snapshot: tight, offline: false).banner, .diskLow(38))
        var broken = ok; broken.checks = [.init(level: "FEHLER", title: "Server", detail: "Token ungültig")]
        XCTAssertEqual(ThisMacStatus(snapshot: broken, offline: false).banner, .check("Token ungültig"))
        var paused = ok; paused.pausedSince = now
        XCTAssertEqual(ThisMacStatus(snapshot: paused, offline: false).headline, .paused(now))
        XCTAssertEqual(ThisMacStatus(snapshot: paused, offline: false).banner, .paused)
        XCTAssertEqual(ThisMacStatus(snapshot: try snapshot(paired: false), offline: false).headline, .notSetUp)
    }
}
