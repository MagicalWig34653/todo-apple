import AppKit
import SwiftUI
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
        let empty = try await self.model([])
        XCTAssertEqual(empty.phase, .empty)
        try await render(empty, "mac-leer")
    }

    /// Light and dark pictures as test attachments (the test host is sandboxed): TEST_RUNNER_TODO_TOUR_OUT set, then
    /// `xcrun xcresulttool export attachments`.
    private func render(_ model: ShareModel, _ name: String) async throws {
        guard ProcessInfo.processInfo.environment["TODO_TOUR_OUT"] != nil else { return }
        for (look, appearance) in [("hell", NSAppearance.Name.aqua), ("dunkel", .darkAqua)] {
            let host = NSHostingView(rootView: ShareView(model: model).environment(\.locale, Locale(identifier: "de_DE"))
                .background(Color(nsColor: .windowBackgroundColor)))
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 440, height: 560), styleMask: [.titled],
                                  backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            try await Task.sleep(for: .seconds(1))
            host.layoutSubtreeIfNeeded()
            let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            let png = try XCTUnwrap(image.representation(using: .png, properties: [:]))
            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: UTType.png.identifier)
            attachment.name = "\(name)-\(look)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
