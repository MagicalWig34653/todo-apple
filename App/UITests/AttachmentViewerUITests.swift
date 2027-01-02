import CryptoKit
import XCTest

/// Image attachments on the iPhone (card 54B1B960): zoom with pinch and double tap, pan, reset, and "In Fotos sichern" with
/// the system's add-only permission, against the real local backend and the simulator's real photo library.
/// Needs `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` (scripts/ui-tests.sh). The pictures are drawn by the test (invented data).
/// "Saved" is checked in the library's files (`Media/DCIM` of the simulator): the original bytes of this test's picture.
/// Failure and cancel need a write that fails or waits: `TODO_DEBUG_PHOTO_SAVE=fail|slow` (debug builds), permission stays real.
/// With `TODO_TOUR_OUT=<dir>` it writes PNGs.
@MainActor
final class AttachmentViewerUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private var look = "light"
    private var title = ""
    private var picture = Data()

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone layout")
        self.server = server; self.token = token
    }

    // MARK: Tests

    func testZoomPanAndResetLight() async throws { try await zoom("light") }
    func testZoomPanAndResetDark() async throws { try await zoom("dark") }
    func testSaveAllowedLight() async throws { try await saveAllowed("light") }
    func testSaveAllowedDark() async throws { try await saveAllowed("dark") }
    func testSaveDeniedLight() async throws { try await saveDenied("light") }
    func testSaveDeniedDark() async throws { try await saveDenied("dark") }
    func testSaveFailureLight() async throws { try await saveFailure("light") }
    func testSaveFailureDark() async throws { try await saveFailure("dark") }
    func testSaveCancelLight() async throws { try await saveCancel("light") }
    func testSaveCancelDark() async throws { try await saveCancel("dark") }

    /// The longest message at the largest text size stays inside the screen, and the buttons stay usable.
    func testDeniedMessageAtLargestTextSize() async throws {
        // The message fades after 8 s; a slow Mac needs longer for the picture and the measuring.
        try await open("light", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"],
                       keepStatus: true)
        save.tap()
        answerPermission(allow: false)
        let message = text("attachment.viewer.status")
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        shot("grossschrift-abgelehnt")
        let bar = app.navigationBars.firstMatch.frame
        XCTAssertGreaterThanOrEqual(message.frame.minY, bar.maxY, "the message stays below the navigation bar: \(message.frame) \(bar)")
        let settings = app.buttons["attachment.viewer.settings"]
        XCTAssertTrue(settings.isHittable, "settings button")
        XCTAssertLessThanOrEqual(settings.frame.maxY, save.frame.minY + 1, "the card ends above the save button")
        XCTAssertTrue(app.buttons["attachment.viewer.close"].isHittable, "close button")
        XCTAssertTrue(app.frame.contains(save.frame), "save button inside the screen: \(save.frame)")
        // An arrow in a circle does not say where the picture goes: the button carries its title.
        XCTAssertGreaterThan(save.frame.width, 150, "the save button shows \"In Fotos sichern\": \(save.frame)")
    }

    /// Anything that is not a picture keeps the system preview.
    func testPDFKeepsTheSystemPreview() async throws {
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400)).pdfData { context in
            context.beginPage()
            ("Gießplan (erfunden)" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: [.font: UIFont.systemFont(ofSize: 20)])
        }
        try await open("light", filename: "Giessplan.pdf", mediaType: "application/pdf", data: pdf, expectViewer: false)
        XCTAssertTrue(app.navigationBars.staticTexts["Giessplan"].waitForExistence(timeout: 15)
            || app.staticTexts["Giessplan.pdf"].exists, "system preview")
        XCTAssertFalse(viewer.exists, "no image viewer for a PDF")
    }

    // MARK: Flows

    private func zoom(_ scheme: String) async throws {
        try await open(scheme)
        let reset = app.buttons["attachment.viewer.reset"]
        XCTAssertEqual(percent(), 100)
        XCTAssertFalse(reset.exists, "nothing to reset")
        let fitted = image.frame
        XCTAssertEqual(fitted.width, app.frame.width, accuracy: 1, "the wide picture fits the width")
        shot("zoom-1-vorher")

        viewer.pinch(withScale: 3, velocity: 2)
        waitFor("pinch zooms in") { self.percent() > 150 }
        XCTAssertGreaterThan(image.frame.width, fitted.width * 1.5)
        XCTAssertTrue(reset.waitForExistence(timeout: 5), "reset offered while zoomed")
        shot("zoom-2-aufgezogen")

        let before = image.frame
        viewer.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: viewer.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
        pause(1.5)
        let moved = image.frame
        XCTAssertGreaterThan(abs(moved.minX - before.minX), 50, "panned: \(before) -> \(moved)")
        XCTAssertEqual(moved.width, before.width, accuracy: 1, "panning keeps the zoom")
        shot("zoom-3-verschoben")

        reset.tap()
        waitFor("reset") { self.percent() == 100 && abs(self.image.frame.minX - fitted.minX) < 1 }
        XCTAssertEqual(image.frame.width, fitted.width, accuracy: 1)
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5), "reset button goes away")
        shot("zoom-4-zurueckgesetzt")

        image.doubleTap()
        waitFor("double tap zooms in") { self.percent() >= 250 }
        XCTAssertGreaterThan(image.frame.height, app.frame.height * 0.6, "a double tap fills the screen with the wide picture")
        shot("zoom-5-doppeltipp")
        viewer.doubleTap()
        waitFor("second double tap zooms out") { self.percent() == 100 }
        shot("zoom-6-doppeltipp-zurueck")

        app.buttons["attachment.viewer.close"].tap()
        XCTAssertTrue(viewer.waitForNonExistence(timeout: 10), "viewer closed")
    }

    private func saveAllowed(_ scheme: String) async throws {
        try await open(scheme)
        XCTAssertFalse(status.exists)
        shot("sichern-erfolg-1-vorher")
        save.tap()
        XCTAssertTrue(permissionAlert.waitForExistence(timeout: 10), "the system asks for add-only access")
        XCTAssertTrue(message("Wird gesichert").exists, "saving is shown")
        XCTAssertFalse(save.isEnabled, "no second save meanwhile")
        shot("sichern-erfolg-2-waehrend")
        answerPermission(allow: true)
        XCTAssertTrue(message("In Fotos gesichert").waitForExistence(timeout: 15))
        shot("sichern-erfolg-3-nachher")
        waitFor("the picture is in the library", timeout: 20) { self.isInLibrary() }
        XCTAssertTrue(status.waitForNonExistence(timeout: 10), "the message goes away")
        XCTAssertTrue(save.isEnabled)
        shot("sichern-erfolg-4-weg")
    }

    private func saveDenied(_ scheme: String) async throws {
        try await open(scheme)
        shot("sichern-abgelehnt-1-vorher")
        save.tap()
        XCTAssertTrue(permissionAlert.waitForExistence(timeout: 10))
        XCTAssertTrue(message("Wird gesichert").exists)
        shot("sichern-abgelehnt-2-waehrend")
        answerPermission(allow: false)
        XCTAssertTrue(message("Kein Zugriff auf Fotos").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["attachment.viewer.settings"].exists, "way to the settings")
        shot("sichern-abgelehnt-3-nachher")
        XCTAssertTrue(status.waitForNonExistence(timeout: 20), "the message goes away")
        XCTAssertTrue(save.isEnabled)
        XCTAssertFalse(isInLibrary(), "nothing saved")
        shot("sichern-abgelehnt-4-weg")
        // Declined stays declined: no second dialog, the same message.
        save.tap()
        XCTAssertTrue(message("Kein Zugriff auf Fotos").waitForExistence(timeout: 10))
        XCTAssertFalse(permissionAlert.exists)
    }

    private func saveFailure(_ scheme: String) async throws {
        try await open(scheme, photoSave: "fail")
        shot("sichern-fehler-1-vorher")
        save.tap()
        answerPermission(allow: true)
        XCTAssertTrue(message("Wird gesichert").waitForExistence(timeout: 5))
        shot("sichern-fehler-2-waehrend")
        XCTAssertTrue(message("Sichern fehlgeschlagen").waitForExistence(timeout: 20))
        shot("sichern-fehler-3-nachher")
        XCTAssertTrue(status.waitForNonExistence(timeout: 15), "the message goes away")
        XCTAssertTrue(save.isEnabled)
        XCTAssertFalse(isInLibrary())
        shot("sichern-fehler-4-weg")
    }

    private func saveCancel(_ scheme: String) async throws {
        try await open(scheme, photoSave: "slow")
        shot("sichern-abbruch-1-vorher")
        save.tap()
        answerPermission(allow: true)
        let cancel = app.buttons["attachment.viewer.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(message("Wird gesichert").exists)
        shot("sichern-abbruch-2-waehrend")
        cancel.tap()
        XCTAssertTrue(message("Abgebrochen").waitForExistence(timeout: 5))
        XCTAssertFalse(cancel.exists)
        shot("sichern-abbruch-3-nachher")
        XCTAssertTrue(status.waitForNonExistence(timeout: 10), "the message goes away")
        XCTAssertTrue(save.isEnabled)
        shot("sichern-abbruch-4-weg")

        // Closing the viewer while saving cancels as well; the next one starts without a message.
        save.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        shot("sichern-schliessen-2-waehrend")
        app.buttons["attachment.viewer.close"].tap()
        XCTAssertTrue(viewer.waitForNonExistence(timeout: 10))
        shot("sichern-schliessen-3-nachher")
        row("Sammelbild.png").tap()
        XCTAssertTrue(viewer.waitForExistence(timeout: 15))
        XCTAssertFalse(status.exists, "no leftover message")
        XCTAssertTrue(save.isEnabled)
        // Longer than the slow write: had it gone on, the picture would be there now.
        pause(12)
        XCTAssertFalse(isInLibrary(), "cancelled saves wrote nothing")
    }

    // MARK: App

    private var viewer: XCUIElement { app.scrollViews["attachment.viewer.scroll"] }
    private var image: XCUIElement { app.images["attachment.viewer.image"] }
    private var save: XCUIElement { app.buttons["attachment.viewer.save"] }
    private var status: XCUIElement { text("attachment.viewer.status") }
    private func text(_ id: String) -> XCUIElement { app.staticTexts[id].firstMatch }
    private func message(_ start: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "identifier == 'attachment.viewer.status' AND label BEGINSWITH %@", start)).firstMatch
    }
    private func row(_ filename: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", filename)).firstMatch
    }
    private func percent() -> Int { Int((image.value as? String ?? "").prefix { $0.isNumber }) ?? -1 }

    private var permissionAlert: XCUIElement { XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch }

    private func answerPermission(allow: Bool) {
        XCTAssertTrue(permissionAlert.waitForExistence(timeout: 10), "permission dialog")
        let names = allow ? ["Allow", "Erlauben", "OK"] : ["Don’t Allow", "Don't Allow", "Nicht erlauben"]
        let button = permissionAlert.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "button in \(permissionAlert.buttons.allElementsBoundByIndex.map(\.label))")
        button.tap()
    }

    private func open(_ scheme: String, filename: String = "Sammelbild.png", mediaType: String = "image/png", data: Data? = nil,
                      photoSave: String? = nil, arguments: [String] = [], keepStatus: Bool = false,
                      expectViewer: Bool = true) async throws {
        look = scheme
        let stamp = "\(Int(Date().timeIntervalSince1970) % 1_000_000)"
        title = "Bilder Garten \(stamp)"
        picture = data ?? Self.collage(stamp: stamp)
        try await seed(filename: filename, mediaType: mediaType, data: picture)
        app = XCUIApplication()
        app.resetAuthorizationStatus(for: .photos)
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = "task:\(title)"
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        if let photoSave { app.launchEnvironment["TODO_DEBUG_PHOTO_SAVE"] = photoSave }
        if keepStatus { app.launchEnvironment["TODO_DEBUG_KEEP_SAVE_STATUS"] = "1" }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", scheme,
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + arguments
        app.launch()
        let attachment = row(filename)
        // The first launch after an install can answer its first requests with 401; one relaunch absorbs it.
        // At large text sizes the row only exists once the card is scrolled to it, hence the search before giving up.
        if !attachment.waitForExistence(timeout: 25), !scroll(to: attachment) {
            app.terminate(); app.launch()
            _ = attachment.waitForExistence(timeout: 30)
        }
        let found = scroll(to: attachment)
        if !found { shot("anhang-nicht-gefunden") }
        XCTAssertTrue(found, "attachment row of \(title)")
        pause(1)
        attachment.tap()
        if expectViewer {
            XCTAssertTrue(viewer.waitForExistence(timeout: 15), "image viewer")
            XCTAssertTrue(image.waitForExistence(timeout: 5), "picture")
            pause(1)
        }
    }

    /// Swipes up until the element can be tapped clear of the bottom edge.
    private func scroll(to element: XCUIElement) -> Bool {
        for _ in 0..<20 {
            if element.exists, element.isHittable, element.frame.maxY < app.frame.maxY - 100 { return true }
            app.swipeUp(velocity: .slow)
        }
        return element.exists && element.isHittable
    }

    // MARK: Server and library

    /// A wide collage like the one in the feedback: small on the phone until zoomed.
    private static func collage(stamp: String) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 2400, height: 800)
        let names = ["Tomaten", "Salbei", "Minze", "Dill", "Kresse", "Lauch", "Rucola", "Thymian", "Melisse", "Fenchel", "Mangold", "Kerbel"]
        let colors: [UIColor] = [.systemRed, .systemGreen, .systemTeal, .systemOrange, .systemIndigo, .systemBrown]
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            for (index, name) in names.enumerated() {
                let tile = CGRect(x: CGFloat(index % 6) * 400, y: CGFloat(index / 6) * 400, width: 400, height: 400)
                colors[(index + index / 6) % colors.count].setFill()
                context.fill(tile.insetBy(dx: 6, dy: 6))
                ("\(index + 1) \(name)" as NSString).draw(at: CGPoint(x: tile.minX + 40, y: tile.minY + 150),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 62), .foregroundColor: UIColor.white])
                ("Beet erfunden · \(stamp)" as NSString).draw(at: CGPoint(x: tile.minX + 40, y: tile.minY + 250),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 26), .foregroundColor: UIColor.white])
            }
        }
    }

    /// True when a file of the simulator's photo library has exactly the bytes of this test's picture.
    private func isInLibrary() -> Bool {
        guard let shared = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] else {
            XCTFail("not on a simulator"); return false
        }
        let root = URL(fileURLWithPath: shared).appending(path: "Media/DCIM")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        let wanted = SHA256.hash(data: picture)
        return files.contains { (try? Data(contentsOf: $0)).map { SHA256.hash(data: $0) == wanted } ?? false }
    }

    /// Project, card and attachment over REST, uploaded as the app does it: begin, PUT with the capability, complete.
    private func seed(filename: String, mediaType: String, data: Data) async throws {
        let project = try await json("POST", "/v1/projects", body: ["name": "Garten \(title.suffix(6))"])
        let task = try await json("POST", "/v1/tasks", body: ["projectID": try XCTUnwrap(project["id"] as? String), "title": title])
        let checksum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let begun = try await json("POST", "/v1/attachments/begin", body: [
            "taskID": try XCTUnwrap(task["id"] as? String), "filename": filename, "role": "reference", "mediaType": mediaType,
            "size": data.count, "checksum": checksum,
        ])
        var put = URLRequest(url: try XCTUnwrap(URL(string: try XCTUnwrap(begun["uploadURL"] as? String), relativeTo: URL(string: server))))
        put.httpMethod = "PUT"
        put.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        put.setValue("Bearer \(try XCTUnwrap(begun["token"] as? String))", forHTTPHeaderField: "Authorization")
        let (_, response) = try await URLSession.shared.upload(for: put, from: data)
        XCTAssertTrue((200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0), "upload")
        _ = try await json("POST", "/v1/attachments/\(try XCTUnwrap(begun["attachmentID"] as? String))/complete")
    }

    private func json(_ method: String, _ path: String, body: [String: Any]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: server + path)!)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue((200..<300).contains(code), "\(method) \(path) -> \(code): \(String(data: data, encoding: .utf8) ?? "")")
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: Waiting and pictures

    private func pause(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    private func waitFor(_ what: String, timeout: TimeInterval = 8, _ condition: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if condition() { return }; pause(0.3) }
        XCTAssertTrue(condition(), "\(what) (zoom \(image.exists ? percent() : -1) %)")
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot); attachment.name = "\(name)-\(look)"; attachment.lifetime = .keepAlways; add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        let dark = look == "dark" ? "dunkel" : "hell"
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(dark).png"))
    }
}
