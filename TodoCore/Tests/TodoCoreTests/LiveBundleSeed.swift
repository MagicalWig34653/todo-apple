import XCTest
@testable import TodoCore

/// Card E0BAE513: seeds a fresh backend with bundled deletion requests of one agent for `App/UITests/DeletionBundleUITests.swift`
/// (42 attachments on "Startseite", 3 comments on "Preisseite") and runs the wire contract against it. Env: `TODO_LIVE_BASE_URL`,
/// `TODO_LIVE_SEED_BUNDLES=<file>` (receives the session token of the seeded account).
final class LiveBundleSeed: XCTestCase {
    func testSeedDeletionBundles() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["TODO_LIVE_SEED_BUNDLES"] else { throw XCTSkip("TODO_LIVE_SEED_BUNDLES not set") }
        let f = try await LiveEtappe2Tests().fixture()
        let a = f.admin
        let project = try await a.createProject(name: "Website Relaunch")
        let pricing = try await a.createTask(projectID: project.id, title: "Preisseite")
        let start = try await a.createTask(projectID: project.id, title: "Startseite")
        let mcp = try await LiveMCPConnection.connect(a, name: "Claude Code", projects: [project.id],
                                                  scope: "projects:read projects:write tasks:read tasks:write comments:write attachments:write")

        for body in ["Entwurf 1 verworfen, siehe neuen Stand.", "Doppelt gepostet.", "Veraltete Preisliste vom Oktober, bitte nicht mehr verwenden."] {
            let comment = try await a.addComment(taskID: pricing.id, body: body)
            _ = try await mcp.requestConfirmation("delete_comment", ["commentID": comment.id.uuidString, "reason": "Überholte Kommentare aufräumen."])
        }
        // A 1×1 PNG; the card shows names only.
        let png = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="))
        let views = ["kopfbereich", "navigation", "preistabelle", "kontaktformular", "fusszeile", "barrierefreiheitspruefung"]
        for index in 0..<42 {
            let name = "startseite-\(views[index % views.count])-entwurf-\(index / views.count + 1).png"
            let file = try await a.uploadAttachment(taskID: start.id, filename: name, mediaType: "image/png", data: png)
            _ = try await mcp.requestConfirmation("delete_attachment",
                                                  ["attachmentID": file.id.uuidString, "reason": "Alte Bildstände; die gültigen hängen an der Karte."])
        }

        let page = try await a.feed()
        XCTAssertEqual(page.confirmationBundles.map(\.count).sorted(), [3, 42])
        XCTAssertEqual(page.confirmations, [])
        try XCTUnwrap(try f.adminStore.load()).write(toFile: out, atomically: true, encoding: .utf8)
    }
}
