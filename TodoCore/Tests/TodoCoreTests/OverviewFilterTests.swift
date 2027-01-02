import Foundation
import XCTest
@testable import TodoCore

/// Filtering of a project overview (docs/UEBERBLICK-FILTER.md): pure client-side narrowing of already loaded cards.
final class OverviewFilterTests: XCTestCase {
    private let me = UUID(), other = UUID(), label = UUID(), milestone = UUID()
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Berlin")!; return c }
    private let now = ISO8601DateFormatter().date(from: "2026-12-07T12:00:00Z")!

    private func facts(_ id: UUID = UUID(), assignee: UUID? = nil, agent: String? = nil, status: String = "open",
                       labels: Set<UUID> = [], due: Date? = nil, text: [String] = ["Titel"]) -> OverviewFilter.Facts {
        .init(taskID: id, assigneeID: assignee, agent: agent, status: status, labelIDs: labels, due: due, text: text)
    }

    private func matches(_ filter: OverviewFilter, _ f: OverviewFilter.Facts, milestoneTasks: Set<UUID> = []) -> Bool {
        filter.matches(f, me: me, milestoneTasks: milestoneTasks, now: now, calendar: calendar)
    }

    func testEmptyFilterMatchesEverything() {
        XCTAssertFalse(OverviewFilter().isActive)
        XCTAssertTrue(matches(OverviewFilter(), facts()))
        XCTAssertTrue(matches(OverviewFilter(text: "   "), facts()))
        XCTAssertFalse(OverviewFilter(text: "  ").isActive)
    }

    /// The number on the phone's "Filter" button counts the five menus (like the PWA); the search text is visible in its own field.
    func testMenuCountCountsTheFiveMenusButNotTheText() {
        XCTAssertEqual(OverviewFilter().menuCount, 0)
        XCTAssertEqual(OverviewFilter(text: "login").menuCount, 0)
        var f = OverviewFilter(status: "open", labelID: label, text: "x")
        XCTAssertEqual(f.menuCount, 2)
        f.who = .nobody; f.milestoneID = milestone; f.due = .week
        XCTAssertEqual(f.menuCount, 5)
    }

    func testResponsibility() {
        var f = OverviewFilter()
        f.who = .mine
        XCTAssertTrue(matches(f, facts(assignee: me)))
        XCTAssertFalse(matches(f, facts(assignee: other)))
        XCTAssertFalse(matches(f, facts()))
        f.who = .nobody
        XCTAssertTrue(matches(f, facts()))
        XCTAssertFalse(matches(f, facts(assignee: other)))
        XCTAssertFalse(matches(f, facts(agent: "Claude")), "an agent works on it, so it is not nobody's")
        f.who = .person(other)
        XCTAssertTrue(matches(f, facts(assignee: other)))
        XCTAssertFalse(matches(f, facts(assignee: me)))
        f.who = .agent("Claude")
        XCTAssertTrue(matches(f, facts(agent: "Claude")))
        XCTAssertFalse(matches(f, facts(agent: "Codex")))
    }

    func testStatusLabelAndMilestone() {
        XCTAssertTrue(matches(OverviewFilter(status: "in_review"), facts(status: "in_review")))
        XCTAssertFalse(matches(OverviewFilter(status: "in_review"), facts(status: "open")))
        XCTAssertTrue(matches(OverviewFilter(labelID: label), facts(labels: [label])))
        XCTAssertFalse(matches(OverviewFilter(labelID: label), facts()))
        let id = UUID()
        XCTAssertTrue(matches(OverviewFilter(milestoneID: milestone), facts(id), milestoneTasks: [id]))
        XCTAssertFalse(matches(OverviewFilter(milestoneID: milestone), facts(id), milestoneTasks: []))
    }

