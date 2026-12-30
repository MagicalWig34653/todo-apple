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

    /// Card 0D43EA32: "Aktivität" on Übersicht (and on a card) names every event of the PWA (`activity.kind.*`)
    /// and never shows the internal kind such as `question.answered`.
    func testActivityReadsLikeThePWAAndNeverShowsAnInternalKind() throws {
        let app = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../App/Shared").standardized
        let source = try String(contentsOf: app.appendingPathComponent("TaskDetailView.swift"), encoding: .utf8)
        let catalog = try Data(contentsOf: app.appendingPathComponent("Localizable.xcstrings"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: catalog) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        func german(_ key: String) -> String? {
            let localizations = (strings[key] as? [String: Any])?["localizations"] as? [String: Any]
            return ((localizations?["de"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
        }
        // The words the card had before this page: "Agent" for the PWA's "Runner" and a few shorter ones.
        let ownWords = ["agent.claimed": "Agent übernommen", "agent.released": "Agent freigegeben",
                        "agent.answered": "Agent hat geantwortet", "task.created": "Aufgabe erstellt",
                        "criterion.created": "Kriterium hinzugefügt", "criterion.updated": "Kriterium geändert",
                        "criterion.deleted": "Kriterium entfernt", "pipeline.step": "Pipeline-Schritt gemeldet",
                        "plan.changes_requested": "Änderungen am Plan verlangt"]
        let pwa = [
            "pipeline.execution": "Pipeline-Ausführung geändert",
            "plan.written": "Plan geschrieben",
            "plan.approved": "Plan freigegeben",
            "plan.changes_requested": "Änderungen am Plan angefragt",
            "pipeline.step": "Pipeline-Schritt geändert",
            "comment.created": "Kommentar hinzugefügt",
            "comment.updated": "Kommentar geändert",
            "comment.deleted": "Kommentar gelöscht",
            "criterion.created": "Abnahmekriterium hinzugefügt",
            "criterion.updated": "Abnahmekriterium geändert",
            "criterion.deleted": "Abnahmekriterium gelöscht",
            "task.created": "Aufgabe angelegt",
            "task.updated": "Aufgabe geändert",
            "task.status_changed": "Status geändert",
            "task.moved": "Aufgabe verschoben",
            "task.planning_updated": "Planung geändert",
            "task.scheduled": "Termin geändert",
            "agent.claimed": "Auftrag vom Runner übernommen",
            "agent.released": "Auftrag für den Runner freigegeben",
            "agent.question": "Runner hat eine Rückfrage gestellt",
            "agent.answered": "Rückfrage beantwortet",
            "agent.resume": "Runner hat die Arbeit fortgesetzt",
            "agent.submit": "Runner hat ein Ergebnis eingereicht",
            "agent.stop": "Auftrag gestoppt",
            "agent.fail": "Auftrag fehlgeschlagen",
            "agent.accept": "Ergebnis abgenommen",
            "agent.request_changes": "Änderungen am Ergebnis angefordert",
            "task.claimed": "Aufgabe übernommen",
            "task.assigned": "Zuständigkeit geändert",
            "question.assigned": "Rückfrage zugewiesen",
            "review.assigned": "Review zugewiesen",
            "task.released": "Aufgabe freigegeben",
            "task.blocked": "Aufgabe blockiert",
            "task.unblocked": "Blockade aufgehoben",
            "task.dependency_added": "Abhängigkeit hinzugefügt",
            "task.dependency_removed": "Abhängigkeit entfernt",
            "build.status_changed": "Build-Status geändert",
            "build.added": "Screenshot oder Build hinzugefügt",
            "attachment.deleted": "Anhang gelöscht",
            "progress.posted": "Fortschritt gemeldet",
            "question.asked": "Frage gestellt",
            "question.answered": "Frage beantwortet",
            "question.withdrawn": "Frage zurückgezogen",
            "review.requested": "Review angefragt",
            "review.accepted": "Review angenommen",
            "review.changes_requested": "Änderungen angefordert",
            "review.undone": "Entscheidung zurückgenommen",
            "review.withdrawn": "Review zurückgezogen"
        ]
        var wrong: [String] = []
        for (kind, words) in pwa {
            let pattern = "case \"" + NSRegularExpression.escapedPattern(for: kind) + "\": return Text\\(\"([^\"]+)\""
            let range = NSRange(source.startIndex..., in: source)
            let match = try NSRegularExpression(pattern: pattern).firstMatch(in: source, range: range)
            let key = match.flatMap { Range($0.range(at: 1), in: source) }.map { String(source[$0]) }
            let shown = key.flatMap(german)
            if shown != ownWords[kind] ?? words { wrong.append("\(kind): \(shown ?? "internal kind")") }
        }
        XCTAssertEqual(wrong.sorted(), [])
        XCTAssertFalse(source.contains("default: return Text(verbatim: kind)"), "a newer server's kind must not show raw")
        XCTAssertEqual(german("start.today"), "Heute", "the chart marks today like the PWA")
    }
}
