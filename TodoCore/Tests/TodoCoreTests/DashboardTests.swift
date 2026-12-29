import XCTest
@testable import TodoCore

/// The start page (card 0D43EA32): the same rules as `web/src/lib/dashboard.ts`, `dotMeter.ts`, `ui/dot-display/matrix.ts`
/// and `pipelineOverview.ts`.
final class DashboardTests: XCTestCase {
    func testDefaultLayoutAndStoredLayoutMerge() {
        XCTAssertEqual(DashboardLayout.standard.map(\.id), [.openTasks, .projects, .forYou, .nextDone, .dueThisWeek, .activity, .utilization, .flow])
        XCTAssertEqual(DashboardLayout.standard.map(\.size), [.large, .medium, .small, .small, .small, .small, .small, .large])
        let merged = DashboardLayout.merge([
            StoredWidget(id: "flow", visible: false, size: "medium"), StoredWidget(id: "greeting", visible: true, size: "large"),
            StoredWidget(id: "projects", visible: true, size: "huge"), StoredWidget(id: "flow", visible: true, size: "large"),
        ])
        XCTAssertEqual(merged.map(\.id), [.flow, .projects, .openTasks, .forYou, .nextDone, .dueThisWeek, .activity, .utilization])
        XCTAssertEqual(merged[0], WidgetPlacement(id: .flow, visible: false, size: .medium))
        XCTAssertEqual(merged[1].size, .small, "an unknown size is small")
        XCTAssertEqual(DashboardLayout.merge(nil), DashboardLayout.standard)
    }

    func testMoveResizeToggle() {
        let layout = DashboardLayout.standard
        XCTAssertEqual(DashboardLayout.move(layout, .projects, by: -1).map(\.id).prefix(2), [.projects, .openTasks])
        XCTAssertEqual(DashboardLayout.move(layout, .openTasks, by: -1), layout)
        XCTAssertEqual(DashboardLayout.move(layout, .flow, by: 1), layout)
        XCTAssertEqual(DashboardLayout.resize(layout, .flow, to: .small).last?.size, .small)
        XCTAssertEqual(DashboardLayout.toggle(layout, .openTasks).first?.visible, false)
    }

    func testDoneHistoryPerRange() {
        var perDay = [Int](repeating: 0, count: 364)
        perDay[363] = 3; perDay[357] = 2; perDay[356] = 1; perDay[350] = 3
        let week = DashboardChart(perDay: perDay, latePerDay: [], plannedPerDay: [], range: .week, today: Date())
        XCTAssertEqual(week.series, [2, 0, 0, 0, 0, 0, 3])
        XCTAssertEqual(week.total, 5)
        XCTAssertEqual(week.change, 25, "5 against 4 the week before")
        XCTAssertEqual(week.late, [])
        XCTAssertEqual(week.planned, [])
        let year = DashboardChart(perDay: perDay, latePerDay: perDay, plannedPerDay: Array(repeating: 1, count: 60), range: .year, today: Date())
        XCTAssertEqual(year.series.count, 52)
        XCTAssertEqual(year.total, 9)
        XCTAssertNil(year.change)
        XCTAssertEqual(year.late.count, 52)
        XCTAssertEqual(year.planned, Array(repeating: 7, count: 8))
        XCTAssertEqual(DashboardChart(perDay: [], latePerDay: [], plannedPerDay: [], range: .month, today: Date()).labels, [])
    }

