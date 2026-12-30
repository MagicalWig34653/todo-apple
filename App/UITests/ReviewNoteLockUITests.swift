import UIKit
import XCTest

/// Card 05B87E9E: while the note field of a pending review holds text, "Annehmen" is locked; the text can only be sent as a
/// change request. Real app against the real local backend (`scripts/ui-tests.sh`, standard seeds): every test creates its own
/// project, card and review over REST, asks the server for the state afterwards and deletes the project again. Needs
/// `TODO_UITEST_SERVER` / `TODO_UITEST_TOKEN` (skipped without). With `TODO_TOUR_OUT=<dir>` the pictures are also written as
/// `review-<iphone|ipad>-<look>-<name>.png`; they are attached to the result in any case.
@MainActor
final class ReviewNoteLockUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var token = ""
    private var projects: [String] = []

    /// The iPhone task page says "Freigeben" like the web app, the other places "Annehmen".
    private var accept: String { inline ? "Freigeben" : "Annehmen" }
    private let requestChanges = "Änderungen anfordern"
    private let send = "Änderungen senden"
    private let cancel = "Abbrechen"
    /// The iPhone task page (card 5A6D2F68) shows the note field at once, like the web app: no step to open it and no
    /// "Abbrechen"; the button beside the field is "Änderungen anfordern" and stays active (an empty note is asked for).
    private var inline = false
    private var sendButton: XCUIElement { button(inline ? requestChanges : send) }
    /// Where the tests scroll to before a picture.
    private var lastButton: XCUIElement { button(inline ? accept : cancel) }
    private let hint = "Mit Text: Änderungen anfordern"
    private let placeholder = "Was soll geändert werden?"

    // Synchronous on purpose: a failing assertion with `continueAfterFailure = false` inside an async test leaves XCTest
    // hanging in its tear down.
    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_UITEST_SERVER"], let token = env["TODO_UITEST_TOKEN"] else {
            throw XCTSkip("TODO_UITEST_SERVER / TODO_UITEST_TOKEN not set")
        }
        self.server = server; self.token = token
    }

    override func tearDownWithError() throws {
        app?.terminate()
        for id in projects { _ = try? raw("DELETE", "/v1/projects/\(id)") }
        projects = []
    }

    // MARK: Tests

    func testTextLocksAcceptUntilTheFieldIsEmpty() throws {
        for look in ["hell", "dunkel"] {
            let card = try makeReview("Sperre \(look)")
            openCard(card, look: look)
            openNote()
            XCTAssertTrue(button(accept).exists, "\(look): 'Annehmen' stays while the note field is open")
            XCTAssertTrue(button(accept).isEnabled, "\(look): empty field, accept active")
            XCTAssertFalse(app.staticTexts[hint].exists, "\(look): no hint on an empty field")
            if !inline { XCTAssertFalse(sendButton.isEnabled, "\(look): nothing to send yet") }
            reveal(lastButton)
            shot(look, "1-vorher")

            type("Bitte noch ändern")
            XCTAssertTrue(waitEnabled(button(accept), false), "\(look): text locks accept")
            XCTAssertTrue(app.staticTexts[hint].waitForExistence(timeout: 5), "\(look): the hint says why")
            XCTAssertTrue(sendButton.isEnabled, "\(look): the text can be sent")
            // Scrolled to the last button, field, hint and the greyed "Annehmen" are on screen together.
            // On the iPhone page the hint is the lowest of the three, elsewhere "Abbrechen".
            reveal(inline ? app.staticTexts[hint] : button(cancel))
            shot(look, "2-waehrend")
            let shown = lowerEdge(app.windows.firstMatch.frame.height)
            for element in [noteField, app.staticTexts[hint], button(accept)] {
                XCTAssertLessThanOrEqual(element.frame.maxY, shown + 0.5, "\(look): in the picture \(element)")
                XCTAssertGreaterThan(element.frame.minY, 80, "\(look): in the picture \(element)")
            }

            // Neither a tap on the locked button nor Return (plain or with the command key) accepts.
            reveal(button(accept))
            button(accept).tap()
            focusNote()
            app.typeText("\n")
            app.typeKey(.return, modifierFlags: .command)
            Thread.sleep(forTimeInterval: 3)
            let untouched = try state(of: card)
            XCTAssertEqual(untouched.state, "pending", "\(look): server unchanged after tap and Return")
            XCTAssertFalse(app.otherElements["review.undo.bar"].exists, "\(look): nothing was decided")
            XCTAssertFalse(button(accept).isEnabled, "\(look): still locked")

            // Only blanks count as empty.
            clearNote()
            type("   ")
            XCTAssertTrue(waitEnabled(button(accept), true), "\(look): blanks only, accept active")
            XCTAssertTrue(app.staticTexts[hint].waitForNonExistence(timeout: 5), "\(look): hint gone with blanks")
            if !inline { XCTAssertFalse(sendButton.isEnabled, "\(look): blanks cannot be sent") }

            type("a")
            XCTAssertTrue(waitEnabled(button(accept), false), "\(look): a letter after blanks locks again")
            clearNote()
            XCTAssertTrue(waitEnabled(button(accept), true), "\(look): emptied field, accept active again")
            XCTAssertTrue(app.staticTexts[hint].waitForNonExistence(timeout: 5), "\(look): hint gone")
            reveal(lastButton)
            shot(look, "3-nachher")

            // The unlocked button really accepts.
            reveal(button(accept))
            button(accept).tap()
            let decided = try poll(card, until: "accepted")
            XCTAssertEqual(decided.state, "accepted", "\(look): accepted after emptying the field")
            XCTAssertNil(decided.note, "\(look): no note goes along")
            app.terminate()
        }
    }

    func testCancelDiscardsTheText() throws {
        let card = try makeReview("Abbrechen")
        openCard(card)
        openNote()
        if inline {
            // No "Abbrechen" on the iPhone page: an empty note is refused with a sentence and nothing is decided.
            reveal(sendButton)
            sendButton.tap()
            XCTAssertTrue(app.staticTexts["review.noteRequired"].waitForExistence(timeout: 5), "the note is asked for")
            XCTAssertEqual(try state(of: card).state, "pending")
            return
        }
        type("Verworfener Text")
        reveal(lastButton)
        button(cancel).tap()
        XCTAssertTrue(noteField.waitForNonExistence(timeout: 5), "field closed")
        XCTAssertTrue(waitEnabled(button(accept), true), "accept active after cancel")
        XCTAssertFalse(app.staticTexts[hint].exists)
        openNote()
        XCTAssertFalse(noteValue.contains("Verworfener"), "the text is gone: \(noteValue)")
        XCTAssertTrue(button(accept).isEnabled, "accept active on the reopened field")
        XCTAssertFalse(sendButton.isEnabled, "nothing left to send")
        let untouched = try state(of: card)
        XCTAssertEqual(untouched.state, "pending")
    }

    func testSendingTheTextRequestsChanges() throws {
        let card = try makeReview("Senden")
        openCard(card)
        openNote()
        type("Bitte mit Test")
        let typed = noteValue
        reveal(sendButton)
        sendButton.tap()
        let decided = try poll(card, until: "changes_requested")
        XCTAssertEqual(decided.state, "changes_requested", "the server has the change request")
        XCTAssertEqual(decided.note, typed.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// A review with variants is accepted by choosing one; with the note field in use no choice can be triggered.
    func testVariantsCannotBeChosenWithText() throws {
        let card = try makeReview("Varianten", variants: [["id": "a", "label": "Erster Weg"], ["id": "b", "label": "Zweiter Weg"]])
        openCard(card)
        openNote()
        let choose = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wählen: '"))
        // The choices are a lazy grid: they exist once they are near the screen.
        if inline { reveal(noteField) }
        XCTAssertTrue(choose.firstMatch.waitForExistence(timeout: 10), "choices offered")
        type("Beides nicht")
        XCTAssertEqual(choose.allElementsBoundByIndex.filter(\.isEnabled).count, 0, "no active choice with text")
        XCTAssertFalse(button(accept).exists, "no plain accept on a review with variants")
        reveal(app.staticTexts[hint])
        shot("hell", "4-varianten-mit-text")
        if inline {
            clearNote()
            XCTAssertTrue(waitEnabled(choose.firstMatch, true), "choices back without text")
            XCTAssertEqual(try state(of: card).state, "pending")
            return
        }
        button(cancel).tap()
        XCTAssertTrue(choose.firstMatch.waitForExistence(timeout: 5), "choices back after cancel")
        XCTAssertTrue(choose.firstMatch.isEnabled)
        openNote()
        XCTAssertFalse(noteValue.contains("Beides"), "the text is gone: \(noteValue)")
        let untouched = try state(of: card)
        XCTAssertEqual(untouched.state, "pending")
    }

    /// The narrow places and large text: board column of the command center and the largest text size on the card.
    /// Nothing may leave the screen, and the locked state is the same everywhere.
    func testLockedStateInColumnsAndAtLargeText() throws {
        for (name, look, category) in [("spalte", "hell", UIContentSizeCategory.large), ("spalte", "dunkel", .large),
                                       ("gross", "hell", .accessibilityExtraExtraExtraLarge), ("gross", "dunkel", .accessibilityExtraExtraExtraLarge)] {
            let card = try makeReview("Ansicht \(name) \(look)")
            let onColumn = name == "spalte"
            launch(select: onColumn ? "cc:\(card.project)" : "task:\(card.title)", look: look, category: category)
            openNote()
            type("Bitte noch ändern")
            XCTAssertTrue(waitEnabled(button(accept), false), "\(name) \(look): locked")
            let width = app.windows.firstMatch.frame.width
            for element in [button(accept), sendButton, app.staticTexts[hint]] + (inline ? [] : [button(cancel)]) {
                reveal(element)
                XCTAssertGreaterThanOrEqual(element.frame.minX, 0, "\(name) \(look): inside the screen \(element)")
                XCTAssertLessThanOrEqual(element.frame.maxX, width + 0.5, "\(name) \(look): inside the screen \(element)")
                if element.elementType == .button {
                    XCTAssertGreaterThanOrEqual(element.frame.height, 44 - 0.5, "\(name) \(look): tap target \(element)")
                }
            }
            reveal(app.staticTexts[hint])
            shot(look, "5-\(name)-gesperrt")
            if name == "gross" {
                reveal(button(accept))
                shot(look, "5-\(name)-gesperrt-knoepfe")
            }
            clearNote()
            XCTAssertTrue(waitEnabled(button(accept), true), "\(name) \(look): active again")
            reveal(lastButton)
            shot(look, "6-\(name)-aktiv")
            app.terminate()
        }
    }

    // MARK: App

    private func launch(select: String, look: String = "hell", category: UIContentSizeCategory = .large) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = server
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = token
        app.launchEnvironment["TODO_DEBUG_SELECT"] = select
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-UIPreferredContentSizeCategoryName", category.rawValue, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        if !button(requestChanges).waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(button(requestChanges).waitForExistence(timeout: 30), "the pending review is shown (\(select))")
    }

    private func openCard(_ card: Card, look: String = "hell") { launch(select: "task:\(card.title)", look: look) }

    private func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }

    private var noteField: XCUIElement { app.descendants(matching: .any).matching(identifier: "review.note").firstMatch }

    /// The typed text; an empty field reports its placeholder or nothing.
    private var noteValue: String {
        let value = noteField.value as? String ?? ""
        return value == placeholder ? "" : value
    }

    private func openNote() {
        inline = noteField.exists && !button(cancel).exists
        if inline { return }
        reveal(button(requestChanges))
        button(requestChanges).tap()
        XCTAssertTrue(noteField.waitForExistence(timeout: 10), "note field opens")
    }

    /// Puts the cursor at the end of the text.
    private func focusNote() {
        reveal(noteField)
        noteField.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.9)).tap()
    }

    private func type(_ text: String) {
        focusNote()
        app.typeText(text)
    }

    private func clearNote() {
        for attempt in 0..<3 {
            // With the keyboard up the cursor still sits behind the text; at large text a tap could set it inside.
            if attempt > 0 || !app.keyboards.firstMatch.exists { focusNote() }
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (noteField.value as? String ?? "").count + 2))
            if noteValue.isEmpty { return }
        }
        XCTFail("field not emptied: \(noteValue.debugDescription)")
    }

    private func waitEnabled(_ element: XCUIElement, _ enabled: Bool) -> Bool {
        let e = expectation(for: NSPredicate(format: "exists == true AND isEnabled == %@", NSNumber(value: enabled)), evaluatedWith: element)
        return XCTWaiter().wait(for: [e], timeout: 8) == .completed
    }

    /// Scrolls until the element is clear of the keyboard and the bars: sideways for a board column, otherwise short drags
    /// above the keyboard, so that the keyboard (interactive dismiss) stays and nothing is tapped. The drags start in the
    /// card's padding beside the note field: a drag that starts on the field selects text instead of scrolling. A disabled
    /// control is not "hittable": its place on screen counts.
    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "exists: \(element)")
        let window = app.windows.firstMatch
        for _ in 0..<30 {
            let size = window.frame.size
            let bottom = lowerEdge(size.height)
            // The command center keeps its header and section picker above the board.
            let picker = app.buttons["Überblick"]
            let top = picker.exists ? picker.frame.maxY + 8 : 125
            let frame = element.frame
            let field = noteField.exists ? noteField.frame.minX : 0
            // Without a field: the left margin, or beside the element where a centred sheet (iPad) leaves that margin outside it.
            let margin = frame.minX.isFinite && frame.minX > size.width * 0.15 && frame.minX < size.width ? frame.minX - 6 : size.width * 0.08
            let x = field > 8 && field < size.width ? field - 6 : margin
            // An element that nearly fills the free area or more (large text) only has to start in it: with less slack than
            // the shortest drag, asking for both edges would swing back and forth.
            let tall = frame.height > bottom - top - 40
            if !frame.minY.isFinite {
                // Scrolled far away upwards (large text): the lazy stack reports no place for it.
                drag(from: CGVector(dx: x / size.width, dy: (top + 20) / size.height), to: CGVector(dx: x / size.width, dy: (top + 150) / size.height))
            } else if frame.minX < 0 || frame.maxX > size.width + 0.5 {
                let left = frame.maxX > size.width
                // At the height of the element: the board is only as tall as its lanes.
                let y = min(max(frame.midY, top + 20), bottom - 20) / size.height
                drag(from: CGVector(dx: left ? 0.8 : 0.2, dy: y), to: CGVector(dx: left ? 0.3 : 0.7, dy: y))
            } else if frame.minY < top {
                let step = min(max(top - frame.minY, 40), 130)
                drag(from: CGVector(dx: x / size.width, dy: (top + 20) / size.height), to: CGVector(dx: x / size.width, dy: (top + 20 + step) / size.height))
            } else if tall ? frame.minY > top + 40 : frame.maxY > bottom {
                let step = min(max(frame.maxY - bottom, 40), 130)
                drag(from: CGVector(dx: x / size.width, dy: (bottom - 12) / size.height), to: CGVector(dx: x / size.width, dy: (bottom - 12 - step) / size.height))
            } else {
                return
            }
        }
        shot("fehler", "nicht-erreicht")
        XCTFail("reachable by scrolling: \(element) at \(element.frame), window \(window.frame), keyboard \(app.keyboards.firstMatch.exists ? "\(app.keyboards.firstMatch.frame)" : "none")")
    }

    /// Where the content ends: the tab bar or the keyboard, and above that the card's pinned comment composer.
    private func lowerEdge(_ height: CGFloat) -> CGFloat {
        let keyboard = app.keyboards.firstMatch
        // The predictive bar sits above the keyboard's frame.
        // The iPad shows the card in a centred sheet that ends well above the bottom of the window.
        let centred = UIDevice.current.userInterfaceIdiom == .pad && app.buttons["Fertig"].exists
        let edge = keyboard.exists ? keyboard.frame.minY - 52 : centred ? height * 0.72 : height - 90
        let composers = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Nachricht schreiben"))
            .allElementsBoundByIndex.map(\.frame)
        // Only a composer sitting right on that edge is the pinned one; the others scroll with the content.
        guard let pinned = composers.filter({ $0.minY < edge && $0.maxY > edge - 90 }).map(\.minY).min() else { return edge }
        return pinned - 16
    }

    private func drag(from: CGVector, to: CGVector) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: from)
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: to), withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    private func shot(_ look: String, _ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let full = "review-\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")-\(look)-\(name)"
        let picture = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = full
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? picture.pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(full).png"))
    }

    // MARK: Server (real HTTP, bearer token of the app's account)

    private struct Card { let taskID: String; let title: String; let project: String }
    private struct Row: Decodable { let taskID: String; let state: String; let decisionNote: String? }

    private func raw(_ method: String, _ path: String, body: [String: Any]? = nil) throws -> (Data, Int) {
        var request = URLRequest(url: try XCTUnwrap(URL(string: server + path)))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        var data = Data(), status = 0
        let done = expectation(description: "\(method) \(path)")
        URLSession.shared.dataTask(with: request) { body, response, _ in
            data = body ?? Data(); status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
        return (data, status)
    }

    private func create(_ path: String, _ body: [String: Any]) throws -> String {
        let (data, status) = try raw("POST", path, body: body)
        XCTAssertTrue((200..<300).contains(status), "POST \(path) -> \(status): \(String(data: data, encoding: .utf8) ?? "")")
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return try XCTUnwrap(object?["id"] as? String, "id of \(path)")
    }

    private func makeReview(_ name: String, variants: [[String: String]] = []) throws -> Card {
        let stamp = UUID().uuidString.prefix(4)
        let project = "\(name) \(stamp)", title = "Review \(name) \(stamp)"
        let projectID = try create("/v1/projects", ["name": project])
        projects.append(projectID)
        let taskID = try create("/v1/tasks", ["projectID": projectID, "title": title])
        var body: [String: Any] = ["summary": "Texte sind eingebaut und getestet.", "agentName": "Claude"]
        if !variants.isEmpty { body["variants"] = variants }
        _ = try create("/v1/tasks/\(taskID)/review", body)
        return Card(taskID: taskID, title: title, project: project)
    }

    private func state(of card: Card) throws -> (state: String, note: String?) {
        for state in ["pending", "accepted", "changes_requested"] {
            let (data, status) = try raw("GET", "/v1/reviews?state=\(state)&includeSubprojects=true&limit=200")
            XCTAssertEqual(status, 200, "GET /v1/reviews?state=\(state)")
            let rows = try JSONDecoder().decode([Row].self, from: data)
            if let row = rows.first(where: { $0.taskID.caseInsensitiveCompare(card.taskID) == .orderedSame }) { return (row.state, row.decisionNote) }
        }
        return ("missing", nil)
    }

    private func poll(_ card: Card, until wanted: String) throws -> (state: String, note: String?) {
        var last = try state(of: card)
        for _ in 0..<20 where last.state != wanted {
            Thread.sleep(forTimeInterval: 1)
            last = try state(of: card)
        }
        return last
    }
}
