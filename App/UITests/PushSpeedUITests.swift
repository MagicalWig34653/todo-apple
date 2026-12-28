import XCTest

/// Card C7C51871: seconds from a tapped question notification to the question on screen, with the app open, in the
/// background and quit, over `scripts/selection-proxy.py` with 0.3 s and 2 s of added delay per request. The app itself
/// takes the time (`PushTiming`). Run with
/// `TEST_RUNNER_TODO_UITEST_SPEED=1 TEST_RUNNER_TODO_TOUR_OUT=<dir> scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/PushSpeedUITests`;
/// `TEST_RUNNER_TODO_SPEED_LIMITS=0` only measures (the build before the change), `TEST_RUNNER_TODO_SPEED_KIND=review` taps a
/// review instead of a question, `TEST_RUNNER_TODO_SPEED_RUNS` repeats each case. Each line also names when the
/// notification's own text stood on the card.
final class PushSpeedUITests: XCTestCase {
    private enum Scenario: String, CaseIterable {
        /// The banner came while the app was open (its card can be fetched ahead), tapped a few seconds later.
        case openAfterBanner = "App offen, Banner angetippt"
        /// Nothing about the question is on the device.
        case openUnknown = "App offen, Frage noch unbekannt"
        case background = "App im Hintergrund, Frage noch unbekannt"
        /// The app was quit after the banner had arrived earlier.
        case quitKnown = "App beendet, Frage schon auf dem Gerät"
        case quitUnknown = "App beendet, Frage noch unbekannt"
        /// The card's project is new: the device has never synced it.
        case quitUnknownProject = "App beendet, Projekt noch unbekannt"
        /// Quit, the question on the device, and no server: what is readable comes from the device alone.
        case quitKnownOffline = "App beendet, ohne Netz, Frage auf dem Gerät"

        /// Upper limit in seconds with `delay` seconds added per request. The measured values include the sheet's own
        /// animation and, for a quit app, the process start on a busy simulator; the limits leave room for both and are
        /// still under what the build before took with 2 s (3.0 s after a banner, 4.4 s in the background, 5.0 s quit).
        func limit(_ delay: Double) -> Double {
            switch self {
            case .openAfterBanner: 1.0
            case .openUnknown, .background: delay + 1.0
            case .quitKnown, .quitKnownOffline: 3.0
            case .quitUnknown, .quitUnknownProject: delay + 3.5
            }
        }
    }

    private var server = "", token = "", proxy = ""
    private var notice: Double?
    private var kind: String { ProcessInfo.processInfo.environment["TODO_SPEED_KIND"] ?? "question" }