    func testAxisDatesEvenlySpread() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12)))
        let chart = DashboardChart(perDay: Array(repeating: 1, count: 14), latePerDay: [], plannedPerDay: Array(repeating: 0, count: 3),
                                   range: .week, today: today, calendar: calendar)
        XCTAssertEqual(chart.labels, ["20. Dez.", "23. Dez.", "26. Dez.", "29. Dez."])
    }

    func testDotGeometry() {
        XCTAssertEqual(DotMatrix.columnValues([0, 1, 22], columns: 3), [0, 1, 11])
        XCTAssertEqual(DotMatrix.columnValues([3, 9], columns: 1), [9], "a column shows the highest it stands for")
        XCTAssertEqual(DotMatrix.radius(row: 0, value: 2), 4.6)
        XCTAssertEqual(DotMatrix.radius(row: 2, value: 2), 2)
        XCTAssertEqual(DotMatrix.radius(row: 3, value: 2), 1)
        XCTAssertEqual(DotMatrix.plannedFrom(done: 30, planned: 10, columns: 24), 18)
        XCTAssertEqual(DotMatrix.plannedFrom(done: 30, planned: 0, columns: 24), 24)
        XCTAssertEqual(DotMatrix.filledDots(percent: 0, total: 20), 0)
        XCTAssertEqual(DotMatrix.filledDots(percent: 1, total: 20), 1)
        XCTAssertEqual(DotMatrix.filledDots(percent: 99, total: 20), 19)
        XCTAssertEqual(DotMatrix.filledDots(percent: 100, total: 20), 20)
    }

    func testPipelineStations() throws {
        let me = "11111111-1111-1111-1111-111111111111"
        let json = """
        {"snapshot":{"seats":[
          {"id":"claude-1","kind":"claude","state":"running","project":"P","card":"A"},
          {"id":"claude-2","kind":"claude","state":"running","project":"P","card":"B","waitingFor":{"personID":"\(me)"}},
          {"id":"claude-3","kind":"claude","state":"free"},
          {"id":"sofort","kind":"instant","state":"free"},
          {"id":"codex-1","kind":"codex","state":"blocked"}],
         "queue":[{"id":"f1","type":"folge","project":"P","card":"C"},{"id":"f2","type":"pruefung","project":"P","card":"D","station":{"id":"merge"}},
                  {"id":"f3","type":"wartet","project":"P","card":"E"},{"id":"f4","type":"folge","project":"P","card":"A"}],
         "releases":[{"project":"P","pending":{"version":"1"}},{"project":"Q","published":{"version":"2"}}],
         "deployments":[{"project":"P","target":"prod","next":{"personID":"\(me)","text":"go"}},{"project":"P","target":"test"}]},
         "shared":[]}
        """
        let seats = try DashboardSeats.decode(Data(json.utf8))
        let flow = seats.flow(userID: UUID(uuidString: me))
        XCTAssertEqual(PipelineStation.allCases.map { flow.count($0) }, [1, 2, 1, 0, 0, 1, 1, 1])
        XCTAssertEqual(flow.mine, 3, "the waiting seat, the queue entry that waits and the next step of the deployment")
        XCTAssertEqual(seats.use, DashboardSeats.Use(running: 2, total: 4), "the instant seat is not counted")
        XCTAssertNil(try DashboardSeats.decode(Data(#"{"snapshot":null,"shared":[]}"#.utf8)).use)
    }

    func testNumbersAndPreferences() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let client = APIClient(baseURL: URL(string: "http://localhost:1")!, session: URLSession(configuration: config), tokenStore: InMemoryTokenStore())
        var seen: [(String, String, [String: Any]?)] = []
        MockURLProtocol.handler = { request in
            var body = request.httpBody
            if body == nil, let stream = request.httpBodyStream {
                stream.open(); defer { stream.close() }
                var data = Data(); var buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(buffer, count: n) }
                body = data
            }
            seen.append((request.httpMethod ?? "", request.url?.query ?? "", body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }))
            if request.url?.path.hasSuffix("command-center") == true {
                return (200, Data(#"{"summary":{"activeAgents":2,"concerningByProject":[{"projectID":"22222222-2222-2222-2222-222222222222","questions":1,"reviews":0,"blocking":0}],"dashboard":{"open":3,"inProgress":1,"done":2,"overdue":1,"nextOpen":[],"projects":[{"projectID":"22222222-2222-2222-2222-222222222222","name":"Garten","done":2,"total":5,"onSchedule":false,"stale":false,"daysLate":2}],"dueThisWeek":{"total":0,"tasks":[]},"nextMilestone":null}}}"#.utf8))
            }
            return (200, Data(#"{"version":2,"revision":1,"appearance":{"colorScheme":"dark","accent":"blue","glow":"subtle"},"dashboard":{"widgets":[{"id":"flow","visible":false,"size":"small"}]}}"#.utf8))
        }
        defer { MockURLProtocol.handler = nil }
        let center = try await client.dashboardCenter(timeZone: TimeZone(identifier: "Europe/Berlin")!)
        XCTAssertEqual(center.activeAgents, 2)
        XCTAssertEqual(center.waitingProjects.count, 1)
        XCTAssertEqual(center.numbers?.projects.first?.daysLate, 2)
        XCTAssertEqual(center.numbers?.donePerDay, [Int](), "an older server sends no history")
        XCTAssertTrue(seen[0].1.contains("dashboard=true"))
        XCTAssertTrue(seen[0].1.contains("timeZone=Europe/Berlin"))

        let layout = try await client.dashboardLayout()
        XCTAssertEqual(layout.first, WidgetPlacement(id: .flow, visible: false, size: .small))
        try await client.saveDashboardLayout(layout)
        let put = try XCTUnwrap(seen.last)
        XCTAssertEqual(put.0, "PUT")
        XCTAssertEqual(put.2?["version"] as? Int, 2)
        XCTAssertEqual((put.2?["appearance"] as? [String: Any])?["colorScheme"] as? String, "dark", "the look is read fresh, never overwritten")
        XCTAssertEqual(((put.2?["dashboard"] as? [String: Any])?["widgets"] as? [[String: Any]])?.count, 8)
    }
}
