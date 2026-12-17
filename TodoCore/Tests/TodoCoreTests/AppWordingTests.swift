import XCTest

/// One destination, one name (card 1B8D2CE0, acceptance B2): the PWA says "Überblick" and "Aufgaben"; the old names
/// "Steuerzentrale" and "Planen" must not survive anywhere in the app's German texts.
final class AppWordingTests: XCTestCase {
    func testGermanTextsUseNoRetiredNames() throws {
        let url = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../App/Shared/Localizable.xcstrings").standardized
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        var hits: [String] = []
        func values(_ node: Any) -> [String] {
            guard let dict = node as? [String: Any] else { return [] }
            return dict.flatMap { key, value in key == "value" ? [value as? String ?? ""] : values(value) }
        }
        for (key, entry) in strings where values(entry).contains(where: { $0.contains("Steuerzentrale") || $0.contains("in Planen") }) {
            hits.append(key)
        }
        XCTAssertFalse(strings.isEmpty)
        XCTAssertEqual(hits.sorted(), [])
    }

    /// Card 6086C2C7: in "Frühere Gespräche" the way back says where it leads (`assistantChat.history.back` of the PWA).
    func testWayBackFromEarlierConversationsNamesTheConversation() throws {
        let url = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../App/Shared/Localizable.xcstrings").standardized
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        let german = (((strings["assistant.history.back"] as? [String: Any])?["localizations"] as? [String: Any])?["de"] as? [String: Any])
        XCTAssertEqual((german?["stringUnit"] as? [String: Any])?["value"] as? String, "‹ Zurück zum Gespräch")
    }

    /// Card DB61795D: texts nobody asks for any more are deleted from the catalog (searched in the code first,
    /// composed keys included); they must not come back.
    func testCatalogHasNoTextsWithoutAUse() throws {
        let url = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../App/Shared/Localizable.xcstrings").standardized
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        let removed = ["agenda.upcomingEmpty", "attachment.replaced", "browse.title", "comment.new", "comment.send", "comment.empty",
                       "login.other", "notice.quickAddOffline", "project.comments", "projectComments.empty", "projectComments.emptyHint",
                       "runner.info", "runner.title", "task.comments", "task.planned", "task.project", "task.quickAdd", "teams.all",
                       "view.more", "a11y.expanded", "a11y.collapsed", "now.noWorker", "now.a11y.expanded", "now.a11y.collapsed"]
        XCTAssertEqual(removed.filter { strings[$0] != nil }, [])
    }
}
