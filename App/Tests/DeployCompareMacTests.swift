import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Cards A291CAB7 (deploy compare) and 209CC3F7 (internal deploy targets) on the Mac: the real SwiftUI views in a window
/// off screen against a stub server whose answers can be held back, so every indicator and message is seen appearing and
/// disappearing. Pictures are attached to the result.
@MainActor
final class DeployCompareMacTests: XCTestCase {
    private var app: AppModel!
    private let pid = UUID(), tid = UUID()
    private var windows: [NSWindow] = []

    override func setUp() async throws {
        DeployStub.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeployStub.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://deploy.invalid"
        app.user = try decode(User.self, #"{"id":"\#(UUID())","displayName":"Admin","isAdmin":true}"#)
    }

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        windows = []
        DeployStub.reset()
    }

    func testTargetListLight() async throws { try await checkTargets(dark: false) }
    func testTargetListDark() async throws { try await checkTargets(dark: true) }
    func testCompareLight() async throws { try await checkCompare(dark: false) }
    func testCompareDark() async throws { try await checkCompare(dark: true) }
    func testWideLight() async throws { try await checkWide(dark: false) }
    func testWideDark() async throws { try await checkWide(dark: true) }
    func testAllowListLight() async throws { try await checkAllowList(dark: false) }
    func testAllowListDark() async throws { try await checkAllowList(dark: true) }
    func testNotifiedPlanLight() async throws { try await checkNotifiedPlan(dark: false) }
    func testNotifiedPlanDark() async throws { try await checkNotifiedPlan(dark: true) }