    override func setUpWithError() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_SPEED"] == "1", let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"],
              let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("needs TODO_UITEST_SPEED=1 (run through scripts/ui-tests.sh)")
        }
        self.server = server; self.token = token; self.proxy = proxy
        try control([:])
    }

    override func tearDown() {
        if !proxy.isEmpty { try? control([:]) }
    }

    func testTapToReadableQuestion() throws {
        let env = ProcessInfo.processInfo.environment
        var lines: [String] = []
        for delay in env["TODO_SPEED_DELAY"].flatMap(Double.init).map({ [$0] }) ?? [0.3, 2.0] {
            for scenario in Scenario.allCases where env["TODO_SPEED_CASES"]?.contains("\(scenario)") ?? true {
              for _ in 0..<(env["TODO_SPEED_RUNS"].flatMap(Int.init) ?? 1) {
                notice = nil
                let seconds = try measure(scenario, delay: delay)
                let shown = seconds.map { String(format: "%.2f s", $0) } ?? "nicht sichtbar"
                let early = notice.map { String(format: "%.2f s", $0) } ?? "-"
                lines.append(String(format: "Verzögerung %.1f s | %@ | %@ | Mitteilungstext %@", delay, scenario.rawValue, shown, early))
                print(lines.last!)
                if let out = env["TODO_TOUR_OUT"], !out.isEmpty {
                    try lines.filter { $0.contains(String(format: "%.1f s |", delay)) }.joined(separator: "\n").write(toFile: out + "/timings-push-\(delay).txt", atomically: true, encoding: .utf8)
                }
                if env["TODO_SPEED_LIMITS"] != "0" {
                    let value = try XCTUnwrap(seconds, "\(scenario.rawValue): question on screen")
                    XCTAssertLessThan(value, scenario.limit(delay), "\(scenario.rawValue) at \(delay) s delay")
                }
              }
            }
        }
    }

    /// Pictures before the tap, while the rest of the card is still on the way and after, light and dark.
    func testPicturesOfATappedQuestionWhileItLoads() throws {
        let out = try XCTUnwrap(ProcessInfo.processInfo.environment["TODO_TOUR_OUT"])
        for dark in [false, true] {
            try control([:])
            let timing = NSTemporaryDirectory() + "timing-\(UUID().uuidString).txt"
            let app = launch(try questionPayload(), timing: timing, extra: ["TODO_DEBUG_DELIVER_DELAY": "12"],
                             arguments: ["-appearance.colorScheme", dark ? "dark" : "light"])
            func shoot(_ state: String) throws {
                try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/state-\(state)-\(dark ? "dark" : "light").png"))
            }
            Thread.sleep(forTimeInterval: 9)
            try shoot("before")
            try control(["all": ["delay": 4.0]])
            let start = Date()
            while !FileManager.default.fileExists(atPath: timing), Date().timeIntervalSince(start) < 30 { Thread.sleep(forTimeInterval: 0.2) }
            Thread.sleep(forTimeInterval: 1)
            try shoot("during")
            Thread.sleep(forTimeInterval: 12)
            try shoot("after")
            app.terminate()
        }
    }

    private func measure(_ scenario: Scenario, delay: Double) throws -> Double? {
        try control([:])
        let timing = NSTemporaryDirectory() + "timing-\(UUID().uuidString).txt"
        let payload = scenario == .quitUnknownProject ? "" : try questionPayload()
        let slow: [String: Any] = ["all": ["delay": delay]]
        let name = "tap-\(scenario)-\(delay)s"
        switch scenario {
        case .quitUnknownProject:
            // A first run fills the cache without a tap; the project of the question is created after it was quit.
            let first = launch(try questionPayload(), timing: timing, extra: ["TODO_DEBUG_DELIVER_DELAY": "4", "TODO_DEBUG_DELIVER_ONLY": "willPresent"])
            Thread.sleep(forTimeInterval: 9)
            first.terminate()
            let late = try questionPayload(newProject: true)
            try control(slow)
            let app = launch(late, timing: timing,
                             extra: ["TODO_DEBUG_DELIVER_DELAY": "0", "TODO_DEBUG_KEEP_CACHE": "1"])
            return read(timing, app: app, name: name)
        case .openAfterBanner, .openUnknown:
            var extra = ["TODO_DEBUG_DELIVER_DELAY": "14"]
            if scenario == .openAfterBanner { extra["TODO_DEBUG_DELIVER_TAP_AFTER"] = "8" }
            let app = launch(payload, timing: timing, extra: extra)
            Thread.sleep(forTimeInterval: 9)  // signed in, first sync and fetching ahead are through
            try control(slow)
            return read(timing, app: app, name: name)
        case .background:
            let app = launch(payload, timing: timing, extra: ["TODO_DEBUG_DELIVER_DELAY": "20"])
            let launched = Date()
            Thread.sleep(forTimeInterval: 9)
            try control(slow)
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: max(0, 19 - Date().timeIntervalSince(launched)))
            app.activate()
            return read(timing, app: app, name: name)
        case .quitKnown, .quitUnknown, .quitKnownOffline:
            if scenario != .quitUnknown {
                let first = launch(payload, timing: timing, extra: ["TODO_DEBUG_DELIVER_DELAY": "4", "TODO_DEBUG_DELIVER_ONLY": "willPresent"])
                Thread.sleep(forTimeInterval: 12)
                first.terminate()
            }
            try control(scenario == .quitKnownOffline ? ["all": ["drop": true]] : slow)
            var extra = ["TODO_DEBUG_DELIVER_DELAY": "0"]
            if scenario != .quitUnknown { extra["TODO_DEBUG_KEEP_CACHE"] = "1" }
            return read(timing, app: launch(payload, timing: timing, extra: extra), name: name)
        }
    }

    private func launch(_ payload: String, timing: String, extra: [String: String], arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "1"] + arguments
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_DELIVER_RESPONSE"] = payload
        app.launchEnvironment["TODO_DEBUG_DELIVER_ONLY"] = "didReceive"
        app.launchEnvironment["TODO_DEBUG_TIMING_FILE"] = timing
        for (key, value) in extra { app.launchEnvironment[key] = value }
        app.launch()
        return app
    }

    /// The time the app wrote, or nil if the question did not come on screen within a minute. A picture shows what stood.
    private func read(_ file: String, app: XCUIApplication, name: String) -> Double? {
        defer { app.terminate() }
        let start = Date()
        while Date().timeIntervalSince(start) < 60 {
            if let text = try? String(contentsOfFile: file, encoding: .utf8), let value = Double(text.split(separator: "\n").first ?? "") {
                // What the person sees a second later, for the card.
                if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty {
                    Thread.sleep(forTimeInterval: 1)
                    try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out + "/\(name).png"))
                }
                notice = (try? String(contentsOfFile: file + ".notice", encoding: .utf8)).flatMap { Double($0.trimmingCharacters(in: .newlines)) }
                return value
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        notice = (try? String(contentsOfFile: file + ".notice", encoding: .utf8)).flatMap { Double($0.trimmingCharacters(in: .newlines)) }
        add(XCTAttachment(screenshot: app.screenshot()))
        return nil
    }

    /// A card of its own with an open question, asked just now: nothing on the device knows it.
    private func questionPayload(newProject: Bool = false) throws -> String {
        let project: [String: Any]
        if newProject {
            project = try XCTUnwrap(request("POST", "/v1/projects", ["name": "Neu \(UUID().uuidString.prefix(4))"]) as? [String: Any])
        } else {
            let projects = try XCTUnwrap(request("GET", "/v1/projects") as? [[String: Any]])
            project = try XCTUnwrap(projects.first { ($0["name"] as? String) == "Umzug" } ?? projects.first)
        }
        let projectID = try XCTUnwrap(project["id"] as? String)
        let task = try XCTUnwrap(request("POST", "/v1/tasks", ["projectID": projectID, "title": "Transporter mieten"]) as? [String: Any])
        let taskID = try XCTUnwrap(task["id"] as? String)
        let review = kind == "review"
        let text = review ? "Angebot für den Transporter liegt bereit. Bitte prüfen." : "Welchen Wagen soll ich reservieren?"
        let asked = try XCTUnwrap(request("POST", "/v1/tasks/\(taskID.lowercased())/\(review ? "review" : "questions")",
                                          review ? ["summary": text, "agentName": "Claude"] : ["prompt": text, "options": ["Den kleinen", "Den großen"]]) as? [String: Any])
        let questionID = try XCTUnwrap(asked["id"] as? String)
        let title = (review ? "Review: " : "Rückfrage: ") + "Transporter mieten"
        return """
        {"aps":{"alert":{"title":"\(title)","body":"\(text)"},"category":"\(review ? "TODO_REVIEW" : "TODO_QUESTION")","thread-id":"\(projectID.uppercased())"},\
        "kind":"\(kind)","taskID":"\(taskID.uppercased())","projectID":"\(projectID.uppercased())","subjectID":"\(questionID.uppercased())"}
        """
    }

    private func control(_ rules: [String: Any]) throws { _ = try send(proxy, "POST", "/__control", rules) }
    private func request(_ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> Any { try send(server, method, path, body) }

    private func send(_ base: String, _ method: String, _ path: String, _ body: [String: Any]? = nil) throws -> Any {
        var request = URLRequest(url: try XCTUnwrap(URL(string: base + path)))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let done = expectation(description: "\(method) \(path)")
        nonisolated(unsafe) var answer = Data()
        nonisolated(unsafe) var status = 0
        URLSession.shared.dataTask(with: request) { data, response, _ in
            answer = data ?? Data(); status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 30)
        XCTAssertTrue((200..<300).contains(status), "\(method) \(path): \(status) \(String(decoding: answer, as: UTF8.self))")
        return (try? JSONSerialization.jsonObject(with: answer)) ?? [:]
    }
}
