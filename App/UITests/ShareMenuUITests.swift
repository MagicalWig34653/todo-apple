import Network
import XCTest

/// Card 2ED1127F: "Teilen" in Safari or Photos makes a Todolino task. Real extension, real local server, run through
/// `scripts/ui-tests.sh`; the loopback proxy fails the sync push for the run without a connection.
final class ShareMenuUITests: XCTestCase {
    private var app: XCUIApplication!
    private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    private let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
    private var proxy = "", helper = "", server = "", token = ""
    private var out: String?
    private var page: PageServer!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"],
              let helper = env["TODO_UITEST_HELPER"], let server = env["TODO_UITEST_SERVER"]
        else { throw XCTSkip("run through scripts/ui-tests.sh") }
        self.proxy = proxy; self.helper = helper; self.server = server; self.token = token; out = env["TODO_TOUR_OUT"]
        page = try PageServer(port: 28099)
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "inbox"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "YES"]
    }

    override func tearDown() {
        page?.stop()
        if !proxy.isEmpty { try? call(proxy + "/__control", body: "{}"); try? call(helper + "/appearance/light") }
    }

    /// Signs the app in, so the extension knows the account and its projects.
    private func signIn() {
        app.launch()
        XCTAssertTrue(app.buttons["quickAddButton"].waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 3)
    }

    func testSharePageFromSafariIntoAProject() throws {
        try call(helper + "/appearance/light")
        signIn()
        let title = "Angebot Dachrinne"
        openShareSheet(title: title)
        let project = try XCTUnwrap(try projects().first { $0.name != "Eingang" }, "seeded project")
        chooseProject(project.name)
        XCTAssertFalse(safari.datePickers.firstMatch.exists, "a date is shown although none was chosen")
        Thread.sleep(forTimeInterval: 2)
        shot("teilen-formular-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("teilen-formular-dunkel")
        try call(helper + "/appearance/light")
        safari.buttons["shareSave"].tap()
        XCTAssertTrue(safari.staticTexts["shareResult"].waitForExistence(timeout: 30))
        shot("teilen-gespeichert-hell")
        let task = try XCTUnwrap(waitForTask(title), "task not on the server")
        XCTAssertEqual(task.projectID, project.id)
        XCTAssertTrue(task.description?.contains("http://127.0.0.1:28099") == true, task.description ?? "no description")
        app.terminate()
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "project:\(project.name)"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            .waitForExistence(timeout: 60), "task not on the board")
        Thread.sleep(forTimeInterval: 2)
        shot("board-hell")
    }

    func testShareWithoutConnectionIsSentLater() throws {
        try call(helper + "/appearance/light")
        signIn()
        app.terminate()
        try call(proxy + "/__control", body: #"{"mutations":{"status":503}}"#)
        let title = "Rückruf Heizung"
        openShareSheet(title: title)
        safari.buttons["shareSave"].tap()
        let result = safari.staticTexts["shareResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 40))
        XCTAssertTrue(result.label.contains("Gemerkt"), result.label)
        shot("offline-gemerkt-hell")
        safari.buttons["shareClose"].tap()
        XCTAssertNil(try tasks().first { $0.title == title })
        app.launch()
        let banner = app.buttons["shareQueueBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 60), "nothing shown as waiting")
        XCTAssertGreaterThanOrEqual(app.buttons["accountMenu"].frame.minY, banner.frame.maxY, "banner covers the navigation bar")
        XCTAssertFalse(app.staticTexts["Änderungen warten auf Übertragung"].exists, "shared item counted twice")
        shot("offline-wartet-hell")
        banner.tap()
        XCTAssertTrue(app.staticTexts["Wartet auf Netz"].waitForExistence(timeout: 10))
        shot("offline-liste-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("offline-liste-dunkel")
        try call(helper + "/appearance/light")
        app.buttons["Fertig"].tap()
        try call(proxy + "/__control", body: "{}")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 60), "still waiting")
        XCTAssertEqual(try tasks().filter { $0.title == title }.count, 1)
        shot("offline-nachgesendet-hell")
    }

    func testSharePhotoFromPhotosAttachesIt() throws {
        try call(helper + "/appearance/light")
        signIn()
        photos.launch()
        for label in ["Fortfahren", "Continue", "Weiter"] where photos.buttons[label].waitForExistence(timeout: 3) { photos.buttons[label].tap() }
        // The thumbnails of the library grid; other images on the screen are chrome.
        let picture = photos.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 30), photos.debugDescription)
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let share = photos.buttons.matching(NSPredicate(format: "label == 'Teilen' OR label == 'Share'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 15), photos.debugDescription)
        share.tap()
        chooseTodolino(in: photos)
        let save = photos.buttons["shareSave"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), photos.debugDescription)
        let title = try XCTUnwrap(photos.textViews["shareTitle"].exists ? photos.textViews["shareTitle"].value as? String
            : photos.textFields["shareTitle"].value as? String)
        shot("foto-formular-hell")
        save.tap()
        XCTAssertTrue(photos.staticTexts["shareResult"].waitForExistence(timeout: 60))
        let task = try XCTUnwrap(waitForTask(title), "task not on the server")
        let files: [Attachment] = try get("/v1/tasks/\(task.id)/attachments")
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(files.first?.status, "complete")
        app.terminate()
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "task:\(title)"
        app.launch()
        Thread.sleep(forTimeInterval: 8)
        shot("foto-karte-hell")
    }

    // MARK: Safari and the share sheet

    private func openShareSheet(title: String) {
        page.title = title
        safari.launch()
        safari.open(URL(string: "http://127.0.0.1:28099/")!)
        XCTAssertTrue(safari.staticTexts[title].waitForExistence(timeout: 40), safari.debugDescription)
        let share = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Teilen' OR label == 'Share'")).firstMatch
        if !share.waitForExistence(timeout: 5) {
            // Compact layout: the share entry sits in the page menu.
            let more = safari.buttons.matching(NSPredicate(format: "identifier == 'MoreMenuButton' OR label == 'Mehr' OR label == 'More'")).firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 10), safari.debugDescription)
            more.tap()
            XCTAssertTrue(share.waitForExistence(timeout: 10), safari.debugDescription)
        }
        share.tap()
        chooseTodolino(in: safari)
        XCTAssertTrue(safari.buttons["shareSave"].waitForExistence(timeout: 30), safari.debugDescription)
    }

    private func chooseTodolino(in host: XCUIApplication) {
        let entry = host.cells.matching(NSPredicate(format: "label CONTAINS 'Todolino'")).firstMatch
        if !entry.waitForExistence(timeout: 15) {
            // Not in the first row yet: swipe the app row to its end and open "Mehr".
            let row = host.cells.firstMatch
            for _ in 0..<4 where !entry.exists { row.swipeLeft() }
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 10), host.debugDescription)
        shot("teilen-menue-hell")
        entry.tap()
    }

    private func chooseProject(_ name: String) {
        let row = safari.buttons["shareProject"]
        for _ in 0..<4 where !(row.exists && row.isHittable) { safari.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 10), safari.debugDescription)
        row.tap()
        let choice = safari.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10), safari.debugDescription)
        choice.tap()
    }

    // MARK: server

    private struct Project: Decodable { let id: String; let name: String }
    private struct Task_: Decodable { let id: String; let title: String; let projectID: String; let description: String? }
    private struct Attachment: Decodable { let status: String }

    private func projects() throws -> [Project] { try get("/v1/projects") }
    private func tasks() throws -> [Task_] { try projects().flatMap { try get("/v1/tasks?projectID=\($0.id)") as [Task_] } }

    private func waitForTask(_ title: String) -> Task_? {
        for _ in 0..<20 {
            if let task = try? tasks().first(where: { $0.title == title }) { return task }
            Thread.sleep(forTimeInterval: 1)
        }
        return nil
    }

    private func get<T: Decodable>(_ path: String) throws -> T {
        var request = URLRequest(url: try XCTUnwrap(URL(string: server + path)))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try JSONDecoder().decode(T.self, from: try load(request))
    }

    @discardableResult
    private func load(_ request: URLRequest) throws -> Data {
        let done = expectation(description: request.url!.absoluteString)
        nonisolated(unsafe) var body = Data()
        URLSession.shared.dataTask(with: request) { data, _, _ in body = data ?? Data(); done.fulfill() }.resume()
        wait(for: [done], timeout: 30)
        return body
    }

    private func call(_ url: String, body: String? = nil) throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: url)))
        if let body { request.httpMethod = "POST"; request.httpBody = Data(body.utf8) }
        try load(request)
    }

    private func shot(_ name: String) {
        let image = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        if let out { try? image.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name).png")) }
    }
}

/// One web page on loopback for Safari to show (the simulator shares the Mac's loopback).
private final class PageServer: @unchecked Sendable {
    var title = ""
    private let listener: NWListener

    init(port: UInt16) throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!)
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { _, _, _, _ in
                let title = self?.title ?? ""
                let html = "<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'><title>\(title)</title><h1>\(title)</h1><p>Dachrinne an der Garage erneuern, etwa 8 Meter.</p>"
                let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n\(html)"
                connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .global())
    }

    func stop() { listener.cancel() }
}
