import AppKit
import SwiftUI
@testable import TodoApp
import TodoCore
import UniformTypeIdentifiers
import XCTest

/// Card 2ED1127F: the Mac share extension. The share menu of the system cannot be driven without taking over the
/// screen, so this feeds its model what Safari and Finder hand over and renders the sheet off screen.
@MainActor
final class ShareMacTests: XCTestCase {
    private var directory: URL!
    private var box: ShareBox!
    private var closed = false

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "share-mac-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        box = ShareBox(directory: directory.appending(path: "Share", directoryHint: .isDirectory))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func file(_ name: String, _ data: Data) throws -> NSItemProvider {
        let url = directory.appending(path: name)
        try data.write(to: url)
        return try XCTUnwrap(NSItemProvider(contentsOf: url))
    }

    private func model(_ providers: [NSItemProvider]) async throws -> ShareModel {
        let item = NSExtensionItem()
        item.attachments = providers
        let model = ShareModel(inputs: [item], box: box) { [weak self] in self?.closed = true }
        for _ in 0..<100 where model.phase == .reading { try await Task.sleep(for: .milliseconds(100)) }
        return model
    }

    private func link() -> NSItemProvider {
        NSItemProvider(item: URL(string: "https://example.org/dachrinne")! as NSURL, typeIdentifier: UTType.url.identifier)
    }

    func testLinkAndFilesBecomeTheFormAndAreKeptWithoutASession() async throws {
        box.saveContext(ShareContext(server: "http://127.0.0.1:9", userID: UUID(), projects: [.init(id: UUID(), name: "Umzug", depth: 0)]))
        let model = try await model([link(), try file("Angebot.docx", Data("PK offer".utf8))])
        XCTAssertEqual(model.phase, .form)
        XCTAssertEqual(model.title, "example.org")
        XCTAssertEqual(model.notes, "https://example.org/dachrinne")
        XCTAssertEqual(model.files.map(\.name), ["Angebot.docx"])
        XCTAssertEqual(model.files.map(\.mediaType), ["application/octet-stream"])
        try await render(model, "mac-formular")
        await model.save()
        XCTAssertNotEqual(model.phase, .done(.sent))
        XCTAssertEqual(box.items().map(\.title), ["example.org"])
        XCTAssertEqual(box.items().first?.files.map(\.name), ["Angebot.docx"])
        try await render(model, "mac-gemerkt")
    }

    func testChoosingAnotherProjectDropsTheRefusalNote() async throws {
        let other = UUID()
        box.saveContext(ShareContext(server: "http://127.0.0.1:9", userID: UUID(),
                                     projects: [.init(id: UUID(), name: "Verein", depth: 0), .init(id: other, name: "Umzug", depth: 0)]))
        let model = try await model([link()])
        model.refusedProject = "Verein"
        model.projectID = other
        XCTAssertNil(model.refusedProject)
    }

    /// Before the first sync of a launch (or without a connection) the app knows no labels yet; it must not take
    /// away the ones the extension already offers.
    func testLabelsStayInTheShareMenuUntilTheAppHasSynced() throws {
        let user = User(id: UUID(), displayName: "Alice", isAdmin: false, username: nil)
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.shareBox = box
        app.serverURL = "https://share.invalid"
        app.user = user
        box.saveContext(ShareContext(server: app.serverURL, userID: user.id, projects: [],
                                     labels: [TaskLabel(id: UUID(), name: "dringend", version: 1)]))
        app.publishShareContext()
        XCTAssertEqual(box.context()?.labels?.map(\.name), ["dringend"])
    }

    /// Real server: TEST_RUNNER_TODO_SHARE_SERVER and TEST_RUNNER_TODO_SHARE_TOKEN (a session of a throw-away backend).
    func testASharedFileArrivesOnTheServer() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_SHARE_SERVER"].flatMap(URL.init(string:)), let token = env["TODO_SHARE_TOKEN"] else {
            throw XCTSkip("no throw-away server")
        }
        let tokens = SessionStores.forServer(ServerIdentity.origin(server))
        try tokens.save(token)
        let client = APIClient(baseURL: server, tokenStore: tokens)
        let user = try await client.me()
        let projects = try await client.projects()
        let project = try XCTUnwrap(projects.first { $0.name != ShareBox.inboxName })
        box.saveContext(ShareContext(server: server.absoluteString, userID: user.id,
                                     projects: projects.map { .init(id: $0.id, name: $0.name, depth: 0) }))
        let data = Data("PK offer \(UUID())".utf8)
        let model = try await model([link(), try file("Angebot.docx", data)])
        model.projectID = project.id
        model.title = "Angebot vom Mac"
        await model.save()
        XCTAssertEqual(model.phase, .done(.sent))
        XCTAssertTrue(closed, "the sheet stays open after the good news")
        let task = try await client.tasks(projectID: project.id).first { $0.title == "Angebot vom Mac" }
        let files = try await client.attachments(taskID: try XCTUnwrap(task).id)
        XCTAssertEqual(files.map(\.filename), ["Angebot.docx"])
        XCTAssertEqual(files.map(\.mediaType), ["application/octet-stream"])
        XCTAssertEqual(files.map(\.size), [data.count])
    }

    func testStatesRender() async throws {
        box.saveContext(ShareContext(server: "http://127.0.0.1:9", userID: UUID(), projects: [.init(id: UUID(), name: "Umzug", depth: 0)],
                                     labels: [TaskLabel(id: UUID(), name: "dringend", version: 1)]))
        let model = try await model([link(), try file("Angebot.docx", Data("PK".utf8)),
                                     try file("Video.mov", Data(count: AttachmentRules.maxSize + 1))])
        XCTAssertEqual(model.tooLarge, ["Video.mov"])
        try await render(model, "mac-dateien")
        model.refusedProject = "Verein"
        try await render(model, "mac-kein-schreibrecht")
        model.refusedProject = nil
        model.phase = .sending
        model.progress = (2, 3)
        try await render(model, "mac-senden")
        model.phase = .done(.signedOut)
        try await render(model, "mac-anmelden")
        model.phase = .done(.fileMissing)
        try await render(model, "mac-datei-fehlt-knoepfe")
        model.phase = .reading
        try await render(model, "mac-lesen")
        let empty = try await self.model([])
        XCTAssertEqual(empty.phase, .empty)
        try await render(empty, "mac-leer")
        try await render(empty, "mac-leer-inaktiv", state: .inactive)
    }

    // MARK: Contrast

    /// White on the brand orange is too faint: the words on the orange "Speichern" are the dark ink.
    func testTheSaveButtonCarriesDarkInkOnOrange() async throws {
        let model = try await model([link()])
        let image = try await bitmap(ShareView(model: model), size: NSSize(width: 440, height: 560), appearance: .aqua)
        var box = (minX: Int.max, minY: Int.max, maxX: 0, maxY: 0)
        // The button bar at the bottom; higher up the project picker is orange too.
        for y in (image.pixelsHigh * 92 / 100)..<image.pixelsHigh {
            for x in 0..<image.pixelsWide where try isBrandOrange(image, x, y) {
                box = (min(box.minX, x), min(box.minY, y), max(box.maxX, x), max(box.maxY, y))
            }
        }
        XCTAssertLessThan(box.minX, box.maxX, "no orange button")
        XCTAssertLessThan(box.maxX - box.minX, image.pixelsWide / 4, "orange beside the save button")
        let inner = try (box.minY + 6..<box.maxY - 6).flatMap { y in
            try (box.minX + 12..<box.maxX - 12).map { x in try XCTUnwrap(image.colorAt(x: x, y: y)) }
        }
        XCTAssertTrue(inner.contains { $0.redComponent < 0.35 && $0.greenComponent < 0.3 }, "no dark ink on the button")
        XCTAssertFalse(inner.contains { $0.greenComponent > 0.9 && $0.blueComponent > 0.9 }, "white ink on orange")
    }

    /// The second button of a sheet has an orange wash; orange words on it cannot be read.
    func testTheSecondButtonIsNotWrittenInOrange() async throws {
        let model = try await model([link()])
        model.phase = .sending
        let image = try await bitmap(ShareView(model: model), size: NSSize(width: 440, height: 560), appearance: .aqua)
        var orange = 0
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide where try isBrandOrange(image, x, y) { orange += 1 }
        }
        XCTAssertEqual(orange, 0, "orange words on the sending sheet")
    }

    private func isBrandOrange(_ image: NSBitmapImageRep, _ x: Int, _ y: Int) throws -> Bool {
        let color = try XCTUnwrap(image.colorAt(x: x, y: y))
        return color.redComponent > 0.85 && (0.3...0.55).contains(color.greenComponent) && color.blueComponent < 0.2
    }

    // MARK: Notices that come and go (throw-away server behind scripts/selection-proxy.py)

    private struct Live { let server: URL; let proxy: URL; let token: String; let user: User; let projects: [Project] }

    private func live() async throws -> Live {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["TODO_SHARE_SERVER"].flatMap(URL.init(string:)), let token = env["TODO_SHARE_TOKEN"],
              let proxy = env["TODO_SHARE_PROXY"].flatMap(URL.init(string:)) else { throw XCTSkip("no throw-away server") }
        try SessionStores.forServer(ServerIdentity.origin(proxy)).save(token)
        let client = APIClient(baseURL: server, tokenStore: InMemoryTokenStore(token: token))
        return Live(server: server, proxy: proxy, token: token, user: try await client.me(), projects: try await client.projects())
    }

    /// What the proxy does with the next requests; "{}" lets everything through.
    private func proxy(_ live: Live, _ rules: String) async throws {
        var request = URLRequest(url: live.proxy.appending(path: "__control"))
        request.httpMethod = "POST"
        request.httpBody = Data(rules.utf8)
        _ = try await URLSession.shared.data(for: request)
    }

    private func signedInContext(_ live: Live) -> ShareContext {
        ShareContext(server: live.proxy.absoluteString, userID: live.user.id,
                     projects: live.projects.map { .init(id: $0.id, name: $0.name, depth: 0) })
    }

    func testARefusedFileNoticeGoesAfterSendingAgain() async throws {
        let live = try await live()
        box.saveContext(signedInContext(live))
        let model = try await model([link(), try file("Angebot.docx", Data("PK offer".utf8))])
        model.title = "Angebot prüfen"
        try await render(model, "mac-datei-fehlt-vorher")
        try await proxy(live, #"{"attachment-begin":{"status":422,"body":{"error":true,"reason":"invalid_size"}}}"#)
        await model.save()
        XCTAssertEqual(model.phase, .done(.fileMissing))
        try await render(model, "mac-datei-fehlt")
        try await proxy(live, "{}")
        await model.retryFiles()
        XCTAssertEqual(model.phase, .done(.sent))
        XCTAssertTrue(box.items().isEmpty)
        try await render(model, "mac-datei-fehlt-danach")
    }

    func testTheRefusedProjectNoticeGoesWithAnotherProject() async throws {
        let live = try await live()
        box.saveContext(signedInContext(live))
        let model = try await model([link()])
        model.title = "Angebot prüfen"
        let project = try XCTUnwrap(live.projects.first { $0.name != ShareBox.inboxName })
        model.projectID = project.id
        try await render(model, "mac-recht-vorher")
        try await proxy(live, #"{"mutations":{"status":403}}"#)
        await model.save()
        XCTAssertEqual(model.phase, .form)
        XCTAssertEqual(model.refusedProject, project.name)
        try await render(model, "mac-recht-fehlt")
        model.projectID = live.projects.first { $0.name == ShareBox.inboxName }?.id
        XCTAssertNil(model.refusedProject)
        try await render(model, "mac-recht-danach")
        try await proxy(live, "{}")
    }

    func testTheTooLargeNoticeIsGoneOnceTheTaskIsSaved() async throws {
        let live = try await live()
        box.saveContext(signedInContext(live))
        let model = try await model([link(), try file("Video.mov", Data(count: AttachmentRules.maxSize + 1))])
        model.title = "Video ansehen"
        XCTAssertEqual(model.tooLarge, ["Video.mov"])
        try await render(model, "mac-gross")
        await model.save()
        XCTAssertEqual(model.phase, .done(.sent))
        try await render(model, "mac-gross-danach")
    }

    func testTheSignedOutNoticeIsGoneAfterSigningIn() async throws {
        let live = try await live()
        let before = try await model([link()])
        before.title = "Angebot prüfen"
        try await render(before, "mac-anmelden-vorher")
        await before.save()
        XCTAssertEqual(before.phase, .done(.signedOut))
        try await render(before, "mac-anmelden")
        XCTAssertEqual(box.items().count, 1, "kept for after signing in")
        box.saveContext(signedInContext(live))
        let after = try await model([link()])
        after.title = "Angebot nachfragen"
        await after.save()
        XCTAssertEqual(after.phase, .done(.sent))
        try await render(after, "mac-anmelden-danach")
    }

    /// The line of the Mac app itself: nothing before, "not sent yet" while the server is away, gone once it arrived.
    func testTheWaitingLineInTheAppGoesOnceSent() async throws {
        let live = try await live()
        let token = live.token
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore(token: token) })
        app.shareBox = box
        app.serverURL = live.proxy.absoluteString
        let previous = PushCoordinator.shared.model
        defer { PushCoordinator.shared.model = previous }
        await app.start()
        XCTAssertEqual(app.phase, .signedIn)
        app.selection = .inbox
        let window = { MainView().modifier(ShareQueueBanner()).environment(app) }
        let size = NSSize(width: 1100, height: 640)
        XCTAssertTrue(app.shareItems.isEmpty)
        try await picture(window(), "mac-app-vorher", size: size)

        box.saveContext(signedInContext(live))
        try await proxy(live, #"{"mutations":{"status":503}}"#)
        let sheet = try await model([link()])
        sheet.title = "Rückruf Heizung"
        try await render(sheet, "mac-gemerkt-vorher")
        await sheet.save()
        XCTAssertEqual(sheet.phase, .done(.waiting))
        try await render(sheet, "mac-gemerkt")
        app.refreshShareQueue()
        XCTAssertEqual(app.shareItems.count, 1)
        try await picture(window(), "mac-app-wartet", size: size)

        try await proxy(live, "{}")
        await app.syncNow()
        XCTAssertTrue(app.shareItems.isEmpty, "still waiting")
        try await picture(window(), "mac-app-danach", size: size)
    }

    /// Light and dark pictures as test attachments (the test host is sandboxed): TEST_RUNNER_TODO_TOUR_OUT set, then
    /// `xcrun xcresulttool export attachments`.
    private func render(_ model: ShareModel, _ name: String, state: ControlActiveState = .key) async throws {
        try await picture(ShareView(model: model), name, size: NSSize(width: 440, height: 560), state: state)
    }

    private func picture(_ view: some View, _ name: String, size: NSSize, state: ControlActiveState = .key) async throws {
        guard ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] != nil else { return }
        for (look, appearance) in [("hell", NSAppearance.Name.aqua), ("dunkel", .darkAqua)] {
            let image = try await bitmap(view, size: size, appearance: appearance, state: state)
            let png = try XCTUnwrap(image.representation(using: .png, properties: [:]))
            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: UTType.png.identifier)
            attachment.name = "\(name)-\(look)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func bitmap(_ view: some View, size: NSSize, appearance: NSAppearance.Name,
                        state: ControlActiveState = .key) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view.environment(\.locale, Locale(identifier: "de_DE"))
            .environment(\.controlActiveState, state)
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .seconds(1))
        host.layoutSubtreeIfNeeded()
        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }
}