    /// Card 5BD05C0D: the tapped deploy notification asks the project page for its plan; the deploy sheet opens on it.
    private func checkNotifiedPlan(dark: Bool) async throws {
        let project = Project(id: pid, parentID: nil, name: "Webseite", version: 1), planID = UUID()
        app.projects = [project]
        app.open(PushLink.deployPlan(planID: planID, projectID: pid))
        XCTAssertEqual(app.selection, .project(pid))
        XCTAssertEqual(app.deployPlanRequest, .init(planID: planID, projectID: pid))

        DeployStub.answer("deploy-targets", #"{"items":[\#(target)]}"#)
        DeployStub.answer("visibility", #"{"projectID":"\#(pid)","role":"manage","canTransferOwnership":true,"canDelete":true,"canManageTeam":true,"canStartAgent":true,"inherits":false,"userID":"\#(UUID())"}"#)
        DeployStub.hold(planID.uuidString)
        DeployStub.answer(planID.uuidString, #"{"id":"\#(planID)","targetID":"\#(tid)","targetName":"Webseite Test","stage":"test","kind":"deploy","state":"requested","summary":{"upload":1},"files":[{"path":"about.php","serverPath":"site/about.php","action":"upload","reason":"changed","newSize":4}],"blockers":[],"blocked":false,"overridable":false,"overrideDrift":false,"written":[]}"#)
        let closed = Text(verbatim: "Projekt „Webseite“")
        let host = open(closed, dark: dark)
        try shot(host, "mac-mitteilung-vorher", dark)
        show(host, DeployTargetsSheet(project: project, planID: planID))
        try await waitUntil("plan indicator") { self.spinning(host) }
        try shot(host, "mac-mitteilung-waehrend", dark)
        DeployStub.release()
        try await waitUntil("plan") { self.element(host, "deploy.plan.run") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        try shot(host, "mac-mitteilung-plan", dark)

        // A project that is not there: a notice and the project list instead of a tap that does nothing.
        app.deployPlanRequest = nil
        app.open(PushLink.deployPlan(planID: planID, projectID: UUID()))
        XCTAssertNil(app.deployPlanRequest)
        XCTAssertEqual(app.noticeKey, "notice.deployPushMissing")
        XCTAssertEqual(app.selection, .projects)
    }

    private func checkTargets(dark: Bool) async throws {
        let project = Project(id: pid, parentID: nil, name: "Webseite", version: 1)
        let closed = Text(verbatim: "Projekt „Webseite“, Deploy-Abgleich geschlossen")
        let host = open(closed, dark: dark)
        try shot(host, "mac-ziele-vorher", dark)
        DeployStub.hold("deploy-targets")
        DeployStub.answer("deploy-targets", #"{"items":[\#(target)]}"#)
        show(host, DeployTargetsSheet(project: project))
        try await waitUntil("target indicator") { self.spinning(host) }
        try shot(host, "mac-ziele-waehrend", dark)
        DeployStub.release()
        try await waitUntil("target list") { self.texts(host).contains { $0.contains("Webseite Test") } }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        try shot(host, "mac-ziele-liste", dark)

        // A failed load says so; retrying shows the indicator again and then the empty list; the message is gone.
        show(host, closed)
        DeployStub.answer("deploy-targets", #"{"error":true,"reason":"forced"}"#, status: 500)
        show(host, DeployTargetsSheet(project: project).id(UUID()))
        try await waitUntil("error") { self.element(host, "deploy.error") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        try shot(host, "mac-ziele-fehler", dark)
        DeployStub.hold("deploy-targets")
        DeployStub.answer("deploy-targets", #"{"items":[]}"#)
        try press(host, "deploy.retry")
        try await waitUntil("retry indicator") { self.spinning(host) }
        XCTAssertNil(element(host, "deploy.error"), "the message is gone while loading again")
        try shot(host, "mac-ziele-erneut-waehrend", dark)
        DeployStub.release()
        try await waitUntil("empty list") { self.texts(host).contains("Noch keine Deploy-Ziele.") }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        XCTAssertNil(element(host, "deploy.error"))
        try shot(host, "mac-ziele-leer", dark)

        // The next look after a target was added: the empty sentence is gone.
        show(host, closed)
        DeployStub.answer("deploy-targets", #"{"items":[\#(target)]}"#)
        show(host, DeployTargetsSheet(project: project).id(UUID()))
        try await waitUntil("target list") { self.texts(host).contains { $0.contains("Webseite Test") } }
        XCTAssertFalse(texts(host).contains("Noch keine Deploy-Ziele."))
        try shot(host, "mac-ziele-nach-leer", dark)
    }

    private func checkCompare(dark: Bool) async throws {
        let info = try decode(DeployTargetInfo.self, target)
        let github = #"{"ok":true,"repositories":["alice/site"],"repository":"alice/site","defaultBranch":"main","branches":["feature/neu","main"],"more":false}"#
        DeployStub.answer("deploy-targets", #"{"items":[\#(target)]}"#)
        let host = open(DeployTargetsSheet(project: Project(id: pid, parentID: nil, name: "Webseite", version: 1)), dark: dark)
        try await waitUntil("target list") { self.texts(host).contains { $0.contains("Webseite Test") } }
        try shot(host, "mac-laden-vorher", dark)

        // Load error of repository and branches, retry, choice.
        DeployStub.hold("github")
        DeployStub.answer("github", #"{"error":true,"reason":"forced"}"#, status: 500)
        show(host, NavigationStack { DeployCompareView(target: info) })
        // The target sheet widened the window to its minimum; the explanations below must wrap in a narrow one.
        // Tall on purpose: a `List` builds only its visible rows, and on GitHub's Macs the last file row fell below 760 pt.
        host.window?.setContentSize(NSSize(width: 480, height: 1600))
        try await waitUntil("branches indicator") { self.spinning(host) }
        try shot(host, "mac-laden-waehrend", dark)
        DeployStub.release()
        try await waitUntil("load error") { self.element(host, "deploy.error") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        try shot(host, "mac-laden-fehler", dark)
        DeployStub.hold("github")
        DeployStub.answer("github", github)
        try press(host, "deploy.retry")
        try await waitUntil("retry indicator") { self.spinning(host) }
        XCTAssertNil(element(host, "deploy.error"))
        try shot(host, "mac-laden-erneut-waehrend", dark)
        DeployStub.release()
        try await waitUntil("choice") { self.element(host, "deploy.start") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        XCTAssertNil(element(host, "deploy.error"))
        // The two explanations are long: they wrap instead of ending in an ellipsis (a `List` on the Mac shows one line).
        for start in ["Todolino liest den Stand direkt aus GitHub", "Leer lassen für den neuesten Stand"] {
            XCTAssertGreaterThan(textHeight(host, start), 20, "footer wraps: \(start)")
        }
        try shot(host, "mac-auswahl", dark)

        // Compare with differences.
        DeployStub.hold("compare")
        DeployStub.answer("compare", compare(changed: true))
        try press(host, "deploy.start")
        try await waitUntil("compare indicator") { self.spinning(host) }
        try shot(host, "mac-vergleich-waehrend", dark)
        DeployStub.release()
        try await waitUntil("result") { self.element(host, "deploy.source") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        XCTAssertTrue(texts(host).contains { $0.contains("about.php") })
        try shot(host, "mac-ergebnis", dark)

        // Nothing new: same answer again.
        let before = texts(host)
        DeployStub.hold("compare")
        try press(host, "deploy.start")
        try await waitUntil("second indicator") { self.spinning(host) }
        XCTAssertNil(element(host, "deploy.source"), "no old result while comparing")
        try shot(host, "mac-erneut-waehrend", dark)
        DeployStub.release()
        try await waitUntil("result again") { self.element(host, "deploy.source") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        try await waitUntil("same texts") { self.texts(host) == before }
        XCTAssertNil(element(host, "deploy.error"))
        try shot(host, "mac-erneut-ergebnis", dark)

        // The branch is gone: message instead of a result; the next compare removes the message.
        DeployStub.hold("compare")
        DeployStub.answer("compare", #"{"ok":false,"code":"deploy_github_branch_missing"}"#)
        try press(host, "deploy.start")
        try await waitUntil("indicator") { self.spinning(host) }
        try shot(host, "mac-fehler-waehrend", dark)
        DeployStub.release()
        try await waitUntil("branch error") { self.element(host, "deploy.error") != nil }
        try await waitUntil("indicator gone") { !self.spinning(host) }
        XCTAssertNil(element(host, "deploy.source"))
        try shot(host, "mac-fehler-branch", dark)

        // No differences: equal files are switched off, so the sentence shows; switching them on lists them.
        DeployStub.hold("compare")
        DeployStub.answer("compare", compare(changed: false))
        try press(host, "deploy.start")
        try await waitUntil("indicator") { self.spinning(host) }
        XCTAssertNil(element(host, "deploy.error"), "the message is gone")
        DeployStub.release()
        try await waitUntil("no differences") { self.texts(host).contains("Keine Unterschiede.") }
        try shot(host, "mac-gleich-keine", dark)
        try press(host, "deploy.kind.same")
        try await waitUntil("equal files") { self.texts(host).contains { $0.contains("index.php") } }
        XCTAssertFalse(texts(host).contains("Keine Unterschiede."))
        try shot(host, "mac-gleich-an", dark)
        DeployStub.answer("compare", compare(changed: true))
        try press(host, "deploy.start")
        try await waitUntil("differences") { self.texts(host).contains { $0.contains("about.php") } }
        try await waitUntil("sentence gone") { !self.texts(host).contains("Keine Unterschiede.") }
        try shot(host, "mac-gleich-weg", dark)

        // Leaving while loading: the late answer changes nothing and the view can be opened again.
        show(host, Text(verbatim: "Deploy-Abgleich geschlossen"))
        DeployStub.hold("github")
        show(host, NavigationStack { DeployCompareView(target: info) }.id(UUID()))
        try await waitUntil("indicator") { self.spinning(host) }
        show(host, Text(verbatim: "Deploy-Abgleich geschlossen"))
        DeployStub.release()
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(spinning(host))
        XCTAssertNil(element(host, "deploy.error"))
        show(host, NavigationStack { DeployCompareView(target: info) }.id(UUID()))
        try await waitUntil("choice") { self.element(host, "deploy.start") != nil }
        XCTAssertNil(element(host, "deploy.error"))
        XCTAssertFalse(spinning(host))
    }

    /// Card EABB035C: at the width of the Mac sheet the repository, the action and the server stand beside each other.
    private func checkWide(dark: Bool) async throws {
        let info = try decode(DeployTargetInfo.self, target)
        DeployStub.answer("github", #"{"ok":true,"repositories":["alice/site"],"repository":"alice/site","defaultBranch":"main","branches":["main"],"more":false}"#)
        DeployStub.answer("compare", wideCompare)
        let host = open(NavigationStack { DeployCompareView(target: info) }, dark: dark, height: 900, width: 800)
        try await waitUntil("choice") { self.element(host, "deploy.start") != nil }
        try press(host, "deploy.start")
        try await waitUntil("result") { self.element(host, "deploy.source.date") != nil }
        let file = try XCTUnwrap(element(host, "deploy.file") as? NSAccessibilityElementProtocol).accessibilityFrame()
        let action = try XCTUnwrap(element(host, "deploy.action.about.php") as? NSAccessibilityElementProtocol).accessibilityFrame()
        XCTAssertGreaterThanOrEqual(action.minX, file.maxX, "action beside the repository side")
        // A file the server lacks says so once, not "Server nicht auf dem Server".
        XCTAssertTrue(texts(host).contains { $0.contains("kontakt.php, Repo kontakt.php, 14 B, nicht auf dem Server") }, "\(texts(host))")
        try shot(host, "mac-breit", dark)
    }

    private var wideCompare: String {
        let source = #"{"repository":"alice/site","ref":"main","commit":"4f0c2a9d7b1e3c5a8d9e0f1a2b3c4d5e6f708192","committedAt":"2020-01-01T12:00:00Z","defaultBranch":"main","onDefaultBranch":true}"#
        let files = [
            #"{"path":"about.php","serverPath":"about.php","status":"changed","repoSize":4,"serverSize":4,"serverModified":"2026-11-20T10:15:00Z"}"#,
            #"{"path":"kontakt.php","serverPath":"kontakt.php","status":"new","repoSize":14}"#,
            #"{"path":"","serverPath":"inc/config.php","status":"serverOnly","serverSize":220,"serverModified":"2026-11-02T08:00:00Z"}"#,
            #"{"path":"","serverPath":"inc/entwuerfe/startseite-alt.html","status":"serverOnly","serverSize":2048}"#,
        ].joined(separator: ",")
        return #"{"ok":true,"source":\#(source),"files":[\#(files)]}"#
    }

    private func checkAllowList(dark: Bool) async throws {
        let hub = SettingsHubModel()
        // As in the Mac settings window (`SettingsView`): a grouped form.
        let host = open(Form { SettingsHubSections(model: hub) }.formStyle(.grouped), dark: dark, height: 1900)
        DeployStub.hold("settings")
        DeployStub.answer("settings", settings("intern.example.org, 10.45.0.0/24"))
        let first = Task { await hub.load(app) }
        try await waitUntil("settings asked") { DeployStub.asked("settings") }
        XCTAssertFalse(texts(host).contains("intern.example.org"))
        try shot(host, "mac-freigabe-vorher", dark)
        DeployStub.release()
        await first.value
        try await waitUntil("entries") { self.texts(host).contains("intern.example.org") && self.texts(host).contains("10.45.0.0/24") }
        try shot(host, "mac-freigabe-gefuellt", dark)

        DeployStub.answer("settings", settings(""))
        await hub.load(app)
        try await waitUntil("empty sentence") { self.texts(host).contains("Keine internen Ziele freigegeben.") }
        XCTAssertFalse(texts(host).contains("intern.example.org"))
        try shot(host, "mac-freigabe-leer", dark)

        // No administrator any more: the whole section is gone.
        app.user = try decode(User.self, #"{"id":"\#(UUID())","displayName":"Bert","isAdmin":false}"#)
        await hub.load(app)
        try await waitUntil("section gone") { !self.texts(host).contains("Keine internen Ziele freigegeben.") }
        XCTAssertNil(hub.deployAllowList)
        try shot(host, "mac-freigabe-weg", dark)
    }

    // MARK: Data

    private var target: String {
        #"{"id":"\#(tid)","name":"Webseite Test","stage":"test","protocol":"sftp","host":"203.0.113.10","port":22,"basePath":"site","username":"deploy"}"#
    }

    private func compare(changed: Bool) -> String {
        let source = #"{"repository":"alice/site","ref":"main","commit":"4f0c2a9d7b1e3c5a8d9e0f1a2b3c4d5e6f708192","defaultBranch":"main","onDefaultBranch":true}"#
        let same = #"{"path":"index.php","serverPath":"site/index.php","status":"same","repoSize":3,"serverSize":3}"#
        let other = #"{"path":"about.php","serverPath":"site/about.php","status":"changed","repoSize":4,"serverSize":4},{"path":"kontakt.php","serverPath":"site/kontakt.php","status":"new","repoSize":14}"#
        let files = changed ? "\(same),\(other)" : same
        return #"{"ok":true,"source":\#(source),"files":[\#(files)]}"#
    }

    private func settings(_ value: String) -> String {
        #"{"settings":[{"key":"security.deployPrivateTargets","locked":false,"value":"\#(value)"}]}"#
    }

    // MARK: Window

    private func rooted(_ view: some View) -> AnyView {
        AnyView(view.environment(app).environment(\.locale, Locale(identifier: "de_DE"))
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.canvas))
    }

    private func open(_ view: some View, dark: Bool, height: CGFloat = 760, width: CGFloat = 560) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: rooted(view))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: width, height: height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        // SwiftUI builds its accessibility tree only for an assistive client and a window that is in the window list
        // (this one stays off screen, behind everything).
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        window.orderBack(nil)
        windows.append(window)
        return host
    }

    private func show(_ host: NSHostingView<AnyView>, _ view: some View) {
        host.rootView = rooted(view)
        host.layoutSubtreeIfNeeded()
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            windows.last?.contentView?.layoutSubtreeIfNeeded()
            if condition() { try await Task.sleep(for: .milliseconds(300)); return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("waited for \(what); texts: \(windows.last?.contentView.map(texts) ?? [])", file: file, line: line)
        throw CancellationError()
    }

    private func spinning(_ view: NSView) -> Bool {
        if view is NSProgressIndicator, !view.isHiddenOrHasHiddenAncestor { return true }
        return view.subviews.contains(where: spinning)
    }

    /// The accessibility tree and the view tree together: the rows of a `List` (an outline view) hand out their SwiftUI
    /// content only through the hosting views of their cells.
    private func nodes(_ root: NSObject) -> [NSObject] {
        var found: [NSObject] = [], seen: Set<ObjectIdentifier> = []
        func walk(_ object: NSObject, _ depth: Int) {
            guard depth < 60, seen.insert(ObjectIdentifier(object)).inserted else { return }
            found.append(object)
            for child in (value(object, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
            for child in (object as? NSView)?.subviews ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found
    }

    private func value(_ object: NSObject, _ name: String) -> Any? {
        object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil
    }

    private func texts(_ view: NSView) -> [String] {
        nodes(view).flatMap { node in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { value(node, $0) as? String } }
            .filter { !$0.isEmpty }
    }

    /// Height of the text beginning with `start`, 0 if it is not there.
    private func textHeight(_ view: NSView, _ start: String) -> CGFloat {
        nodes(view).first { (value($0, "accessibilityValue") as? String)?.hasPrefix(start) == true }
            .flatMap { ($0 as? NSAccessibilityElementProtocol)?.accessibilityFrame().height } ?? 0
    }

    private func element(_ view: NSView, _ identifier: String) -> NSObject? {
        nodes(view).first { value($0, "accessibilityIdentifier") as? String == identifier }
    }

    private func press(_ view: NSView, _ identifier: String) throws {
        let matches = nodes(view).filter { value($0, "accessibilityIdentifier") as? String == identifier }
        let controls = ["AXButton", "AXCheckBox"]
        let control = try XCTUnwrap(matches.first { controls.contains(value($0, "accessibilityRole") as? String ?? "") } ?? matches.first,
                                    "\(identifier) not found")
        _ = control.perform(NSSelectorFromString("accessibilityPerformPress"))
    }

    private func shot(_ view: NSView, _ name: String, _ dark: Bool) throws {
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds), "no picture")
        view.cacheDisplay(in: view.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]), "no picture")
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = "\(name)-\(dark ? "dunkel" : "hell")"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }
}

/// Stub server: one answer per last path component, answers can be held back until `release()`.
final class DeployStub: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var answers: [String: (Int, String)] = [:]
    nonisolated(unsafe) private static var held: Set<String> = []
    nonisolated(unsafe) private static var seen: Set<String> = []
    private var work: Task<Void, Never>?

    static func reset() { lock.withLock { answers = [:]; held = []; seen = [] } }
    static func answer(_ key: String, _ body: String, status: Int = 200) { lock.withLock { answers[key] = (status, body) } }
    static func hold(_ key: String) { lock.withLock { _ = held.insert(key); seen.remove(key) } }
    static func release() { lock.withLock { held = [] } }
    static func asked(_ key: String) -> Bool { lock.withLock { seen.contains(key) } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let key = request.url!.lastPathComponent
        let method = request.httpMethod ?? "GET"
        work = Task {
            Self.lock.withLock { _ = Self.seen.insert(key); _ = Self.seen.insert("\(method) \(key)") }
            while Self.lock.withLock({ Self.held.contains(key) }) {
                try? await Task.sleep(for: .milliseconds(20))
                if Task.isCancelled { return }
            }
            let (status, body) = Self.lock.withLock { Self.answers[key] } ?? (404, "{}")
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["content-type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { work?.cancel() }
}
