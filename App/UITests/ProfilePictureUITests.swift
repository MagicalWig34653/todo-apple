import XCTest

/// Card B05C5E03: choose, crop and remove the own profile picture on the iPhone, against a server that has profile
/// pictures (`scripts/ui-tests.sh`). The picture comes from the simulator's sample photo library.
/// `TODO_TOUR_OUT=<dir>` keeps the screenshots, `TODO_TOUR_LOOK` names the appearance in the file names.
final class ProfilePictureUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var proxy = ""
    private var token = ""
    private let env = ProcessInfo.processInfo.environment

    override func setUp() async throws {
        continueAfterFailure = false
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"], let proxy = env["TODO_UITEST_DELAY_PROXY"] else {
            throw XCTSkip("not run through scripts/ui-tests.sh")
        }
        self.server = server
        self.token = token
        self.proxy = proxy
        try await rules([:])
        // Every run starts without a picture.
        let (_, status) = try await call("DELETE", "v1/me/avatar")
        XCTAssertNotEqual(status, 404, "this test needs a server with profile pictures")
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

        // A refused upload keeps the sheet and says so.
        try await rules(["avatar-put": ["status": 500]])
        app.buttons["profile.crop.save"].tap()
        XCTAssertTrue(app.staticTexts["profile.crop.error"].waitForExistence(timeout: 20))
        try shot("3-crop-error")
        try await rules([:])
        app.buttons["profile.crop.save"].tap()

        XCTAssertTrue(app.images["profile.picture"].waitForExistence(timeout: 30), "the picture replaces the initials")
        XCTAssertTrue(app.buttons["profile.remove"].waitForExistence(timeout: 10))
        let saved = try await versions()
        XCTAssertEqual(saved, 1, "the server has it")
        try shot("4-settings-picture")

        leaveSettings()
        try shot("5-account-button-picture")
        // The iPhone "For you" page has its own account key.
        if !isPad {
            showForYouPage()
            let key = app.buttons["accountMenu"]
            XCTAssertTrue(key.waitForExistence(timeout: 10))
            XCTAssertEqual(key.value as? String, "Dein Profilbild", "the For-you key shows the picture")
            try shot("5b-for-you-picture")
        }

        // Offline start: the remembered picture is there, a change says that it did not work.
        app.terminate()
        try await rules(["all": ["drop": true]])
        launch(keepCache: true)
        openSettings()
        XCTAssertTrue(app.images["profile.picture"].waitForExistence(timeout: 30), "offline: the remembered picture")
        app.buttons["profile.remove"].tap()
        XCTAssertTrue(app.staticTexts["profile.error"].waitForExistence(timeout: 90), "offline: says it did not work")
        XCTAssertTrue(app.images["profile.picture"].exists)
        try shot("6-offline-remove-error")

        try await rules([:])
        app.buttons["profile.remove"].tap()
        XCTAssertTrue(app.images["profile.initials"].waitForExistence(timeout: 30), "removed: initials again")
        let removed = try await versions()
        XCTAssertEqual(removed, 0)
        try shot("7-removed")
        leaveSettings()
        try shot("8-account-button-initials")
        if !isPad {
            showForYouPage()
            XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 10))
            XCTAssertNotEqual(app.buttons["accountMenu"].value as? String, "Dein Profilbild")
            try shot("8b-for-you-initials")
        }
    }

    @MainActor
    func testLargeTextKeepsEveryControlReachable() async throws {
        launch(textSize: "UICTContentSizeCategoryAccessibilityL")
        openSettings()
        choosePhoto()
        try shot("9-large-crop")
        let save = app.buttons["profile.crop.save"]
        for _ in 0..<4 where !save.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(save.isHittable, "save reachable")
        try shot("10-large-crop-buttons")
        save.tap()
        XCTAssertTrue(app.images["profile.picture"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["profile.change"].isHittable)
        XCTAssertTrue(app.buttons["profile.remove"].exists)
        try shot("11-large-settings-picture")
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The app talks to the proxy, so a test can refuse or drop single requests.
    @MainActor
    private func launch(keepCache: Bool = false, textSize: String? = nil) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_NOW"] = "12:00"
        if keepCache { app.launchEnvironment["TODO_DEBUG_KEEP_CACHE"] = "1" }
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 90), "signed in")
    }

    @MainActor
    private func openSettings() {
        app.buttons["accountMenu"].tap()
        app.buttons["Einstellungen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 10))
    }

    /// Where the account button is visible: a tab root on the iPhone; on the iPad the sidebar is there all along.
    @MainActor
    private func leaveSettings() {
        if !isPad { app.tabBars.buttons["Projekte"].tap() }
        XCTAssertTrue(app.buttons["accountMenu"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func showForYouPage() {
        app.tabBars.buttons["Für dich"].tap()
        // Settings were opened from this tab; a second tap goes back to its page.
        if app.navigationBars["Einstellungen"].waitForExistence(timeout: 5) { app.tabBars.buttons["Für dich"].tap() }
    }

    private func rules(_ rules: [String: [String: Any]]) async throws {
        var request = URLRequest(url: URL(string: proxy)!.appending(path: "__control"))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        _ = try await URLSession.shared.data(for: request)
    }

    /// The system photo picker: the first photo of the library.
    @MainActor
    private func choosePhoto() {
        let change = app.buttons["profile.change"]
        XCTAssertTrue(change.waitForExistence(timeout: 30))
        change.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        // A fresh simulator builds its photo library on the first opening.
        XCTAssertTrue(photo.waitForExistence(timeout: 120), "photo picker: \(app.debugDescription)")
        photo.tap()
        XCTAssertTrue(app.buttons["profile.crop.save"].waitForExistence(timeout: 90), "crop sheet")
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
