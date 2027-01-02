import XCTest

extension XCTestCase {
    /// The iPhone settings are a list of pages (card FC0F92F0): open one of them. iPad and Mac show everything in one list.
    func openSettingsPage(_ app: XCUIApplication, _ page: String) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        let row = app.buttons["settings.page.\(page)"]
        XCTAssertTrue(row.waitForExistence(timeout: 70), "settings page \(page)")
        row.tap()
    }
}
