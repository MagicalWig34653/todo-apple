import XCTest

/// Card B05C5E03: choose, crop and remove the own profile picture on the iPhone, against a server that has profile
/// pictures (`scripts/ui-tests.sh`). The picture comes from the simulator's sample photo library.
/// `TODO_TOUR_OUT=<dir>` keeps the screenshots, `TODO_TOUR_LOOK` names the appearance in the file names.
final class ProfilePictureUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private let env = ProcessInfo.processInfo.environment

    override func setUp() async throws {
        continueAfterFailure = false
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server
        self.token = token
        // Every run starts without a picture.
        let (_, status) = try await call("DELETE", "v1/me/avatar")
        try XCTSkipIf(status == 404, "server without profile pictures")
        XCTAssertEqual(status, 204)
    }

    @MainActor
    func testChooseCropSaveAndRemoveTheOwnPicture() async throws {
        launch()
        openSettings()
        XCTAssertTrue(app.images["profile.initials"].waitForExistence(timeout: 30), "without a picture: initials")
        XCTAssertFalse(app.buttons["profile.remove"].exists, "nothing to remove")
        try shot("1-settings-initials")

        // Choosing and cancelling changes nothing.
        choosePhoto()
        app.buttons["profile.crop.cancel"].tap()
        XCTAssertTrue(app.images["profile.initials"].waitForExistence(timeout: 10))
        let before = try await versions()
        XCTAssertEqual(before, 0)

        choosePhoto()
        app.sliders["profile.crop.zoom"].adjust(toNormalizedSliderPosition: 0.3)
        let picture = app.images["profile.crop.image"]
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)))
        XCTAssertTrue(app.buttons["profile.crop.save"].exists, "dragging does not close the sheet")
        try shot("2-crop")
        app.buttons["profile.crop.save"].tap()

        XCTAssertTrue(app.images["profile.picture"].waitForExistence(timeout: 30), "the picture replaces the initials")
        XCTAssertTrue(app.buttons["profile.remove"].waitForExistence(timeout: 10))
        let saved = try await versions()
        XCTAssertEqual(saved, 1, "the server has it")
        try shot("3-settings-picture")

        app.tabBars.buttons["Projekte"].tap()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 10))
        try shot("4-bar-picture")

        // A fresh start shows it too.
        app.terminate()
        launch()
        openSettings()
        XCTAssertTrue(app.images["profile.picture"].waitForExistence(timeout: 30))

        app.buttons["profile.remove"].tap()
        XCTAssertTrue(app.images["profile.initials"].waitForExistence(timeout: 30), "removed: initials again")
        let removed = try await versions()
        XCTAssertEqual(removed, 0)
        app.tabBars.buttons["Projekte"].tap()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 10))
        try shot("5-bar-initials")
    }

    @MainActor
    private func launch() {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 60), "signed in")
    }

    @MainActor
    private func openSettings() {
        app.buttons["accountMenu"].tap()
        app.buttons["Einstellungen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 10))
    }

    /// The system photo picker: the first photo of the library.
    @MainActor
    private func choosePhoto() {
        let change = app.buttons["profile.change"]
        XCTAssertTrue(change.waitForExistence(timeout: 30))
        change.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30), "photo picker: \(app.debugDescription)")
        photo.tap()
        XCTAssertTrue(app.buttons["profile.crop.save"].waitForExistence(timeout: 30), "crop sheet")
    }

    private func call(_ method: String, _ path: String) async throws -> (Data, Int) {
        var request = URLRequest(url: URL(string: server)!.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as! HTTPURLResponse).statusCode)
    }

    /// How many people the account sees with a picture (the seed has one account using this test).
    private func versions() async throws -> Int {
        let (data, status) = try await call("GET", "v1/avatars")
        XCTAssertEqual(status, 200)
        let body = try JSONSerialization.jsonObject(with: data) as? [String: [String: String]]
        return body?["avatars"]?.count ?? -1
    }

    @MainActor
    private func shot(_ name: String) throws {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = env["TODO_TOUR_OUT"], !out.isEmpty {
            try screenshot.pngRepresentation.write(to: URL(fileURLWithPath: out).appending(path: "\(name)-\(env["TODO_TOUR_LOOK"] ?? "light").png"))
        }
    }
}
