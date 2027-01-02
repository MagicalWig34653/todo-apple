import XCTest

/// Card 652BCAD4: project rows and "Für dich" mark open questions and reviews, blocking ones separately; the marks follow
/// an answer, say when they are out of date, and stay readable when selected or with large text. Real app against the real
/// backend through `scripts/selection-proxy.py`, fresh seed per look:
/// `TODO_UITEST_SEEDS=SIDEBAR scripts/ui-tests.sh -only-testing:Todo-iOS-UITests/SidebarAttentionUITests/testLight`
/// (then `testDark`). With `TODO_TOUR_OUT=<dir>` upright pictures are written with a frame around what to look at and a
/// line "Hier prüfen: …"; on iPad cut to the sidebar.
@MainActor
final class SidebarAttentionUITests: XCTestCase {
    private var app: XCUIApplication!
    private var look = "hell"
    private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var proxy = ""
    private let long = "Vereinssatzung und Datenschutzerklärung überarbeiten"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard env["TODO_UITEST_DELAY_PROXY"] != nil, env["TODO_UITEST_TOKEN"] != nil else { throw XCTSkip("TODO_UITEST_DELAY_PROXY / TODO_UITEST_TOKEN not set") }
        proxy = env["TODO_UITEST_DELAY_PROXY"]!
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        if let run = testRun, run.totalFailureCount > 0, app != nil { shot("fehler", "Fehlerbild", []) }
        app?.terminate()
    }

    func testLight() throws { try run("hell") }
    func testDark() throws { try run("dunkel") }

    private func run(_ look: String) throws {
        self.look = look
        try rules([:])
        launch()
        expect("Gartenhaus", contains: "3 offen, davon 1 blockierend")
        expect("Website-Relaunch", contains: "Fragen und Reviews für dich: 1 offen")
        expect("Umzug", contains: "Fragen und Reviews für dich: 1 offen") // sum of the collapsed sub-project
        reveal("Sport")
        XCTAssertFalse(value("Sport").contains("Fragen und Reviews"), "nothing open, no mark")
        reveal("Gartenhaus")
        shot("1-offen", "Gartenhaus: rot = 1 blockierende Frage, blau = 2 weitere; Sport ohne Markierung.", [row("Gartenhaus")])
        feed(blocking: true, name: "4-fuerdich-blockierend")

        if pad {
            reveal("Gartenhaus")
            row("Gartenhaus").tap()
            Thread.sleep(forTimeInterval: 2)
            showProjects()
            shot("7-ausgewaehlt", "Gartenhaus ist ausgewählt: ist die blockierende Markierung noch klar erkennbar?", [row("Gartenhaus")])
        }

        // Out of date: the reload on return to the app fails, the marks stay and say so.
        showProjects()
        try rules(["command-center": ["status": 500]])
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        app.activate()
        showProjects()
        let stale = app.buttons["attentionStale"]
        reveal(stale)
        XCTAssertTrue(stale.waitForExistence(timeout: 20), "stale hint")
        if pad { assertNoRedEdge(row("Gartenhaus")) }
        shot("6-nicht-aktuell", "Nachladen fehlgeschlagen: Hinweis „Zahlen nicht aktuell · Neu laden“ über den Projekten.", [stale])
        try rules([:])
        stale.tap()
        XCTAssertTrue(stale.waitForNonExistence(timeout: 20), "reloaded")

        answer("Beton")
        showProjects()
        expect("Gartenhaus", contains: "Fragen und Reviews für dich: 2 offen")
        XCTAssertFalse(value("Gartenhaus").contains("blockierend"), "the blocking question is answered")
        if pad { assertNoRedEdge(row("Für dich")) }
        shot("2-beantwortet", "Nach der Antwort: bei Gartenhaus ist Rot weg, nur noch blau 2.", [row("Gartenhaus")])
        feed(blocking: false, name: "5-fuerdich-ohne-blockierung")

        answer("Ja, mobil zuerst")
        showProjects()
        reveal("Website-Relaunch")
        XCTAssertTrue(row("Website-Relaunch").exists, "the row is still there")
        let gone = NSPredicate { [unowned self] _, _ in MainActor.assumeIsolated { !self.value("Website-Relaunch").contains("Fragen und Reviews") } }
        wait(for: [expectation(for: gone, evaluatedWith: nil)], timeout: 20)
        shot("3-weg", "Website-Relaunch: Frage beantwortet, Markierung weg, Aufgabenzahl bleibt.", [row("Website-Relaunch")])

        app.terminate()
        launch(largeText: true)
        reveal(long)
        expect(long, contains: "Fragen und Reviews für dich: 1 offen")
        // The whole row above the floating tab bar, not behind it.
        for _ in 0..<6 where row(long).frame.maxY > XCUIScreen.main.screenshot().image.size.height - 110 { list.swipeUp(velocity: .slow) }
        XCTAssertLessThanOrEqual(row(long).frame.maxY, XCUIScreen.main.screenshot().image.size.height - 90, "long row fully visible")
        shot("8-grosse-schrift", "Große Schrift: langer Name vollständig, Markierung darunter.", [row(long)])
    }

    /// Red is for blocking questions only: no ring in the accent colour around a row (focus ring after an operation).
    /// Looks at the strip along the row's leading edge, where there is neither a mark nor a glyph.
    private func assertNoRedEdge(_ element: XCUIElement, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(element.exists, "row", line: line)
        let screen = XCUIScreen.main.screenshot().image
        let f = element.frame, scale = screen.scale
        let strip = CGRect(x: max(0, f.minX - 10) * scale, y: (f.minY - 6) * scale, width: 18 * scale, height: (f.height + 12) * scale).integral
        guard let cut = screen.cgImage?.cropping(to: strip) else { return XCTFail("no strip", line: line) }
        var bytes = [UInt8](repeating: 0, count: cut.width * cut.height * 4)
        let context = CGContext(data: &bytes, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: cut.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
        let red = stride(from: 0, to: bytes.count, by: 4).filter { Int(bytes[$0]) - Int(bytes[$0 + 1]) > 60 && Int(bytes[$0]) - Int(bytes[$0 + 2]) > 60 }.count
        XCTAssertEqual(red, 0, "red pixels at the edge of '\(element.label)'", line: line)
    }

    private func element(_ label: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch }
    private func row(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value != ''", name)).firstMatch
    }
    private func value(_ name: String) -> String { row(name).exists ? (row(name).value as? String ?? "") : "" }

    private var list: XCUIElement { app.collectionViews.firstMatch }

    /// Rows below the edge exist only once scrolled to (iPad sidebar, large text).
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { list.swipeUp(velocity: .slow) }
        for _ in 0..<12 where !(element.exists && element.isHittable) { list.swipeDown(velocity: .slow) }
    }
    private func reveal(_ name: String) { reveal(row(name)) }

    private func expect(_ name: String, contains text: String) {
        reveal(name)
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value CONTAINS %@", name, text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 20), "\(name): '\(text)', is '\(value(name))'")
    }

    /// The "Für dich" entry itself: phone tab badge, iPad sidebar row.
    private func feed(blocking: Bool, name: String) {
        let caption = blocking ? "„Für dich“: rot mit Warnzeichen, weil eine Frage blockiert." : (pad ? "Ohne blockierende Frage ist in der Zeile „Für dich“ nichts rot: Markierung dezent blau, eine ausgewählte Zeile neutral grau." : "Ohne blockierende Frage ist der Reiter „Für dich“ nicht mehr rot, nur dezent blau.")
        if pad {
            showFeedEntry()
            XCTAssertEqual((row("Für dich").value as? String ?? "").contains("blockierend"), blocking, "Für dich: \(row("Für dich").value ?? "")")
            assertNoRedEdge(row("Für dich"))
            shot(name, caption, [row("Für dich")])
        } else {
            let tab = tabButton("Für dich")
            // Card A3A7ACFA: the spoken words of the PWA, not the "⚠︎" of the drawn number.
            let warns = { (tab.value as? String ?? "").contains("blockierend") }
            let end = Date().addingTimeInterval(20)
            while (warns() != blocking || !(tab.value as? String ?? "").contains("warten auf dich")) && Date() < end { Thread.sleep(forTimeInterval: 0.5) }
            XCTAssertTrue((tab.value as? String ?? "").contains("warten auf dich"), "tab Für dich: '\(String(describing: tab.value))'")
            XCTAssertEqual(warns(), blocking, "tab Für dich: label '\(tab.label)', value '\(String(describing: tab.value))'")
            shot(name, caption, [tab, tabButton("Aufgaben")], oneFrame: true)
        }
    }

    /// Upright iPad: the sidebar is an overlay that has to be opened.
    private func showSidebar() {
        guard pad, !(list.exists && element("Meine Projekte").isHittable || row("Für dich").exists && row("Für dich").isHittable) else { return }
        let toggle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seitenleiste' OR identifier == 'ToggleSidebar'")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "sidebar button")
        toggle.tap()
        Thread.sleep(forTimeInterval: 1)
    }

    /// All the way to the top: a row half under the account header counts as hittable, but a tap opens the account menu.
    private func showFeedEntry() {
        showSidebar()
        for _ in 0..<3 { list.swipeDown(velocity: .fast) }
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(row("Für dich").waitForExistence(timeout: 10), "Für dich in the sidebar")
    }

    /// Answers one open question with its option button on "Für dich".
    private func answer(_ option: String) {
        if pad {
            showFeedEntry()
            row("Für dich").tap()
        } else { tabButton("Für dich").tap() }
        let button = app.buttons[option].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), "option \(option)")
        // Hittable is not enough: below the floating call bar and tab bar a tap does not reach the button.
        for _ in 0..<8 where !button.isHittable || button.frame.maxY > app.frame.height * 0.75 { app.swipeUp(velocity: .slow) }
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 20), "answered")
    }

    private func showProjects() {
        if pad { showSidebar() } else { tabButton("Projekte").tap() }
    }

    /// Scrolling down minimizes the tab bar to the selected tab; scrolling back up brings the others back.
    private func tabButton(_ name: String) -> XCUIElement {
        let button = app.tabBars.buttons[name]
        for _ in 0..<8 where !button.exists {
            // With the list already at its top a swipe cannot bring the bar back; a tap on the minimized tab does.
            let minimized = app.tabBars.buttons.matching(NSPredicate(format: "value == 'Reduziert'")).firstMatch
            if minimized.exists { minimized.tap() } else { app.swipeDown() }
        }
        return button
    }

    private func rules(_ rules: [String: Any]) throws {
        var request = URLRequest(url: URL(string: proxy + "/__control")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: rules)
        let done = expectation(description: "proxy rules")
        URLSession.shared.dataTask(with: request) { _, response, _ in
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 10)
    }

    private func launch(largeText: Bool = false) {
        app = XCUIApplication()
        app.launchEnvironment["TODO_DEBUG_SERVER"] = proxy
        app.launchEnvironment["TODO_DEBUG_TOKEN"] = ProcessInfo.processInfo.environment["TODO_UITEST_TOKEN"]
        if !pad { app.launchEnvironment["TODO_DEBUG_SELECT"] = "projects" }
        app.launchArguments += ["-push.primerDismissed", "YES", "-appearance.colorScheme", look == "dunkel" ? "dark" : "light",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app.launch()
        // The first launch after an install can answer 401 to its first requests; one fresh start absorbs it.
        let ready = pad ? app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seitenleiste' OR identifier == 'ToggleSidebar' OR label == 'Für dich'")).firstMatch : app.tabBars.buttons["Projekte"]
        if !ready.waitForExistence(timeout: 30) {
            app.terminate()
            app.launch()
        }
        XCTAssertTrue(ready.waitForExistence(timeout: 30), "app is signed in")
        showProjects()
    }

    /// Upright screenshot, a frame around the elements and the line what to check; on iPad cut to the sidebar.
    private func shot(_ name: String, _ caption: String, _ elements: [XCUIElement], oneFrame: Bool = false) {
        let full = "markierung-\(pad ? "ipad" : "iphone")-\(look)-\(name)"
        Thread.sleep(forTimeInterval: 1)
        let screen = XCUIScreen.main.screenshot().image
        var frames = elements.filter(\.exists).map(\.frame)
        // Neighbouring tabs get one frame: two would run through the badge between them.
        if oneFrame, let first = frames.first { frames = [frames.reduce(first) { $0.union($1) }] }
        let width = pad ? min(screen.size.width, max(420, (frames.map(\.maxX).max() ?? 0) + 40)) : screen.size.width
        let text = NSAttributedString(string: "Hier prüfen: " + caption, attributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: UIColor.black])
        let head = ceil(text.boundingRect(with: CGSize(width: width - 24, height: 400), options: .usesLineFragmentOrigin, context: nil).height) + 24
        let format = UIGraphicsImageRendererFormat()
        format.scale = screen.scale
        let picture = UIGraphicsImageRenderer(size: CGSize(width: width, height: screen.size.height + head), format: format).image { context in
            UIColor(red: 1, green: 0.93, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: head))
            text.draw(with: CGRect(x: 12, y: 12, width: width - 24, height: head - 24), options: .usesLineFragmentOrigin, context: nil)
            screen.draw(at: CGPoint(x: 0, y: head))
            UIColor.systemGreen.setStroke()
            for frame in frames {
                let path = UIBezierPath(roundedRect: frame.insetBy(dx: -4, dy: -4).offsetBy(dx: 0, dy: head), cornerRadius: 10)
                path.lineWidth = 4
                path.stroke()
            }
        }
        let attachment = XCTAttachment(image: picture)
        attachment.name = full
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let out = ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? picture.pngData()?.write(to: URL(fileURLWithPath: "\(out)/\(full).png"))
    }
}
