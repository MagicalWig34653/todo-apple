import AppKit
import XCTest
@testable import TodoApp
@testable import TodoCore

/// Card C5E985D4: what was dealt with stays hidden against older lists, but not against a server that still has it open.
@MainActor
final class SettledItemTests: XCTestCase {
    func testOnlyALaterListThatStillHasTheItemShowsItAgain() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let id = UUID()
        app.settle(id)
        app.reconcile(open: [id], requestedAt: Date())
        XCTAssertTrue(app.isSettled(id), "a list asked for right after the answer may be older than the send")
        app.reconcile(open: [], requestedAt: Date().addingTimeInterval(120))
        XCTAssertTrue(app.isSettled(id), "the server no longer lists it")
        app.reconcile(open: [id], requestedAt: Date().addingTimeInterval(120))
        XCTAssertFalse(app.isSettled(id), "open again on the server, for example after an undo on another device")
    }

    func testASecondVisitOfTheOverviewHasContentBeforeItsFirstFrame() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let options = CommandCenterModel.options(projectID: nil, mode: CommandCenterModel.storedMode, sort: .attention)
        app.commandSnapshots[options] = CommandSnapshot(center: CommandCenter(
            generatedAt: Date(), scope: "account", projectID: nil, view: "kanban", summary: CommandSummary(), lanes: [],
            items: nil, total: nil, updates: [], builds: []), questions: [])
        let screen = CommandCenterModel(projectID: nil)
        screen.seed(app)
        XCTAssertNotNil(screen.data)
    }

    /// The tile and the badge count one less at the tap; an older list still on the way does not push them back up.
    func testTheCountDropsWithTheAnswerAndOlderListsDoNotRaiseIt() {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        let id = UUID()
        app.commandSummary = CommandSummary(openQuestions: 26, pendingReviews: 3)
        app.settle(id, as: .question)
        XCTAssertEqual(app.attentionCount, 28, "at the tap")
        app.commandSummary = CommandSummary(openQuestions: 26, pendingReviews: 3)
        XCTAssertEqual(app.attentionCount, 28, "a list asked for before the answer arrived")
        app.commandSummary = CommandSummary(openQuestions: 25, pendingReviews: 3)
        XCTAssertEqual(app.attentionCount, 28, "the server caught up: not counted off twice")
        app.unsettle(id)
        app.commandSummary = CommandSummary(openQuestions: 26, pendingReviews: 3)
        XCTAssertEqual(app.attentionCount, 29, "refused: it counts again")
    }

    /// A picture attachment is kept small and then comes without asking the server again.
    func testAThumbnailIsSmallAndKept() async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.cache = ResponseCache(directory: nil)
        let context = try XCTUnwrap(CGContext(data: nil, width: 900, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let original = NSBitmapImageRep(cgImage: try XCTUnwrap(context.makeImage())).representation(using: .png, properties: [:])!
        let downscaled = await AppModel.downscaled(original)
        let small = try XCTUnwrap(downscaled)
        XCTAssertLessThanOrEqual(try XCTUnwrap(NSBitmapImageRep(data: small)).pixelsWide, 180)
        let id = UUID()
        app.cache?.store(small, for: "thumbnail:\(id.uuidString)")
        let kept = await app.thumbnail(id)
        XCTAssertEqual(kept, small, "no server, no client: only the kept copy")
    }
}
