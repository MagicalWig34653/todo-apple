import XCTest
@testable import TodoCore

/// Card E0BAE513: bundled deletion requests in "Für dich" (`GET /v1/feed?bundled=true`, `POST /v1/action-requests/decide`).
final class DeletionBundleTests: XCTestCase {
    let store = InMemoryTokenStore()
    var client: APIClient!
    let ids = (0..<4).map { _ in UUID() }
    let pid = UUID(), tid = UUID()

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        try? store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
    }

    private func reply(_ s: String) { MockURLProtocol.handler = { _ in (200, Data(s.utf8)) } }
    private var last: URLRequest { MockURLProtocol.seen.last! }

    private func bundle(_ itemIDs: [UUID], tool: String = "delete_attachment") -> ConfirmationBundle {
        ConfirmationBundle(key: "k|\(tool)", tool: tool, projectID: pid, projectName: "Website", taskID: tid, taskTitle: "Startseite",
                           agentLabel: "Claude Code", reason: "Alte Stände", createdAt: Date(timeIntervalSince1970: 1_000),
                           expiresAt: Date(timeIntervalSince1970: 9_000),
                           items: itemIDs.enumerated().map { ConfirmationBundle.Item(id: $0.element, name: "bild-\($0.offset).png", createdAt: nil) })
    }

    private func single(_ id: UUID, created: TimeInterval) -> FeedConfirmation {
        FeedConfirmation(id: id, tool: "delete_task", summary: "Aufgabe löschen",
                         impact: ActionImpact(targetType: "task", targetID: UUID(), targetName: "A", destructive: true),
                         createdAt: Date(timeIntervalSince1970: created), expiresAt: Date(timeIntervalSince1970: 9_000))
    }

    private func page(_ singles: [FeedConfirmation] = [], _ bundles: [ConfirmationBundle]) -> FeedPage {
        FeedPage(generatedAt: Date(), mode: "all", projectID: nil, needsYou: [], needsYouTotal: 0,
                 confirmations: singles, confirmationBundles: bundles, posts: [], nextCursor: nil)
    }

    private func done(_ index: Int) -> BundleDecideResult { BundleDecideResult(id: ids[index], state: .executed, code: "deleted") }

    // MARK: Wire

    func testFeedAsksForBundlesAndDecodesThem() async throws {
        let b = #"{"key":"g|t|delete_comment","tool":"delete_comment","projectID":"\#(pid)","projectName":"Website","taskID":"\#(tid)","taskTitle":"Startseite","agentLabel":"Claude Code","reason":"Doppelt","count":2,"createdAt":"2026-12-04T08:00:00Z","expiresAt":"2026-12-11T08:00:00Z","items":[{"id":"\#(ids[0])","name":"Erster","createdAt":"2026-12-04T08:00:00Z"},{"id":"\#(ids[1])","name":"Zweiter","createdAt":null}]}"#
        reply(#"{"generatedAt":"2026-12-04T08:00:00Z","mode":"all","projectID":null,"needsYou":[],"needsYouTotal":0,"confirmations":[],"confirmationBundles":[\#(b)],"posts":[],"nextCursor":null}"#)
        let page = try await client.feed()
        XCTAssertEqual(URLComponents(url: last.url!, resolvingAgainstBaseURL: false)?.queryItems, [URLQueryItem(name: "bundled", value: "true")])
        let first = try XCTUnwrap(page.confirmationBundles.first)
        XCTAssertEqual(first.key, "g|t|delete_comment")
        XCTAssertEqual(first.count, 2)
        XCTAssertEqual(first.reason, "Doppelt")
        XCTAssertEqual(first.items.map(\.id), [ids[0], ids[1]])
        XCTAssertEqual(first.items.map(\.name), ["Erster", "Zweiter"])

        reply(#"{"generatedAt":"2026-12-04T08:00:00Z","mode":"all","projectID":null,"needsYou":[],"needsYouTotal":0,"posts":[],"nextCursor":null}"#)
        let older = try await client.feed()
        XCTAssertEqual(older.confirmationBundles, [])
    }

    func testDecideSendsDecisionAndIDs() async throws {
        reply(#"{"results":[{"id":"\#(ids[0])","state":"executed","code":"deleted"},{"id":"\#(ids[1])","code":"not_found"}]}"#)
        let results = try await client.decideActionRequests([ids[0], ids[1]], .confirm)
        XCTAssertEqual(MockURLProtocol.seen.count, 1)
        let request = try XCTUnwrap(MockURLProtocol.seen.last)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/action-requests/decide")
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: request.httpBody ?? Data("{}".utf8)) as? [String: Any])
        XCTAssertEqual(body["decision"] as? String, "confirm")
        XCTAssertEqual(body["ids"] as? [String], [ids[0].uuidString, ids[1].uuidString])
        XCTAssertEqual(results.map(\.state), [.executed, nil])
        XCTAssertEqual(results.map(\.code), ["deleted", "not_found"])
    }

    func testDecideSplitsMoreThanFiveHundredIDs() async throws {
        reply(#"{"results":[]}"#)
        _ = try await client.decideActionRequests((0..<501).map { _ in UUID() }, .reject)
        XCTAssertEqual(MockURLProtocol.seen.count, 2)
    }

    // MARK: Selection

    func testSelectionStartsWithEverythingAndDeselectingIsOptional() {
        let b = bundle(ids)
        let all = BundleSelection(bundle: b, deselected: [])
        XCTAssertEqual(all.ids, ids)
        XCTAssertEqual(all.remaining, 0)
        XCTAssertTrue(all.canDecide)
        let some = BundleSelection(bundle: b, deselected: [ids[1], ids[3], UUID()])
        XCTAssertEqual(some.ids, [ids[0], ids[2]])
        XCTAssertEqual(some.remaining, 2)
        XCTAssertTrue(some.canDecide)
        let none = BundleSelection(bundle: b, deselected: Set(ids))
        XCTAssertFalse(none.canDecide, "both buttons are locked with nothing selected")
    }

    // MARK: State

    func testBundlesCountForOrderAndEmptiness() {
        var state = FeedState()
        let newer = UUID(), older = UUID()
        state.replace(with: page([single(newer, created: 2_000), single(older, created: 500)], [bundle(ids)]))
        XCTAssertEqual(state.decisionCards.map(\.id), [newer.uuidString, "k|delete_attachment", older.uuidString], "newest first across both kinds")
        state.replace(with: page([], [bundle(ids)]))
        XCTAssertFalse(state.isEmpty, "a pending bundle alone keeps the feed from being empty")
        state.replace(with: page([], []))
        XCTAssertTrue(state.isEmpty)
    }

    func testDecidedBundleKeepsItsPlaceAndTheRestStaysOpenBelow() throws {
        var state = FeedState()
        let top = UUID()
        let topItem = single(top, created: 2_000)
        state.replace(with: page([topItem], [bundle(ids)]))
        let b = bundle(ids)
        let above = state.cardsAbove(cardID: b.key)
        state.decide(b, .confirm, results: [done(0), done(1)], below: above)

        var cards = state.decisionCards
        guard cards.count == 3 else { return XCTFail("expected top, outcome and rest, got \(cards.count)") }
        XCTAssertEqual(cards[0].id, top.uuidString)
        XCTAssertEqual(cards[1].bundle?.outcome, BundleOutcome(decision: .confirm, done: 2, failed: 0, codes: []))
        XCTAssertEqual(cards[1].bundle?.bundle.count, 4, "the decided card keeps the title of the whole bundle")
        XCTAssertNil(cards[2].bundle?.outcome)
        XCTAssertEqual(cards[2].bundle?.bundle.items.map(\.id), [ids[2], ids[3]], "unselected items stay open as a bundle")
        XCTAssertNotEqual(cards[1].id, cards[2].id)

        // A refetch (even a stale one still listing decided items) keeps the order and does not bring them back.
        state.replace(with: page([topItem], [bundle(ids)]))
        cards = state.decisionCards
        guard cards.count == 3 else { return XCTFail("refetch changed the count to \(cards.count)") }
        XCTAssertEqual(cards[2].bundle?.bundle.items.map(\.id), [ids[2], ids[3]])
        XCTAssertEqual(cards[2].bundle?.bundle.count, 2)

        state.replace(with: page([], []))
        XCTAssertEqual(state.decisionCards.count, 1, "the outcome stays")
        XCTAssertNotNil(state.decisionCards.first?.bundle?.outcome)
        XCTAssertFalse(state.isEmpty, "an outcome on screen is not an empty feed")
    }

    func testOutcomeCountsFailuresAndNamesEachReasonOnce() {
        let outcome = BundleOutcome(decision: .reject, results: [
            .init(id: ids[0], state: .rejected, code: "rejected"), .init(id: ids[1], state: nil, code: "forbidden"),
            .init(id: ids[2], state: nil, code: "forbidden"), .init(id: ids[3], state: .failed, code: "not_found")])
        XCTAssertEqual(outcome, BundleOutcome(decision: .reject, done: 1, failed: 3, codes: ["forbidden", "not_found"]))
    }

    // MARK: Texts (the wording the PWA shows too), read from the app's string catalog

    private func german(_ key: String) -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Shared/Localizable.xcstrings").standardized
        let root = (try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let entry = (root?["strings"] as? [String: Any])?[key] as? [String: Any]
        let de = (entry?["localizations"] as? [String: Any])?["de"] as? [String: Any]
        guard let value = (de?["stringUnit"] as? [String: Any])?["value"] as? String else {
            XCTFail("missing string \(key)")
            return key
        }
        return value
    }

    private func text(_ t: BundleText) -> String { t.resolved(german) }

    func testWording() {
        XCTAssertEqual(text(BundleRules.title(tool: "delete_attachment", count: 42, taskTitle: "Startseite")), "42 Anhänge an „Startseite“ löschen")
        XCTAssertEqual(text(BundleRules.title(tool: "delete_comment", count: 3, taskTitle: "Startseite")), "3 Kommentare an „Startseite“ löschen")
        XCTAssertEqual(text(BundleRules.title(tool: "delete_criterion", count: 5, taskTitle: "Startseite")), "5 Abnahmekriterien an „Startseite“ löschen")
        XCTAssertEqual(text(BundleRules.title(tool: "delete_comment", count: 1, taskTitle: "Startseite")), "1 Kommentar an „Startseite“ löschen")
        XCTAssertEqual(german("bundle.kind"), "Löschen")
        XCTAssertEqual(text(BundleRules.showList(42)), "Liste anzeigen (42)")
        XCTAssertEqual(german("bundle.list.hide"), "Liste verbergen")
        XCTAssertEqual(text(BundleRules.deleteButton(42)), "42 löschen")
        XCTAssertEqual(text(BundleRules.rejectButton(selected: 42, total: 42)), "Ablehnen")
        XCTAssertEqual(text(BundleRules.rejectButton(selected: 40, total: 42)), "40 ablehnen")
        XCTAssertEqual(text(BundleRules.remaining(2)), "2 bleiben offen.")
        XCTAssertEqual(text(BundleRules.remaining(1)), "1 bleibt offen.")
        XCTAssertEqual(german("confirm.busy"), "Wird ausgeführt …")
        XCTAssertEqual(text(BundleRules.outcome(.init(decision: .confirm, done: 42, failed: 0, codes: []))),
                       "42 gelöscht. Das ist nicht rückgängig zu machen.")
        XCTAssertEqual(text(BundleRules.outcome(.init(decision: .reject, done: 42, failed: 0, codes: []))),
                       "42 abgelehnt. Es hat sich nichts geändert.")
        XCTAssertEqual(text(BundleRules.outcome(.init(decision: .confirm, done: 40, failed: 2, codes: ["forbidden"]))),
                       "40 gelöscht, 2 nicht ausgeführt: Dir fehlen dafür inzwischen die Rechte.")
        XCTAssertEqual(text(BundleRules.outcome(.init(decision: .reject, done: 40, failed: 2, codes: ["already_decided", "request_expired"]))),
                       "40 abgelehnt, 2 nicht abgelehnt: Die Anfrage ist abgelaufen.")
        XCTAssertEqual(text(BundleRules.outcome(.init(decision: .confirm, done: 0, failed: 2, codes: ["already_decided"]))),
                       "Schon entschieden. Du musst nichts weiter tun.")
        XCTAssertEqual(text(BundleRules.outcome(.init(decision: .confirm, done: 3, failed: 1, codes: ["already_decided"]))),
                       "3 gelöscht. Das ist nicht rückgängig zu machen.")
        XCTAssertEqual(german("bundle.listLegend"), "Mit Haken: wird entschieden. Ohne Haken: bleibt offen.")
        XCTAssertEqual(german("confirm.reason"), "Begründung (Zitat)")
        XCTAssertEqual(text(BundleText("bundle.final %@", [.text("11.12.2026")])), "Löschen ist nicht rückgängig zu machen. Läuft ab: 11.12.2026")
        XCTAssertEqual(text(BundleRules.sendError("Keine Verbindung.")),
                       "Deine Entscheidung ist nicht durchgegangen: Keine Verbindung. Tippe noch einmal auf deine Wahl.")
    }

    func testADecidedCardSaysWhatIsStillOpenAndItemsCarryTheAttachment() throws {
        XCTAssertNil(BundleRules.leftOpen(0))
        XCTAssertEqual(BundleRules.leftOpen(2), BundleText("bundle.left.other", [.number(2)]))
        XCTAssertEqual(BundleRules.leftOpen(1), BundleText("bundle.left.one", [.number(1)]))
        let json = #"{"id":"6F1B7D0E-0000-4000-8000-000000000001","name":"a.png","attachmentID":"6F1B7D0E-0000-4000-8000-000000000002","mediaType":"image/png"}"#
        let item = try JSONDecoder().decode(ConfirmationBundle.Item.self, from: Data(json.utf8))
        XCTAssertEqual(item.attachmentID?.uuidString, "6F1B7D0E-0000-4000-8000-000000000002")
        XCTAssertTrue(item.isImage)
        let plain = try JSONDecoder().decode(ConfirmationBundle.Item.self, from: Data(#"{"id":"6F1B7D0E-0000-4000-8000-000000000001","name":"x"}"#.utf8))
        XCTAssertNil(plain.attachmentID)
    }

    // MARK: server_error (server card DCF70AB8): the database failed for exactly this entry, it stays open

    private func serverError(_ index: Int) -> BundleDecideResult { BundleDecideResult(id: ids[index], state: nil, code: "server_error") }

    func testAnEntryWithServerErrorStaysOpenAndIsNamed() throws {
        var state = FeedState()
        let b = bundle(Array(ids.prefix(3)))
        state.replace(with: page([], [b]))
        state.decide(b, .confirm, results: [done(0), done(1), serverError(2)])

        let outcome = try XCTUnwrap(state.decisionCards.first?.bundle?.outcome)
        XCTAssertEqual(text(BundleRules.outcome(outcome)), "2 gelöscht, 1 nicht ausgeführt: Der Server hatte dabei einen Fehler.")
        XCTAssertEqual(state.decisionCards.first?.bundle?.stillOpen, 1, "the failed entry is not decided")
        XCTAssertEqual(state.decisionCards.last?.bundle?.bundle.items.map(\.id), [ids[2]], "it stays open below")

        // The server lists the one left as a single request; deciding it ends the hint on the outcome above.
        let left = single(ids[2], created: 900)
        state.replace(with: page([left], []))
        XCTAssertEqual(state.decisionCards.map(\.single?.item.id), [nil, ids[2]])
        state.decide(left, result: ActionRequest(id: ids[2], tool: "delete_attachment", state: .executed, summary: "", impact: left.impact, agentLabel: nil, result: nil, createdAt: nil, decidedAt: nil, executedAt: nil, expiresAt: left.expiresAt))
        XCTAssertEqual(state.decisionCards.compactMap(\.bundle).first?.stillOpen, 0)
    }

    func testRetryingAfterOnlyServerErrorsKeepsOneOutcomeCard() {
        var state = FeedState()
        let b = bundle(Array(ids.prefix(2)))
        state.replace(with: page([], [b]))
        state.decide(b, .reject, results: [serverError(0), serverError(1)])
        state.decide(b, .reject, results: [serverError(0), serverError(1)])
        let cardIDs = state.decisionCards.map(\.id)
        XCTAssertEqual(cardIDs.count, Set(cardIDs).count, "no card twice")
        XCTAssertEqual(cardIDs.count, 2, "one outcome and the open bundle")
    }

    func testAFailedLaterCallStillReportsWhatTheEarlierOnesDid() async throws {
        let many = (0..<501).map { _ in UUID() }
        let first = many[0]
        MockURLProtocol.handler = { _ in
            MockURLProtocol.seen.count == 1 ? (200, Data(#"{"results":[{"id":"\#(first)","state":"executed","code":"deleted"}]}"#.utf8)) : (500, Data())
        }
        let results = try await client.decideActionRequests(many, .confirm)
        XCTAssertEqual(results.map(\.code), ["deleted", "server_error"])
        XCTAssertEqual(results.last?.id, many[500])
    }

    func testAServerFailureOfTheWholeCallSaysThatPartMayHaveRun() throws {
        let t = try XCTUnwrap(BundleRules.serverFailure(APIError.server(status: 500, reason: nil)))
        XCTAssertEqual(text(t), "Der Server hatte einen Fehler (Code 500). Ein Teil kann schon entschieden sein: Offen ist, was jetzt noch in der Liste steht. Tippe dafür noch einmal auf deine Wahl.")
        XCTAssertNil(BundleRules.serverFailure(APIError.transport("offline")))
        XCTAssertNil(BundleRules.serverFailure(APIError.server(status: 429, reason: nil)))
    }
}