    func testDue() {
        func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
        let yesterday = facts(due: at("2026-12-06T10:00:00Z")), laterToday = facts(due: at("2026-12-07T18:00:00Z"))
        let inSix = facts(due: at("2026-12-13T10:00:00Z")), inTen = facts(due: at("2026-12-17T10:00:00Z")), none = facts()
        func hits(_ due: OverviewFilter.Due) -> [Bool] {
            [yesterday, laterToday, inSix, inTen, none].map { matches(OverviewFilter(due: due), $0) }
        }
        XCTAssertEqual(hits(.overdue), [true, false, false, false, false])
        XCTAssertEqual(hits(.today), [false, true, false, false, false])
        XCTAssertEqual(hits(.week), [false, true, true, false, false])
        XCTAssertEqual(hits(.none), [false, false, false, false, true])
    }

    func testTextSearchesTitleDescriptionAndProjectLiterally() {
        let f = facts(text: ["Überschrift", "Beschreibung mit 100% Rabatt", "Website"])
        XCTAssertTrue(matches(OverviewFilter(text: "überschrift"), f))
        XCTAssertTrue(matches(OverviewFilter(text: " 100% "), f))
        XCTAssertTrue(matches(OverviewFilter(text: "webs"), f))
        XCTAssertFalse(matches(OverviewFilter(text: "fehlt"), f))
        XCTAssertFalse(matches(OverviewFilter(text: "Überschrift Beschreibung"), f), "one literal substring, as the server searches")
    }

    func testDimensionsCombineWithAnd() {
        var f = OverviewFilter(status: "open", labelID: label, text: "Titel")
        f.who = .mine
        XCTAssertTrue(matches(f, facts(assignee: me, labels: [label])))
        XCTAssertFalse(matches(f, facts(assignee: me, labels: [])))
        XCTAssertFalse(matches(f, facts(assignee: other, labels: [label])))
        XCTAssertTrue(f.isActive)
    }

    // MARK: Lanes

    private func card(_ id: UUID, title: String, status: String, lane: String) -> String {
        """
        {"task":{"id":"\(id.uuidString)","title":"\(title)","status":"\(status)","version":1},
         "project":{"id":"\(UUID().uuidString)","name":"P"},"kind":"task","isFeature":false,"lane":"\(lane)",
         "progress":{"percent":0,"source":"none","subtasksDone":0,"subtasksTotal":0,"criteriaDone":0,"criteriaTotal":0},
         "openQuestionCount":0,"questions":[],"blockedBy":[],"builds":[],"buildCount":0,"priority":0,"subtasks":[]}
        """
    }

    func testLanesKeepTheirOrderAndCountOnlyHits() throws {
        let hit = UUID(), miss = UUID()
        let json = """
        [{"key":"ready","title":"Bereit","count":7,"truncated":true,"cards":[\(card(hit, title: "Login", status: "open", lane: "ready")),\(card(miss, title: "Export", status: "open", lane: "ready"))]},
         {"key":"done","title":"Fertig","count":0,"truncated":false,"cards":[]}]
        """
        let lanes = try JSONDecoder().decode([CommandLaneColumn].self, from: Data(json.utf8))
        let out = lanes.filtered { $0.task.title == "Login" }
        XCTAssertEqual(out.map(\.key), ["ready", "done"])
        XCTAssertEqual(out[0].cards.map(\.id), [hit])
        XCTAssertEqual(out[0].count, 1)
        XCTAssertTrue(out[0].truncated, "the lane was not complete, the note stays")
    }

    // MARK: Saved filters

