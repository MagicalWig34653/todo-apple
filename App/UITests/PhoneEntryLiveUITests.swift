import XCTest

/// Card 18ADA170, pictures with real content: the signed-in app against the scratch backend of scripts/ui-tests.sh, an open
/// question created over HTTP, the fixed entry above the tabs and the button on the question in "Für dich".
final class PhoneEntryLiveUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func post(_ server: String, _ token: String, _ path: String, _ body: [String: Any]) throws -> [String: Any] {
        var request = URLRequest(url: URL(string: server + path)!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        var result: Result<Data, Error> = .failure(URLError(.timedOut))
        let done = expectation(description: path)
        URLSession.shared.dataTask(with: request) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let data, (200..<300).contains(status) { result = .success(data) } else { result = .failure(error ?? URLError(.badServerResponse)) }
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
        let data = try result.get()
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testRealForYouShowsTheEntryAndTheButtonOnTheOpenQuestion() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else { throw XCTSkip("needs scripts/ui-tests.sh") }
        let project = try post(server, token, "/v1/projects", ["name": "Website"])
        let projectID = try XCTUnwrap(project["id"] as? String)
        let task = try post(server, token, "/v1/tasks", ["projectID": projectID, "title": "Startseite"])
        let taskID = try XCTUnwrap(task["id"] as? String)
        _ = try post(server, token, "/v1/tasks/\(taskID)/questions", ["prompt": "Welche Farbe bekommt der Kopf?", "options": ["Blau", "Grün"]])

        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "feed"
        app.launch()
        let entry = app.buttons["phone.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        XCTAssertLessThan(entry.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "above the tab bar")
        let talk = app.buttons["phone.entry.question"].firstMatch
        // "Für dich" builds its cards lazily: with other requests above it, the new question exists only once scrolled to.
        for _ in 0..<10 where !talk.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(talk.exists, "the open question in Für dich has its button")
        shot(app, "01-live-fuer-dich")
        var tries = 0
        while !talk.isHittable && tries < 6 { app.swipeUp(); tries += 1 }
        XCTAssertTrue(talk.isHittable)
        shot(app, "05-live-frage-mit-knopf")
    }
}
