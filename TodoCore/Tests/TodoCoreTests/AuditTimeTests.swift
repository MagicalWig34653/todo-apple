import XCTest
@testable import TodoCore

/// Card 330C57F8, Apple parity: audit timestamps use the same exact Berlin form as the PWA tooltip (MEZ/MESZ, never GMT+1), and tasks keep the
/// server's createdAt/updatedAt (absent on older servers).
final class AuditTimeTests: XCTestCase {
    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    func testExactUsesBerlinWallClockAndOffset() {
        XCTAssertEqual(AuditTime.exact(date("2026-11-22T09:18:17Z")), "22.11.2026, 10:18:17 MEZ")
        XCTAssertEqual(AuditTime.exact(date("2026-07-01T10:00:05Z")), "01.07.2026, 12:00:05 MESZ")
    }

    func testExactAcrossTheSpringClockChange() {
        XCTAssertEqual(AuditTime.exact(date("2026-03-29T00:30:00Z")), "29.03.2026, 01:30:00 MEZ")
        XCTAssertEqual(AuditTime.exact(date("2026-03-29T01:30:00Z")), "29.03.2026, 03:30:00 MESZ")
    }

    func testExactIgnoresTheDeviceZoneAndLocale() {
        let saved = NSTimeZone.default
        defer { NSTimeZone.default = saved }
        NSTimeZone.default = TimeZone(identifier: "America/New_York")!
        XCTAssertEqual(AuditTime.exact(date("2026-11-22T09:18:17Z")), "22.11.2026, 10:18:17 MEZ")
    }

    func testTaskDecodesCreatedAndUpdatedAt() throws {
        let json = """
        {"id":"\(UUID())","projectID":"\(UUID())","title":"T","description":"","status":"open","version":1,"boardPosition":0,
         "createdAt":"2026-11-22T09:18:17Z","updatedAt":"2026-11-22T09:20:00Z"}
        """
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let task = try decoder.decode(TodoTask.self, from: Data(json.utf8))
        XCTAssertEqual(task.createdAt, date("2026-11-22T09:18:17Z"))
        XCTAssertEqual(task.updatedAt, date("2026-11-22T09:20:00Z"))
    }

    func testTaskWithoutTimesFromAnOlderServerStaysReadable() throws {
        let json = #"{"id":"\#(UUID())","projectID":"\#(UUID())","title":"T","description":"","status":"open","version":1}"#
        let task = try JSONDecoder().decode(TodoTask.self, from: Data(json.utf8))
        XCTAssertNil(task.createdAt)
        XCTAssertNil(task.updatedAt)
    }

    func testTaskTimesRoundTripThroughTheClientCoders() throws {
        let t = TodoTask(id: UUID(), projectID: UUID(), title: "T", createdAt: date("2026-11-22T09:18:17Z"), updatedAt: date("2026-11-22T09:20:00Z"))
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(TodoTask.self, from: try encoder.encode(t)), t)
    }

    // Card 65124E26, Apple like the PWA.
    func testExactNamesTheZoneInGermanNeverAGMTOffset() {
        XCTAssertEqual(AuditTime.exact(date("2026-12-04T18:18:39Z")), "04.12.2026, 19:18:39 MEZ")
        XCTAssertEqual(AuditTime.exact(date("2026-07-04T18:18:39Z")), "04.07.2026, 20:18:39 MESZ")
        XCTAssertFalse(AuditTime.exact(date("2026-12-04T18:18:39Z")).contains("GMT"))
    }

    func testTheTwoAutumnTwoThirtyAreToldApart() {
        XCTAssertEqual(AuditTime.exact(date("2026-10-25T00:30:00Z")), "25.10.2026, 02:30:00 MESZ")
        XCTAssertEqual(AuditTime.exact(date("2026-10-25T01:30:00Z")), "25.10.2026, 02:30:00 MEZ")
    }

    func testBoardCardShowsTheChangeOnlyAfterTheCreationSecond() {
        let created = date("2026-12-01T10:00:00Z")
        XCTAssertFalse(AuditTime.showsChange(created: created, updated: created))
        XCTAssertFalse(AuditTime.showsChange(created: created, updated: created.addingTimeInterval(0.9)))
        XCTAssertTrue(AuditTime.showsChange(created: created, updated: created.addingTimeInterval(1)))
        XCTAssertFalse(AuditTime.showsChange(created: nil, updated: created))
        XCTAssertFalse(AuditTime.showsChange(created: created, updated: nil))
    }

    private func context(questions: [String] = [], review: Bool = false) throws -> TaskContext {
        let tid = UUID(), pid = UUID()
        let qs = questions.map { state in
            #"{"id":"\#(UUID())","taskID":"\#(tid)","askedByType":"Run","prompt":"P","options":[],"blocking":false,"state":"\#(state)","answer":"A","answeredAt":"2026-12-01T11:00:00Z","createdAt":"2026-12-01T10:00:00Z","version":1}"#
        }.joined(separator: ",")
        let rv = review ? #","review":{"id":"\#(UUID())","taskID":"\#(tid)","state":"pending","requestedByType":"Run","summary":"S","version":1}"# : ""
        let json = #"{"task":{"id":"\#(tid)","projectID":"\#(pid)","title":"T","description":"","status":"open","version":1},"projectID":"\#(pid)","workflow":{"taskID":"\#(tid)","kind":"task","isFeature":false},"progress":{"percent":0,"source":"none","subtasksDone":0,"subtasksTotal":0,"criteriaDone":0,"criteriaTotal":0},"progressNotes":[],"criteria":[],"subtasks":[],"comments":[],"questions":[\#(qs)]\#(rv),"builds":[]}"#
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(TaskContext.self, from: Data(json.utf8))
    }

    func testTaskTimesAreCalledTaskTimesWhenAQuestionOrReviewSitsOnTheCard() throws {
        XCTAssertFalse(try context().namesTaskTimes)
        XCTAssertTrue(try context(questions: ["answered"]).namesTaskTimes)
        XCTAssertTrue(try context(review: true).namesTaskTimes)
    }

    func testAWithdrawnQuestionShowsNothingSoNoAgentAreaAndNoTaskTimes() throws {
        let onlyWithdrawn = try context(questions: ["withdrawn"])
        XCTAssertFalse(onlyWithdrawn.hasVisibleQuestions, "the card lists open and answered questions only (PWA CardDetailBody)")
        XCTAssertFalse(onlyWithdrawn.namesTaskTimes, "no visible reason for \"Aufgabe erstellt\"")
        XCTAssertTrue(try context(questions: ["withdrawn", "open"]).namesTaskTimes)
        XCTAssertTrue(try context(questions: ["withdrawn", "answered"]).hasVisibleQuestions)
    }

    func testAnsweredQuestionsAreListedWithTheirAnswerTime() throws {
        let c = try context(questions: ["open", "answered", "withdrawn"])
        XCTAssertEqual(c.answeredQuestions.count, 1)
        XCTAssertEqual(c.answeredQuestions.first?.answeredAt, date("2026-12-01T11:00:00Z"))
    }
}