    /// Same keys and values as the web app (contracts/discovery.yaml 1.2.0, `overviewFilter.ts`).
    func testSavingKeepsEveryDimension() throws {
        let project = UUID(), person = UUID()
        let f = OverviewFilter(who: .mine, status: "open", labelID: label, milestoneID: milestone, due: .today, text: " Login ")
        let saved = try XCTUnwrap(f.savableCriteria(projectID: project))
        XCTAssertEqual(saved, SavedFilterCriteria(q: "Login", projectID: project, labelID: label, status: "open",
                                                  assignee: "me", milestoneID: milestone, due: "today"))
        XCTAssertEqual(OverviewFilter(saved), OverviewFilter(who: .mine, status: "open", labelID: label, milestoneID: milestone,
                                                             due: .today, text: "Login"))
        for (who, assignee) in [(OverviewFilter.Who.nobody, "none"), (.person(person), person.uuidString), (.agent("Claude"), "Claude")] {
            XCTAssertEqual(OverviewFilter(who: who).savableCriteria(projectID: project)?.assignee, assignee)
            XCTAssertEqual(OverviewFilter(SavedFilterCriteria(assignee: assignee)).who, who)
        }
        XCTAssertEqual(OverviewFilter(due: .week).savableCriteria(projectID: project)?.due, "week", "a single menu is enough")
        XCTAssertNil(OverviewFilter(text: "  ").savableCriteria(projectID: project), "nothing set")
    }

    // MARK: Speed

    /// A large project (5000 loaded cards) filters well within a frame budget of a few frames, without any request.
    func testLargeProjectFiltersFast() {
        let all = (0..<5000).map { i in
            facts(assignee: i % 3 == 0 ? me : nil, status: i % 2 == 0 ? "open" : "done", labels: i % 5 == 0 ? [label] : [],
                  due: i % 4 == 0 ? now : nil, text: ["Karte \(i)", String(repeating: "Beschreibung ", count: 20), "Projekt"])
        }
        var f = OverviewFilter(status: "open", labelID: label, text: "karte")
        f.who = .mine
        let start = Date()
        let hits = all.filter { matches(f, $0) }
        let seconds = Date().timeIntervalSince(start)
        print("OVERVIEW_FILTER_5000 \(hits.count) hits in \(Int(seconds * 1000)) ms")
        XCTAssertEqual(hits.count, 167)
        XCTAssertLessThan(seconds, 0.25)
    }
}

final class SavedFilterAPITests: XCTestCase {
    private var client: APIClient!

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let store = InMemoryTokenStore()
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    func testListCreateDelete() async throws {
        let id = UUID(), project = UUID()
        MockURLProtocol.handler = { _ in (200, Data(#"{"items":[{"id":"\#(id.uuidString)","name":"Mein","version":1,"criteria":{"q":"x","status":"open"}}]}"#.utf8)) }
        let list = try await client.savedFilters()
        XCTAssertEqual(list, [SavedFilter(id: id, name: "Mein", version: 1, criteria: .init(q: "x", status: "open"))])
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/filters")

        MockURLProtocol.handler = { _ in (200, Data(#"{"id":"\#(id.uuidString)","name":"Neu","version":1,"criteria":{"projectID":"\#(project.uuidString)"}}"#.utf8)) }
        let created = try await client.createFilter(name: "Neu", criteria: .init(projectID: project))
        XCTAssertEqual(created.criteria.projectID, project)
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "POST")

        MockURLProtocol.handler = { _ in (204, Data()) }
        try await client.deleteFilter(id)
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "DELETE")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/filters/\(id.uuidString)")
    }

    func testUpdateKeepsWhatIsNotChangedAndResultsAreAsked() async throws {
        let id = UUID()
        let filter = SavedFilter(id: id, name: "Alt", version: 3, criteria: .init(q: "x", due: "week"))
        MockURLProtocol.handler = { _ in (200, Data(#"{"id":"\#(id.uuidString)","name":"Neu","version":4,"criteria":{"q":"x","due":"week"}}"#.utf8)) }
        let renamed = try await client.updateFilter(filter, name: "Neu")
        XCTAssertEqual(renamed.version, 4)
        XCTAssertEqual(MockURLProtocol.seen.last?.httpMethod, "PATCH")
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/filters/\(id.uuidString)")

        MockURLProtocol.handler = { _ in (200, Data(#"{"items":[]}"#.utf8)) }
        let page = try await client.filterResults(id, timeZone: TimeZone(identifier: "Europe/Berlin")!)
        XCTAssertTrue(page.items.isEmpty)
        XCTAssertEqual(MockURLProtocol.seen.last?.url?.path, "/v1/filters/\(id.uuidString)/results")
    }
}
