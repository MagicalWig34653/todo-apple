import XCTest

/// Card FB8F2DDA: on the iPhone the tab "Projekte" and the overview of a project look and read like the phone view of the
/// web app, under Apple's tab bar. Runs against the local backend of `scripts/ui-tests.sh` (seeds FEED STATE BOARD W3 CHAT).
/// Pictures go to `TODO_TOUR_OUT`; the look (light, dark, large) is set with `TODO_TOUR_LOOK`.
final class PhoneProjectsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPhone only")
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-push.primerDismissed", "YES"]
    }

    func testProjectsAndOverviewReadLikeThePhoneViewOfTheWebApp() async throws {
        for look in ["light", "dark", "large"] {
            try await appearance(look == "dark" ? "dark" : "light")
            var arguments = app.launchArguments
            if look == "large" { arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
            let plain = app.launchArguments
            app.launchArguments = arguments
            app.launch()
            app.launchArguments = plain

            XCTAssertTrue(app.tabBars.buttons["Projekte"].waitForExistence(timeout: 30), "signed in")
            XCTAssertEqual(app.tabBars.buttons.count, 4, "Apple's bar stays")
            app.tabBars.buttons["Projekte"].tap()
            XCTAssertTrue(app.staticTexts["Meine Projekte"].waitForExistence(timeout: 20), "module of the PWA")
            XCTAssertTrue(app.staticTexts["Favoriten"].exists, "favourites")
            XCTAssertTrue(app.staticTexts["Mit mir geteilt"].exists || scroll(to: app.staticTexts["Mit mir geteilt"]), "shared projects")
            for _ in 0..<4 { app.swipeDown() }
            try await Task.sleep(for: .seconds(2))
            shoot("projects-\(look)")

            let row = app.buttons.matching(identifier: "projects.row").matching(NSPredicate(format: "label == %@", "Website-Relaunch")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10) || scroll(to: row), "project row")
            row.tap()
            XCTAssertTrue(app.buttons["project.menu"].waitForExistence(timeout: 20), "menu beside the name")
            for id in ["project.tab.board", "project.tab.list", "project.tab.chat", "project.agents"] {
                XCTAssertTrue(app.buttons[id].exists, id)
            }
            XCTAssertLessThan(app.buttons["project.tab.board"].frame.minX, app.buttons["project.tab.list"].frame.minX + 1, "Board first, as in the PWA")
            app.buttons["project.tab.list"].tap()
            try await Task.sleep(for: .seconds(2))
            shoot("project-list-\(look)")

            app.buttons["project.agents"].tap()
            XCTAssertTrue(app.buttons["cc.section.board"].waitForExistence(timeout: 30), "the four sections of the PWA")
            XCTAssertTrue(app.buttons["project.agents"].isSelected, "the overview is a tab of the project page")
            XCTAssertTrue(app.staticTexts["Laufende Features, Rückfragen, Reviews und Updates deiner Agenten an einem Ort."].exists, "hint of the PWA")
            try await Task.sleep(for: .seconds(3))
            XCTAssertFalse(app.buttons["cc.mode.list"].exists, "one view switch only, as in the web app")
            shoot("overview-board-\(look)")
            for section in ["questions", "reviews", "updates"] {
                let key = app.buttons["cc.section.\(section)"]
                XCTAssertTrue(scroll(to: key), section)
                key.tap()
                XCTAssertTrue(key.isSelected, section)
                try await Task.sleep(for: .seconds(2))
                shoot("overview-\(section)-\(look)")
                if section == "questions" {
                    XCTAssertTrue(app.staticTexts["Soll ich den großen Saal reservieren?"].waitForExistence(timeout: 10), "open question of the project")
                }
            }
            app.terminate()
        }
        try await appearance("light")
    }

    // MARK: Helpers

    @discardableResult private func scroll(to element: XCUIElement) -> Bool {
        for _ in 0..<10 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeDown(velocity: .slow) }
        return element.exists && element.isHittable
    }

    private func appearance(_ name: String) async throws {
        guard let helper = ProcessInfo.processInfo.environment["TODO_UITEST_HELPER"], let url = URL(string: "\(helper)/appearance/\(name)") else { return }
        _ = try await URLSession.shared.data(from: url)
    }

    private func shoot(_ name: String) {
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"], !out.isEmpty {
            try? picture.pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }
}
