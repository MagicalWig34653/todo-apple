import UIKit
import XCTest

/// Responsibility end to end (card E9300901, backend ADR 0043): two accounts against a real local backend. Run through
/// `scripts/ui-tests-assignments.sh` (backend, seed, proxy, simulator). The tests build on each other and run in the
/// order of their names. Pictures go to `TODO_TOUR_OUT` as `<name>-<look>.png`.
final class AssignmentUITests: XCTestCase {
    private struct Account: Decodable { let userID: String; let token: String }
    private struct Item: Decodable { let taskID: String; let title: String; let itemID: String? }
    private struct Seed: Decodable { let anna, bert: Account; let projectID: String; let items: [String: Item] }

    private var seed: Seed!
    private var proxy = "", backend = "", out: String?, dark = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let json = env["TODO_ASSIGN_JSON"], let proxy = env["TODO_ASSIGN_PROXY"], let backend = env["TODO_ASSIGN_BACKEND"] else {
            throw XCTSkip("TODO_ASSIGN_* not set (run through scripts/ui-tests-assignments.sh)")
        }
        seed = try JSONDecoder().decode(Seed.self, from: Data(json.utf8))
        self.proxy = proxy; self.backend = backend
        out = env["TODO_TOUR_OUT"]; dark = env["TODO_PROOF_LOOK"] == "dunkel"
    }

    // MARK: "Für mich"

    func test1ForMeShowsOnlyWhatIsAssigned() throws {
        let app = launch(seed.bert)
        // The picture comes first (the run against the old app gives the "before" pictures).
        _ = element(app, "forMe.item.\(id("question"))").waitForExistence(timeout: 30)
        shoot("01-fuer-dich")
        XCTAssertTrue(element(app, "forMe.title").waitForExistence(timeout: 20), "the section is there")
        XCTAssertTrue(element(app, "forMe.item.\(id("question"))").waitForExistence(timeout: 20))
        scroll(app, to: element(app, "forMe.item.\(id("review"))"))
        scroll(app, to: element(app, "forMe.item.\(try item("task").taskID.uppercased())"))
        shoot("02-fuer-mich-unten")
        XCTAssertFalse(element(app, "forMe.item.\(id("open"))").exists, "nothing unassigned")
        XCTAssertFalse(element(app, "forMe.item.\(id("annaReview"))").exists, "nothing of somebody else")
        // The unassigned question is under "Ganzes Team" (card 59C7CAC4: the two segments of the PWA), not under "Nur an mich".
        if app.buttons["Ganzes Team"].exists {
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Soll der Teich tief werden?'")).firstMatch.exists, "only own entries in this segment")
            for _ in 0..<8 where !app.buttons["Ganzes Team"].isHittable { app.swipeDown() }
            app.buttons["Ganzes Team"].tap()
        }
        // The text of a card is part of its button, not a text of its own.
        let unassigned = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Soll der Teich tief werden?'")).firstMatch
        scroll(app, to: unassigned)
        // A "Braucht dich" card is one button with kind and text in its label.
        func cardsBelow(_ text: String) -> Int {
            app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rückfrage' AND label CONTAINS %@", text)).count
        }
        XCTAssertGreaterThan(cardsBelow("Teich"), 0, "the unassigned question is a card below")
        if !app.buttons["Ganzes Team"].exists {
            XCTAssertEqual(cardsBelow("Lavendel"), 0, "the assigned question is not repeated under 'Braucht dich'")
        }
        shoot("02b-braucht-dich")
    }

    // MARK: Order (card 5541A382)

    /// "Weitergeben" sits between the text and the answer controls, in "Für mich" and on the card, like the PWA.
    /// Reads only; pictures at the standard and a large text size.
    func test1bHandoverSitsBetweenTextAndAnswerControls() throws {
        continueAfterFailure = true
        let cases = [("question", "Soll Lavendel ins Beet?", "Ja"), ("review", "Der Zaun ist gestrichen.", "Freigeben")]
        for (size, large) in [("standard", false), ("gross", true)] {
            for (key, text, decision) in cases {
                let card = try item(key)
                for onCard in [false, true] {
                    // The iPhone page says "Freigeben" like the PWA, the wide card "Annehmen".
                    let control = key == "review" && onCard && UIDevice.current.userInterfaceIdiom != .phone ? "Annehmen" : decision
                    let app = launch(seed.bert, select: onCard ? "task:\(card.title)" : nil, large: large)
                    let box = element(app, onCard ? "card.\(key).\(id(key))" : "forMe.item.\(id(key))")
                    XCTAssertTrue(box.waitForExistence(timeout: 90), "\(key): shown")
                    let handover = element(app, "assign.handover.\(id(key))")
                    scroll(app, to: handover)
                    // Brought to the upper half, so that the picture shows text, line and controls.
                    for _ in 0..<8 where handover.frame.midY > app.windows.firstMatch.frame.height * (large ? 0.55 : 0.5) {
                        drag(app, from: 0.65, to: 0.5)
                    }
                    Thread.sleep(forTimeInterval: 1.5)
                    let place = onCard ? "karte" : "fuer-mich"
                    shoot("20-\(place)-\(key)-\(size)")
                    let prompt = box.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
                    let answer = box.buttons[control].firstMatch
                    XCTAssertTrue(prompt.exists && answer.exists, "\(place) \(key) \(size): text and control exist")
                    XCTAssertGreaterThanOrEqual(handover.frame.minY, prompt.frame.maxY - 1, "\(place) \(key) \(size): below the text")
                    XCTAssertLessThanOrEqual(handover.frame.maxY, answer.frame.minY + 1, "\(place) \(key) \(size): above '\(control)'")
                    XCTAssertGreaterThanOrEqual(handover.frame.height, 44 - 0.5, "\(place) \(key) \(size): tap target")
                    app.terminate()
                }
            }
        }
    }

    /// Card 8D1C2B07: the visible gap above the line "Für <Name> · Weitergeben" equals the gap below it (to the rule over
    /// "Mit dem Brain sprechen" on a question, to "Annehmen" on a review), in "Für mich" and on the card. Reads only; pictures at the standard and a large text size.
    func test1cHandoverHasTheSameGapAboveAndBelow() throws {
        continueAfterFailure = true
        for (size, large) in [("standard", false), ("gross", true)] {
            for (key, decision) in [("question", "Ja"), ("review", "Annehmen")] {
                let card = try item(key)
                for onCard in [false, true] {
                    let app = launch(seed.bert, select: onCard ? "task:\(card.title)" : nil, large: large)
                    let box = element(app, onCard ? "card.\(key).\(id(key))" : "forMe.item.\(id(key))")
                    XCTAssertTrue(box.waitForExistence(timeout: 45), "\(key): shown")
                    let handover = element(app, "assign.handover.\(id(key))")
                    bring(app, handover, below: large ? 0.55 : 0.5)
                    Thread.sleep(forTimeInterval: 1.5)   // the frames and the picture must show the same scroll position
                    // "Für mich" and the iPhone page say "Freigeben" like the PWA (cards 59C7CAC4, 5A6D2F68).
                    let phone = UIDevice.current.userInterfaceIdiom == .phone
                    let control = key == "review" && (!onCard || phone) ? "Freigeben" : decision
                    let place = onCard ? "karte" : "fuer-mich"
                    shoot("30-\(place)-\(key)-\(size)")
                    let line = element(app, "assign.line.\(id(key))").frame, button = box.buttons[control].firstMatch.frame
                    let menu = handover.frame
                    // Card 18ADA170: a question offers a conversation between the line and its answers. That block starts
                    // with a hairline rule, `Space.xs` above the button, so the gap below the line ends at the rule.
                    let talk = box.buttons["phone.entry.question"]
                    // The iPhone page has the conversation below the question, not a button between line and answers.
                    if onCard && !phone { XCTAssertEqual(talk.exists, key == "question", "\(place) \(key) \(size): conversation entry on questions only") }
                    // On the iPhone page the answers follow the line directly (the conversation entry is below them), on a
                    // review the note field does.
                    let note = element(app, "review.note.capsule")
                    let below = onCard && !(key == "review" && UIDevice.current.userInterfaceIdiom == .phone) ? (talk.exists ? talk.frame.minY - 4 - 1 / CGFloat(3) : button.minY)
                        : key == "review" ? note.frame.minY : button.minY   // the field as it is drawn, not the text line in it
                    let picture = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
                    let scale = CGFloat(picture.width) / app.windows.firstMatch.frame.width
                    let gaps = try XCTUnwrap(inkGaps(in: picture, scale: scale, columns: line.minX...menu.maxX,
                                                     textColumns: line.minX...(app.windows.firstMatch.frame.width - line.minX), background: line.minX - 6,
                                                     row: min(line.minY, menu.minY)...max(line.maxY, menu.maxY),
                                                     controlTop: below),
                                             "\(place) \(key) \(size): ink found")
                    print("GAP \(place) \(key) \(size): above \(gaps.above) below \(gaps.below)")
                    XCTAssertEqual(gaps.above, gaps.below, accuracy: 1.5, "\(place) \(key) \(size): gap above \(gaps.above), below \(gaps.below)")
                    app.terminate()
                }
            }
        }
    }

    /// Card 8D1C2B07: at large text sizes no word of the details line in "Für mich" is broken: every text is at least as
    /// wide as its longest word.
    func test1dNoWordBreaksInForMeAtLargeText() throws {
        continueAfterFailure = true
        for (size, category) in [("gross", UIContentSizeCategory.accessibilityExtraLarge), ("groesste", .accessibilityExtraExtraExtraLarge)] {
            let app = launch(seed.bert, category: category)
            let caption = UIFont.preferredFont(forTextStyle: .caption1, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
            for (key, words) in [("question", ["gestellt", "blockiert"]), ("review", ["angefragt"])] {
                let box = element(app, "forMe.item.\(id(key))")
                XCTAssertTrue(box.waitForExistence(timeout: 45), "\(key): shown")
                for word in words {
                    let text = box.descendants(matching: .staticText).matching(NSPredicate(format: "label CONTAINS %@", word)).firstMatch
                    bring(app, text, below: 0.5)
                    shoot("31-fuer-mich-\(key)-\(word)-\(size)")
                    let needed = (word as NSString).size(withAttributes: [.font: caption]).width
                    print("WORD \(size) \(word): text \(text.frame.width), word \(needed)")
                    XCTAssertGreaterThanOrEqual(text.frame.width, needed - 1, "\(size): '\(word)' is broken, text \(text.frame.width) pt, word \(needed) pt")
                }
            }
            app.terminate()
        }
    }

    /// Scrolls until the element is reachable and in the upper part of the screen, then lets the picture settle.
    private func bring(_ app: XCUIApplication, _ element: XCUIElement, below limit: CGFloat) {
        scroll(app, to: element)
        for _ in 0..<8 where element.frame.midY > app.windows.firstMatch.frame.height * limit {
            drag(app, from: 0.65, to: 0.5)
        }
        Thread.sleep(forTimeInterval: 1.5)
    }

    // MARK: Field "Zuständig"

    func test2ResponsibleFieldAssignsAndSavingKeepsIt() throws {
        let card = try item("task")
        let app = launch(seed.bert, select: "task:\(card.title)")
        let title = element(app, "task.title")
        XCTAssertTrue(title.waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2)
        shoot("03-karte")
        let field = element(app, "assign.field")
        scroll(app, to: field)
        wait(field, NSPredicate(format: "label CONTAINS 'Bert' OR value CONTAINS 'Bert'"), "shows the responsible person")
        // Saving the card must not drop the person (the app only sends what changed).
        type(app, " heute", into: title)
        app.buttons["Fertig"].firstMatch.tap()
        try waitForServer("title saved") { try self.card(card.taskID, self.seed.bert)["title"] as? String == "Rosen schneiden heute" }
        XCTAssertEqual(try assignee(of: card.taskID), seed.bert.userID.uppercased(), "still Bert after saving")
        app.terminate()

        let again = launch(seed.bert, select: "task:Rosen schneiden heute")
        let field2 = element(again, "assign.field")
        XCTAssertTrue(element(again, "task.title").waitForExistence(timeout: 45))
        scroll(again, to: field2)
        field2.tap()
        let anna = again.buttons["Anna"].firstMatch
        XCTAssertTrue(anna.waitForExistence(timeout: 10), "assignable people are offered")
        XCTAssertTrue(again.buttons["Niemand"].exists)
        shoot("04-zustaendig-auswahl")
        anna.tap()
        try waitForServer("assigned to Anna") { try self.assignee(of: card.taskID) == self.seed.anna.userID.uppercased() }
        wait(field2, NSPredicate(format: "label CONTAINS 'Anna' OR value CONTAINS 'Anna'"), "shows the new person")
        Thread.sleep(forTimeInterval: 1)
        shoot("05-zustaendig-danach")
        // Editing right after assigning (new version) saves without a conflict and keeps the person.
        let title2 = element(again, "task.title")
        scroll(again, to: title2, up: false)
        type(again, " früh", into: title2)
        again.buttons["Fertig"].firstMatch.tap()
        try waitForServer("title saved after assigning") { (try self.card(card.taskID, self.seed.bert)["title"] as? String)?.hasSuffix("früh") == true }
        XCTAssertEqual(try assignee(of: card.taskID), seed.anna.userID.uppercased())
    }

    // MARK: "Weitergeben"

    func test3HandoverEmptiesForMe() throws {
        let app = launch(seed.bert)
        for (key, kind) in [("question", "questions"), ("review", "reviews")] {
            let handover = element(app, "assign.handover.\(id(key))")
            scroll(app, to: handover)
            handover.tap()
            let anna = app.buttons["Anna"].firstMatch
            XCTAssertTrue(anna.waitForExistence(timeout: 10), "\(key): people offered")
            if key == "question" { shoot("06-weitergeben") }
            anna.tap()
            try waitForServer("\(key) handed over") {
                let mine = try self.forMe(self.seed.anna)
                return (mine[kind] as? [[String: Any]])?.contains { ($0["id"] as? String)?.uppercased() == self.id(key) } == true
            }
            XCTAssertTrue(element(app, "forMe.item.\(id(key))").waitForNonExistence(timeout: 20), "\(key) left 'Für mich'")
        }
        let empty = element(app, "forMe.empty")
        scroll(app, to: empty, up: false)
        XCTAssertTrue(app.staticTexts["Nichts wartet auf dich"].exists)
        shoot("07-leer")
    }

    func test4TheOtherPersonAnswersAndDecidesFromForMe() throws {
        let app = launch(seed.anna)
        let question = element(app, "forMe.item.\(id("question"))")
        XCTAssertTrue(element(app, "forMe.title").waitForExistence(timeout: 45))
        scroll(app, to: question)
        shoot("08-anna-fuer-mich")
        question.buttons["Ja"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 20))
        let review = element(app, "forMe.item.\(id("review"))")
        scroll(app, to: review)
        let accept = review.buttons["Freigeben"].firstMatch
        scroll(app, to: accept)
        accept.tap()
        XCTAssertTrue(review.waitForNonExistence(timeout: 20))
        let mine = try forMe(seed.anna)
        XCTAssertFalse((mine["questions"] as? [[String: Any]])?.contains { ($0["id"] as? String)?.uppercased() == id("question") } == true)
        XCTAssertFalse((mine["reviews"] as? [[String: Any]])?.contains { ($0["id"] as? String)?.uppercased() == id("review") } == true)
    }

    func test5ANamedReviewOfSomebodyElseCannotBeDecided() throws {
        let card = try item("annaReview")
        let app = launch(seed.bert, select: "task:\(card.title)")
        XCTAssertTrue(element(app, "task.title").waitForExistence(timeout: 45))
        let line = app.staticTexts["Entscheidet: Anna"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 30))
        scroll(app, to: line)
        shoot("09-entscheidet")
        XCTAssertFalse(app.buttons["Annehmen"].exists || app.buttons["Freigeben"].exists)
        XCTAssertFalse(element(app, "assign.handover.\(id("annaReview"))").exists, "only that person or the management hand it over")
    }

    // MARK: Push

    func test6PushTapOpensQuestionReviewAndAssignedCard() throws {
        for (key, kind, focus) in [("pushQuestion", "question", "card.focus.question"), ("pushReview", "review", "card.focus.review"),
                                   ("pushTask", "assignment", "")] {
            let target = try item(key)
            // Cold: during launch. Warm: with the app already on another screen.
            for warm in [false, true] {
                // Warm: the tap arrives when the other screen is up, however long a slow Mac needs for that.
                let file = NSTemporaryDirectory() + "push-\(UUID().uuidString).json"
                let app = launch(seed.anna, select: warm ? "search" : nil, push: warm ? "@" + file : payload(kind, target))
                if warm {
                    XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 90))
                    try payload(kind, target).write(toFile: file, atomically: true, encoding: .utf8)
                }
                let title = element(app, "task.title")
                if !title.waitForExistence(timeout: 45) { shoot("10-push-\(kind)-\(warm)-failed"); print(app.debugDescription) }
                XCTAssertTrue(title.exists, "\(kind) \(warm): the card is open")
                wait(title, NSPredicate(format: "value == %@", target.title), "\(kind): title of the pushed card")
                if !focus.isEmpty {
                    let shown = element(app, focus)
                    XCTAssertTrue(shown.waitForExistence(timeout: 20), "\(kind): brought up")
                    wait(shown, NSPredicate(format: "isHittable == true"), "\(kind): on screen")
                }
                Thread.sleep(forTimeInterval: 1.5)
                if !warm { shoot("10-push-\(kind)") }
                app.terminate()
            }
        }
        // A question answered meanwhile (test4): the card opens, outlines it and says so (like `QuestionLinkUITests`).
        let answered = try item("question")
        let app = launch(seed.anna, push: payload("question", answered))
        let outlined = element(app, "card.focus.question")
        XCTAssertTrue(outlined.waitForExistence(timeout: 45), "the asked question is outlined")
        XCTAssertTrue(app.staticTexts["Diese Frage ist schon beantwortet."].waitForExistence(timeout: 10), "says that it is answered")
        shoot("10-push-erledigt")
    }

    // MARK: Loading and failure

    func test7LoadingAndFailureAreShownAndRetryLoads() throws {
        try control(["for-me": ["delay": 25]])
        addTeardownBlock { [self] in try control([:]) }
        let app = launch(seed.anna)
        XCTAssertTrue(element(app, "forMe.loading").waitForExistence(timeout: 20), "loading state")
        shoot("11-laedt")
        app.terminate()
        try control(["for-me": ["status": 500]])
        let failing = launch(seed.anna)
        XCTAssertTrue(element(failing, "forMe.failed").waitForExistence(timeout: 30), "failure state")
        shoot("12-fehler")
        try control([:])
        element(failing, "forMe.retry").tap()
        XCTAssertTrue(element(failing, "forMe.item.\(id("pushQuestion"))").waitForExistence(timeout: 30), "retry loads")
        XCTAssertTrue(element(failing, "forMe.failed").waitForNonExistence(timeout: 20), "the failure is gone")
        XCTAssertFalse(element(failing, "forMe.loading").exists)
    }

    func test8AStaleForMeSaysSoAndRecovers() throws {
        addTeardownBlock { [self] in try control([:]) }
        let app = launch(seed.anna)
        let entry = element(app, "forMe.item.\(id("pushQuestion"))")
        XCTAssertTrue(entry.waitForExistence(timeout: 45))
        let stale = app.staticTexts["Nicht aktualisiert: Server nicht erreichbar."]
        XCTAssertFalse(stale.exists)
        shoot("16-aktuell")
        try control(["for-me": ["status": 500]])
        pullToRefresh(app)
        XCTAssertTrue(stale.waitForExistence(timeout: 20), "says that the entries were not refreshed")
        XCTAssertTrue(entry.exists, "and keeps them")
        Thread.sleep(forTimeInterval: 2)
        shoot("17-veraltet")
        try control([:])
        pullToRefresh(app)
        XCTAssertTrue(stale.waitForNonExistence(timeout: 20), "gone after the next success")
        XCTAssertTrue(entry.exists)
        Thread.sleep(forTimeInterval: 2)
        shoot("18-wieder-aktuell")
    }

    // MARK: Spinner of "Weitergeben"

    func test9HandoverSpinnerEndsAfterRefusalAndSuccess() throws {
        addTeardownBlock { [self] in try control([:]) }
        let app = launch(seed.anna)
        let key = "pushQuestion"
        let entry = element(app, "forMe.item.\(id(key))")
        let handover = element(app, "assign.handover.\(id(key))")
        scroll(app, to: handover)
        let spinner = entry.activityIndicators.firstMatch
        XCTAssertFalse(spinner.exists)
        shoot("13-weitergeben-vorher")
        // Refused (500 after a delay): the spinner shows and ends, the entry stays with its person.
        try control(["assign": ["delay": 8, "status": 500]])
        choose(app, handover, "Bert")
        XCTAssertTrue(spinner.waitForExistence(timeout: 6), "spinner while sending")
        shoot("14-weitergeben-laeuft")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20), "the refusal is told")
        Thread.sleep(forTimeInterval: 1)
        shoot("14a-weitergeben-meldung")
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(spinner.waitForNonExistence(timeout: 20), "spinner ends after a refusal")
        XCTAssertTrue(entry.exists)
        XCTAssertTrue(handover.isEnabled)
        XCTAssertTrue(try assigned(seed.anna, "questions", key), "still Anna's")
        shoot("14b-weitergeben-abgelehnt")
        // Success: the spinner shows and ends, the entry leaves "Für mich".
        try control(["assign": ["delay": 8]])
        scroll(app, to: handover)
        choose(app, handover, "Bert")
        XCTAssertTrue(spinner.waitForExistence(timeout: 6), "spinner while sending")
        try waitForServer("handed to Bert") { try self.assigned(self.seed.bert, "questions", key) }
        XCTAssertTrue(entry.waitForNonExistence(timeout: 20))
        XCTAssertEqual(app.activityIndicators.count, 0, "no spinner left")
        shoot("15-weitergeben-danach")
        app.terminate()
        // On the card the line stays: the spinner ends and the new person is shown.
        let review = try item("pushReview")
        try control(["assign": ["delay": 6]])
        let card = launch(seed.anna, select: "task:\(review.title)")
        XCTAssertTrue(element(card, "task.title").waitForExistence(timeout: 45))
        let onCard = element(card, "assign.handover.\(id("pushReview"))")
        scroll(card, to: onCard)
        choose(card, onCard, "Bert")
        XCTAssertTrue(card.activityIndicators.firstMatch.waitForExistence(timeout: 5), "spinner on the card")
        let line = element(card, "assign.line.\(id("pushReview"))")
        wait(line, NSPredicate(format: "label CONTAINS 'Bert'"), "the new person")
        XCTAssertTrue(card.activityIndicators.firstMatch.waitForNonExistence(timeout: 20), "spinner ends on the card")
    }

    // MARK: Helpers

    private func item(_ key: String) throws -> Item { try XCTUnwrap(seed.items[key], key) }
    private func id(_ key: String) -> String { seed.items[key]?.itemID?.uppercased() ?? "?" }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func launch(_ account: Account, select: String? = nil, push: String? = nil, large: Bool = false,
                        category: UIContentSizeCategory? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = account.token
        if let select { app.launchEnvironment["TODO_DEBUG_SELECT"] = select }
        if let push {
            app.launchEnvironment["TODO_DEBUG_DELIVER_RESPONSE"] = push
            app.launchEnvironment["TODO_DEBUG_DELIVER_DELAY"] = "0"
            app.launchEnvironment["TODO_DEBUG_DELIVER_ONLY"] = "didReceive"
        }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", dark ? "dark" : "light",
                                "-UIPreferredContentSizeCategoryName", (category ?? (large ? .accessibilityExtraLarge : .large)).rawValue]
        app.launch()
        return app
    }

    /// Same shape as `PushMessage.payload()` in the backend.
    private func payload(_ kind: String, _ target: Item) -> String {
        let project = seed.projectID.uppercased()
        let subject = target.itemID.map { ",\"subjectID\":\"\($0.uppercased())\"" } ?? ""
        return "{\"aps\":{\"alert\":{\"body\":\"Etwas wartet.\",\"title\":\"Todolino\"},\"category\":\"TODO_\(kind.uppercased())\",\"mutable-content\":1,\"thread-id\":\"\(project)\"},"
            + "\"kind\":\"\(kind)\",\"projectID\":\"\(project)\"\(subject),\"taskID\":\"\(target.taskID.uppercased())\"}"
    }

    private func scroll(_ app: XCUIApplication, to element: XCUIElement, up: Bool = true) {
        _ = element.waitForExistence(timeout: 8)
        let window = app.windows.firstMatch
        for _ in 0..<14 {
            if element.exists && element.isHittable { return }
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.7 : 0.35))
            let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.35 : 0.7))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.exists && element.isHittable, "reachable by scrolling: \(element)")
    }

    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                   withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    private func pullToRefresh(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        // Back to the top first, then pull.
        for _ in 0..<3 { window.swipeDown(velocity: .fast) }
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
    }

    private func choose(_ app: XCUIApplication, _ menu: XCUIElement, _ name: String) {
        menu.tap()
        let person = app.buttons[name].firstMatch
        XCTAssertTrue(person.waitForExistence(timeout: 10), "\(name) offered")
        person.tap()
    }

    private func assigned(_ account: Account, _ kind: String, _ key: String) throws -> Bool {
        (try forMe(account)[kind] as? [[String: Any]])?.contains { ($0["id"] as? String)?.uppercased() == id(key) } == true
    }

    private func type(_ app: XCUIApplication, _ text: String, into field: XCUIElement) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(text)
    }

    private func wait(_ element: XCUIElement, _ predicate: NSPredicate, _ message: String) {
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 20)
        XCTAssertEqual(result, .completed, "\(message), saw \(element.label) / \(String(describing: element.value))")
    }

    private func shoot(_ name: String) {
        guard let out else { return }
        Thread.sleep(forTimeInterval: 0.8)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(out)/\(name)-\(dark ? "dunkel" : "hell").png"))
    }

    // MARK: Backend (from the test process)

    private func send(_ url: String, token: String?, body: Data? = nil) throws -> Any {
        var request = URLRequest(url: URL(string: url)!)
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpMethod = "POST"; request.httpBody = body }
        final class Box: @unchecked Sendable { var data: Data? }
        let box = Box()
        let done = expectation(description: url)
        URLSession.shared.dataTask(with: request) { data, _, _ in box.data = data; done.fulfill() }.resume()
        wait(for: [done], timeout: 20)
        return try XCTUnwrap(box.data.flatMap { try? JSONSerialization.jsonObject(with: $0) }, "answer of \(url)")
    }

    private func card(_ taskID: String, _ account: Account) throws -> [String: Any] {
        let context = try XCTUnwrap(send("\(backend)/v1/tasks/\(taskID.lowercased())/context", token: account.token) as? [String: Any])
        return try XCTUnwrap(context["task"] as? [String: Any])
    }

    private func assignee(of taskID: String) throws -> String? { (try card(taskID, seed.bert)["assigneeID"] as? String)?.uppercased() }

    private func forMe(_ account: Account) throws -> [String: Any] {
        try XCTUnwrap(send("\(backend)/v1/for-me", token: account.token) as? [String: Any])
    }

    private func waitForServer(_ what: String, _ check: () throws -> Bool) throws {
        for _ in 0..<30 {
            if try check() { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("server state: \(what)")
    }

    private func control(_ rules: [String: Any]) throws {
        _ = try send(proxy + "/__control", token: nil, body: JSONSerialization.data(withJSONObject: rules))
    }
}
