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
        // The confirmation closes itself after a moment, so a slow machine may miss it; the server is the proof.
        if safari.staticTexts["shareResult"].waitForExistence(timeout: 30) { shot("teilen-gespeichert-hell") }
        XCTAssertTrue(safari.buttons["shareSave"].waitForNonExistence(timeout: 30), "the form is still open")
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

    /// While the shared page is read the sheet shows the shape of the form, then the form itself.
    func testReadingShowsPlaceholderRows() throws {
        try call(helper + "/appearance/light")
        app.launchEnvironment["TODO_DEBUG_SHARE_READ_DELAY"] = "12"
        signIn()
        page.title = "Angebot Garage"
        safari.launch()
        safari.open(URL(string: "http://127.0.0.1:28099/")!)
        XCTAssertTrue(safari.staticTexts["Angebot Garage"].waitForExistence(timeout: 40), safari.debugDescription)
        tapShare()
        let reading = safari.descendants(matching: .any).matching(identifier: "shareReading").firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 20), safari.debugDescription)
        shot("lesen-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("lesen-dunkel")
        try call(helper + "/appearance/light")
        XCTAssertTrue(reading.waitForNonExistence(timeout: 30), "still reading")
        XCTAssertTrue(safari.buttons["shareSave"].exists)
        safari.buttons["shareCancel"].tap()
        // The next start without the variable takes the delay away again.
        app.terminate()
        app.launchEnvironment["TODO_DEBUG_SHARE_READ_DELAY"] = nil
        signIn()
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
        // On the iPad the account menu sits in the collapsed sidebar; the bar is then told by its add button.
        let account = app.buttons["accountMenu"]
        let barButton = account.exists ? account : app.buttons["quickAddButton"].firstMatch
        XCTAssertGreaterThanOrEqual(barButton.frame.minY, banner.frame.maxY, "banner covers the navigation bar")
        XCTAssertFalse(app.staticTexts["Änderungen warten auf Übertragung"].exists, "shared item counted twice")
        shot("offline-wartet-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("offline-wartet-dunkel")
        try call(helper + "/appearance/light")
        Thread.sleep(forTimeInterval: 1)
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
        // The list without the line above it, with the task that was waiting.
        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        // The newest task stands at the end of the list.
        for _ in 0..<8 where !sent.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(sent.waitForExistence(timeout: 10), "the sent task is not in the list")
        Thread.sleep(forTimeInterval: 3)
        shot("offline-nachgesendet-hell")
    }

    func testSharePhotoFromPhotosAttachesIt() throws {
        try call(helper + "/appearance/light")
        signIn()
        sharePhoto()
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

    /// Anything that is not a photo or a PDF keeps its own bytes. Needs a GIF added to the simulator last
    /// (`simctl addmedia`), a server that takes other files, and TEST_RUNNER_TODO_UITEST_GIF=1.
    func testSharedFileOfAnotherTypeIsAttachedAsItIs() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TODO_UITEST_GIF"] == "1", "needs a GIF in Photos")
        try call(helper + "/appearance/light")
        signIn()
        sharePhoto(newest: true)
        let save = photos.buttons["shareSave"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), photos.debugDescription)
        let title = "Anleitung als Bild"
        let field = photos.textViews["shareTitle"].exists ? photos.textViews["shareTitle"] : photos.textFields["shareTitle"]
        // At the right edge, so the cursor is behind the old title and all of it is deleted.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        // A new simulator explains slide typing over the keyboard once.
        let tip = photos.buttons["Continue"]
        if tip.waitForExistence(timeout: 3) { tip.tap() }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 60) + title)
        shot("datei-formular-hell")
        save.tap()
        XCTAssertTrue(photos.staticTexts["shareResult"].waitForExistence(timeout: 60), photos.debugDescription)
        let task = try XCTUnwrap(waitForTask(title), "task not on the server")
        var files: [Attachment] = []
        for _ in 0..<20 where files.first?.status != "complete" {
            files = try get("/v1/tasks/\(task.id)/attachments")
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertEqual(files.map(\.status), ["complete"])
        XCTAssertEqual(files.first?.mediaType, "application/octet-stream")
        XCTAssertEqual(files.first?.filename.lowercased().hasSuffix(".gif"), true, files.first?.filename ?? "")
        app.terminate()
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "task:\(title)"
        app.launch()
        Thread.sleep(forTimeInterval: 8)
        shot("datei-karte-hell")
    }

    func testRefusedProjectLabelsDarkAndLargeText() throws {
        try call(helper + "/appearance/light")
        signIn()
        let title = "Angebot Fenster"
        openShareSheet(title: title)
        let project = try XCTUnwrap(try projects().first { $0.name != "Eingang" }, "seeded project")
        chooseProject(project.name)
        let labels = safari.buttons["shareLabels"]
        for _ in 0..<4 where !(labels.exists && labels.isHittable) { safari.collectionViews.firstMatch.swipeUp() }
        labels.tap()
        let label = safari.buttons.matching(NSPredicate(format: "label == 'dringend'")).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 10), safari.debugDescription)
        // "dringend" comes with the seed; a second one of the same name would be shown twice.
        XCTAssertEqual(safari.buttons.matching(NSPredicate(format: "label == 'dringend'")).count, 1)
        label.tap()
        Thread.sleep(forTimeInterval: 1)
        shot("labels-hell")
        safari.navigationBars["Labels"].buttons.element(boundBy: 0).tap()
        try call(proxy + "/__control", body: #"{"mutations":{"status":403}}"#)
        safari.buttons["shareSave"].tap()
        XCTAssertTrue(safari.descendants(matching: .any).matching(identifier: "shareRefused").firstMatch.waitForExistence(timeout: 40))
        Thread.sleep(forTimeInterval: 2)
        shot("kein-schreibrecht-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("kein-schreibrecht-dunkel")
        try call(helper + "/appearance/light")
        try call(helper + "/size/accessibility-extra-extra-extra-large")
        Thread.sleep(forTimeInterval: 3)
        shot("formular-groesste-schrift-hell")
        try call(helper + "/size/large")
        Thread.sleep(forTimeInterval: 2)
        // Another project: the note about the refused one goes.
        for _ in 0..<4 where !safari.buttons["shareProject"].isHittable { safari.collectionViews.firstMatch.swipeUp() }
        chooseProject("Eingang")
        let refused = safari.descendants(matching: .any).matching(identifier: "shareRefused").firstMatch
        XCTAssertTrue(refused.waitForNonExistence(timeout: 10), "the note about the other project stays")
        for _ in 0..<3 { safari.collectionViews.firstMatch.swipeDown(velocity: .slow) }
        Thread.sleep(forTimeInterval: 1)
        if safari.buttons["shareSave"].exists { shot("kein-schreibrecht-danach-hell") }
        // A slow server: the sheet says what it does and can be left.
        try call(proxy + "/__control", body: #"{"mutations":{"delay":12}}"#)
        safari.buttons["shareSave"].tap()
        XCTAssertTrue(safari.buttons["shareSendLater"].waitForExistence(timeout: 10))
        shot("senden-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("senden-dunkel")
        try call(helper + "/appearance/light")
        let task = try XCTUnwrap(waitForTask(title, seconds: 60), "task not on the server")
        var names: [String] = []
        for _ in 0..<40 where names.isEmpty {
            names = (try get("/v1/tasks/\(task.id)/labels") as Labels).items.map(\.name)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertEqual(names, ["dringend"])
    }

    func testRefusedFileCanBeSentAgain() throws {
        try call(helper + "/appearance/light")
        signIn()
        try call(proxy + "/__control", body: #"{"attachment-begin":{"status":422,"body":{"error":true,"reason":"invalid_size"}}}"#)
        sharePhoto()
        XCTAssertTrue(photos.buttons["shareSave"].waitForExistence(timeout: 30), photos.debugDescription)
        photos.buttons["shareSave"].tap()
        XCTAssertTrue(photos.buttons["shareRetryFile"].waitForExistence(timeout: 60), photos.debugDescription)
        shot("datei-fehlt-hell")
        try call(helper + "/appearance/dark")
        Thread.sleep(forTimeInterval: 2)
        shot("datei-fehlt-dunkel")
        try call(helper + "/appearance/light")
        app.terminate()
        app.launch()
        let banner = app.buttons["shareQueueBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 60))
        banner.tap()
        let again = app.buttons["Datei erneut senden"]
        XCTAssertTrue(again.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["Ohne diese Datei fertig"].exists)
        shot("datei-fehlt-liste-hell")
        try call(proxy + "/__control", body: "{}")
        again.tap()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 60), "still waiting")
        Thread.sleep(forTimeInterval: 3)
        shot("datei-fehlt-danach-hell")
    }

    /// Needs a video over 10 MB as the newest item in Photos (`simctl addmedia`) and TEST_RUNNER_TODO_UITEST_BIGVIDEO=1.
    func testTooLargeFileIsNamedAndTheTaskIsStillSaved() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TODO_UITEST_BIGVIDEO"] == "1", "needs a large video in Photos")
        try call(helper + "/appearance/light")
        signIn()
        sharePhoto(newest: true)
        let save = photos.buttons["shareSave"]
        XCTAssertTrue(save.waitForExistence(timeout: 60), photos.debugDescription)
        let notice = photos.staticTexts.matching(NSPredicate(format: "label CONTAINS 'größer als 10 MB'")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10), photos.debugDescription)
        shot("datei-zu-gross-hell")
        // Nothing of the file comes along, so there is no title yet, and the form says why it cannot be saved.
        XCTAssertTrue(photos.staticTexts["shareTitleMissing"].exists, photos.debugDescription)
        let field = photos.textViews["shareTitle"].exists ? photos.textViews["shareTitle"] : photos.textFields["shareTitle"]
        field.tap()
        let tip = photos.buttons["Continue"]
        if tip.waitForExistence(timeout: 3) { tip.tap() }
        field.typeText("Video ansehen")
        XCTAssertTrue(photos.staticTexts["shareTitleMissing"].waitForNonExistence(timeout: 10))
        // The confirmation closes itself; a slow proxy keeps the sheet long enough to see it without the note.
        try call(proxy + "/__control", body: #"{"mutations":{"delay":6}}"#)
        save.tap()
        XCTAssertTrue(photos.staticTexts["shareProgress"].waitForExistence(timeout: 20), photos.debugDescription)
        XCTAssertFalse(notice.exists, "the note stays while sending")
        shot("datei-zu-gross-danach-hell")
        XCTAssertTrue(photos.staticTexts["shareProgress"].waitForNonExistence(timeout: 60))
    }

    // MARK: Safari and the share sheet

    private func sharePhoto(newest: Bool = false) {
        // An earlier test may have left Photos on a single picture; tapping there would hide the share button.
        photos.terminate()
        photos.launch()
        for label in ["Fortfahren", "Continue", "Weiter"] where photos.buttons[label].waitForExistence(timeout: 3) { photos.buttons[label].tap() }
        let share = photos.buttons.matching(NSPredicate(format: "label == 'Teilen' OR label == 'Share'")).firstMatch
        // Photos reopens on the picture it showed last; the newest one is only found from the grid.
        if newest, photos.buttons["BackButton"].waitForExistence(timeout: 3) { photos.buttons["BackButton"].tap() }
        if newest || !share.waitForExistence(timeout: 5) {
            // The thumbnails of the library grid; other images on the screen are chrome.
            let grid = photos.images.matching(identifier: "PXGGridLayout-Info")
            XCTAssertTrue(grid.firstMatch.waitForExistence(timeout: 30), photos.debugDescription)
            let picture = newest ? grid.element(boundBy: grid.count - 1) : grid.firstMatch
            XCTAssertTrue(picture.waitForExistence(timeout: 30), photos.debugDescription)
            picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(share.waitForExistence(timeout: 15), photos.debugDescription)
        share.tap()
        chooseTodolino(in: photos)
    }

    private func openShareSheet(title: String) {
        page.title = title
        safari.launch()
        safari.open(URL(string: "http://127.0.0.1:28099/")!)
        XCTAssertTrue(safari.staticTexts[title].waitForExistence(timeout: 40), safari.debugDescription)
        tapShare()
        XCTAssertTrue(safari.buttons["shareSave"].waitForExistence(timeout: 30), safari.debugDescription)
    }

    private func tapShare() {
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
    }

    private func chooseTodolino(in host: XCUIApplication) {
        let entry = host.cells.matching(NSPredicate(format: "label CONTAINS 'Todolino'")).firstMatch
        if !entry.waitForExistence(timeout: 15) {
            // Not in the first row yet: swipe the app row to its end and open "Mehr".
            let row = host.cells.firstMatch
            // The sheet's content comes from another process and can take long on a busy machine.
            XCTAssertTrue(row.waitForExistence(timeout: 60), host.debugDescription)
            for _ in 0..<4 where !entry.exists { row.swipeLeft() }
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 10), host.debugDescription)
        // Photos and Safari each keep their own picture; one name would let the later test overwrite the earlier.
        shot(host === safari ? "teilen-menue-hell" : "fotos-menue-hell")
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
    private struct Attachment: Decodable { let status: String; let filename: String; let mediaType: String }
    private struct Labels: Decodable { struct Item: Decodable { let name: String }; let items: [Item] }

    private func projects() throws -> [Project] { try get("/v1/projects") }
    private func tasks() throws -> [Task_] { try projects().flatMap { try get("/v1/tasks?projectID=\($0.id)") as [Task_] } }

    private func waitForTask(_ title: String, seconds: Int = 20) -> Task_? {
        for _ in 0..<seconds {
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
