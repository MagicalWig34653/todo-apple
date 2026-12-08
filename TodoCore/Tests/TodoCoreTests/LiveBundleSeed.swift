import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import TodoCore

/// Card E0BAE513: seeds a fresh backend with bundled deletion requests of one agent for `App/UITests/DeletionBundleUITests.swift`
/// (42 attachments on "Startseite", 3 comments on "Preisseite") and runs the wire contract against it. Env: `TODO_LIVE_BASE_URL`,
/// `TODO_LIVE_SEED_BUNDLES=<file>` (receives the session token of the seeded account).
final class LiveBundleSeed: XCTestCase {
    /// A small page mock with its number, so thumbnails can be told apart.
    private static func picture(_ index: Int) -> Data? {
        #if canImport(AppKit)
        let size = NSSize(width: 160, height: 110)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(hue: CGFloat(index % 11) / 11, saturation: 0.35, brightness: 0.95, alpha: 1).setFill(); rect.fill()
            NSColor(hue: CGFloat(index % 11) / 11, saturation: 0.7, brightness: 0.55, alpha: 1).setFill()
            NSRect(x: 0, y: 78, width: 160, height: 32).fill()
            ("\(index + 1)" as NSString).draw(at: NSPoint(x: 52, y: 14), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 48), .foregroundColor: NSColor.black])
            return true
        }
        return image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .png, properties: [:])
        #else
        return nil
        #endif
    }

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
            // The agent may only ask to delete comments it wrote itself.
            let added = try await mcp.call("add_comment", ["taskID": pricing.id.uuidString, "body": body])
            let json = try JSONSerialization.jsonObject(with: Data(added.text.utf8)) as? [String: Any]
            let commentID = try XCTUnwrap(json?["id"] as? String, added.text)
            _ = try await mcp.requestConfirmation("delete_comment", ["taskID": pricing.id.uuidString, "commentID": commentID])
        }
        // A 1×1 PNG; the card shows names only.
        let png = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="))
        let views = ["kopfbereich", "navigation", "preistabelle", "kontaktformular", "fusszeile", "barrierefreiheitspruefung"]
        var files: [String] = []
        for index in 0..<42 {
            let name = "startseite-\(views[index % views.count])-entwurf-\(index / views.count + 1).png"
            let file = try await a.uploadAttachment(taskID: start.id, filename: name, mediaType: "image/png", data: Self.picture(index) ?? png)
            files.append(file.id.uuidString)
        }
        let asked = try await mcp.call("delete_attachments", ["attachmentIDs": files, "reason": "Alte Bildstände; die gültigen hängen an der Karte."])
        XCTAssertTrue(asked.text.contains("confirmation_required"), asked.text)

        let page = try await a.feed()
        XCTAssertEqual(page.confirmationBundles.map(\.count).sorted(), [3, 42])
        XCTAssertEqual(page.confirmations, [])
        try XCTUnwrap(try f.adminStore.load()).write(toFile: out, atomically: true, encoding: .utf8)
    }
}
