import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import TodoCore

/// The mailbox of the share extension (card 2ED1127F): every share is stored first and sent afterwards.
final class ShareBoxTests: XCTestCase {
    private var directory: URL!
    private var box: ShareBox!
    private var client: APIClient!
    private let user = UUID(), inbox = UUID(), other = UUID()
    private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4])
    private let server = "http://test.invalid"

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        directory = FileManager.default.temporaryDirectory.appending(path: "sharebox-\(UUID().uuidString)")
        box = ShareBox(directory: directory)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: server)!, session: URLSession(configuration: config),
                           tokenStore: InMemoryTokenStore(token: "tok"))
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private func item(project: UUID? = nil, user: UUID?, due: Date? = nil) -> SharedItem {
        SharedItem(server: server, userID: user, projectID: project, title: "A page", notes: "https://example.org", dueAt: due)
    }

    private var requests: [String] { MockURLProtocol.seen.map { "\($0.httpMethod!) \($0.url!.path)" } }
    private var mutations: [[String: Any]] {
        MockURLProtocol.seen.filter { $0.url!.path == "/v1/sync/mutations" }
            .map { (try! JSONSerialization.jsonObject(with: $0.httpBody!)) as! [String: Any] }
    }

    private func answer(mutation status: Int = 201, attachments: String = "[]", begin: Int = 200,
                        label: Int = 204, refusedFile: String? = nil) {
        let inbox = inbox, other = other, png = png
        MockURLProtocol.handler = { r in
            let path = r.url!.path, aid = UUID()
            if status < 0 { return (-1, Data()) }
            if path == "/v1/projects" {
                return (200, Data(#"[{"id":"\#(other)","name":"Verein","version":1},{"id":"\#(inbox)","name":"Eingang","version":1}]"#.utf8))
            }
            if path == "/v1/sync/mutations" {
                guard status < 300 else { return (status, Data(#"{"reason":"nope","error":true}"#.utf8)) }
                let body = (try! JSONSerialization.jsonObject(with: r.httpBody!)) as! [String: Any]
                return (status, Data(#"{"mutationID":"\#(body["mutationID"]!)","type":"\#(body["type"]!)","id":"\#(body["id"]!)","deleted":false,"cursor":"c1"}"#.utf8))
            }
            if path.hasSuffix("/attachments") { return (200, Data(attachments.utf8)) }
            if path.contains("/labels/") { return (label, label < 300 ? Data() : Data(#"{"reason":"not_found","error":true}"#.utf8)) }
            if path == "/v1/attachments/begin" {
                if let refusedFile, String(decoding: r.httpBody!, as: UTF8.self).contains(refusedFile) {
                    return (422, Data(#"{"reason":"attachment_too_large","error":true}"#.utf8))
                }
                guard begin < 300 else { return (begin, Data(#"{"reason":"attachment_too_large","error":true}"#.utf8)) }
                return (200, Data(#"{"attachmentID":"\#(aid)","uploadURL":"/v1/attachments/\#(aid)/upload","token":"cap","expiresAt":"2026-12-23T10:15:00Z"}"#.utf8))
            }
            if path.hasSuffix("/complete") {
                return (200, Data(#"{"id":"\#(aid)","taskID":"\#(UUID())","filename":"a.png","role":"reference","mediaType":"image/png","size":\#(png.count),"checksum":"x","status":"complete"}"#.utf8))
            }
            return (204, Data())
        }
    }

    func testAddKeepsItemAndFilesOnDisk() throws {
        let stored = try box.add(item(user: user), files: [("photo.png", "image/png", png)])
        let loaded = try XCTUnwrap(ShareBox(directory: directory).items().first)
        XCTAssertEqual(loaded.id, stored.id)
        XCTAssertEqual(loaded.files.map(\.name), ["photo.png"])
        XCTAssertEqual(try box.data(of: loaded.files[0], in: loaded), png)
    }

    func testSendCreatesTaskInInboxAndRemovesItem() async throws {
        answer()
        let stored = try box.add(item(user: user, due: Date(timeIntervalSince1970: 1_800_000_000)), files: [("photo.png", "image/png", png)])
        let result = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(result, .sent)
        XCTAssertTrue(box.items().isEmpty)
        XCTAssertEqual(mutations.map { $0["type"] as? String }, ["task.create", "task.planning"])
        XCTAssertEqual(mutations[0]["id"] as? String, stored.id.uuidString)
        XCTAssertEqual(mutations[0]["projectID"] as? String, inbox.uuidString)
        XCTAssertEqual(mutations[0]["title"] as? String, "A page")
        XCTAssertEqual(mutations[0]["description"] as? String, "https://example.org")
        XCTAssertTrue(requests.contains("POST /v1/attachments/begin"))
    }

    func testOfflineKeepsItemAndResendsWithTheSameIDs() async throws {
        answer(mutation: -1)
        let stored = try box.add(item(project: other, user: user), files: [])
        let first = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(first, .waiting)
        XCTAssertEqual(box.items().count, 1)
        answer()
        await box.flush(client: client, server: server, userID: user)
        XCTAssertTrue(box.items().isEmpty)
        XCTAssertEqual(mutations.count, 2)
        XCTAssertEqual(mutations[0]["mutationID"] as? String, mutations[1]["mutationID"] as? String)
        XCTAssertEqual(mutations[1]["projectID"] as? String, other.uuidString)
    }

    func testResendSkipsAFileTheCardAlreadyHas() async throws {
        let have = #"[{"id":"\#(UUID())","taskID":"\#(UUID())","filename":"photo.png","role":"reference","mediaType":"image/png","size":12,"checksum":"\#(AttachmentRules.sha256Hex(png))","status":"complete"}]"#
        answer(attachments: have)
        let stored = try box.add(item(user: user), files: [("photo.png", "image/png", png)])
        let result = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(result, .sent)
        XCTAssertFalse(requests.contains("POST /v1/attachments/begin"))
    }

    func testServerRefusalIsKeptWithReasonAndNotRetried() async throws {
        answer(mutation: 403)
        let stored = try box.add(item(project: other, user: user), files: [])
        let result = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(result, .rejected)
        XCTAssertEqual(box.items().first?.problem, .refused)
        MockURLProtocol.seen = []
        await box.flush(client: client, server: server, userID: user)
        XCTAssertTrue(MockURLProtocol.seen.isEmpty)
        // "Move to the inbox" gives it a new chance.
        answer()
        try box.move(stored.id, to: nil)
        await box.flush(client: client, server: server, userID: user)
        XCTAssertTrue(box.items().isEmpty)
        XCTAssertEqual(mutations.first?["projectID"] as? String, inbox.uuidString)
    }

    func testRefusedFileAfterTheTaskExists() async throws {
        answer(begin: 422)
        let stored = try box.add(item(user: user), files: [("photo.png", "image/png", png)])
        let result = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(result, .rejected)
        XCTAssertEqual(box.items().first?.problem, .fileRefused)
        XCTAssertEqual(box.items().first?.taskCreated, true)
    }

    func testAnotherAccountOrNoAccountIsNeverSentUntilClaimed() async throws {
        answer()
        let foreign = try box.add(item(user: UUID()), files: [])
        let anonymous = try box.add(item(user: nil), files: [])
        await box.flush(client: client, server: server, userID: user)
        XCTAssertTrue(MockURLProtocol.seen.isEmpty)
        XCTAssertEqual(box.waiting(server: server, userID: user).map(\.id), [anonymous.id])
        try box.claim(anonymous.id, server: server, userID: user)
        await box.flush(client: client, server: server, userID: user)
        XCTAssertEqual(box.items().map(\.id), [foreign.id])
    }

    func testRemoveAllOfOneAccountLeavesOthers() throws {
        _ = try box.add(item(user: user), files: [])
        let foreign = try box.add(item(user: UUID()), files: [])
        box.removeAll(server: server, userID: user)
        XCTAssertEqual(box.items().map(\.id), [foreign.id])
    }

    func testContextRoundTripAndClear() throws {
        let context = ShareContext(server: server, userID: user, projects: [.init(id: inbox, name: "Eingang", depth: 0)])
        box.saveContext(context)
        XCTAssertEqual(box.context(), context)
        box.saveContext(nil)
        XCTAssertNil(box.context())
    }

    func testLabelsAreSetAndAVanishedOneIsSkipped() async throws {
        answer()
        let label = UUID()
        var shared = item(user: user)
        shared.labelIDs = [label]
        let stored = try box.add(shared, files: [])
        let result = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(result, .sent)
        XCTAssertTrue(requests.contains("PUT /v1/tasks/\(stored.id.uuidString)/labels/\(label.uuidString)"))
        answer(label: 404)
        let again = try box.add(shared, files: [])
        let second = await box.send(again.id, client: client, server: server, userID: user)
        XCTAssertEqual(second, .sent, "a deleted label must not keep the task waiting")
    }

    func testARefusedFileLetsTheOthersThroughAndCanBeRetried() async throws {
        answer(refusedFile: "bad.png")
        let second = png + Data([9])
        let stored = try box.add(item(user: user), files: [("bad.png", "image/png", png), ("good.png", "image/png", second)])
        let recorder = Recorder()
        let result = await box.send(stored.id, client: client, server: server, userID: user) { recorder.add([$0, $1]) }
        XCTAssertEqual(result, .rejected)
        XCTAssertEqual(recorder.values, [[1, 2], [2, 2]])
        XCTAssertEqual(requests.filter { $0 == "POST /v1/attachments/begin" }.count, 2)
        XCTAssertEqual(box.item(stored.id)?.files.map(\.name), ["bad.png"])
        XCTAssertEqual(box.item(stored.id)?.problem, .fileRefused)
        answer()
        try box.retry(stored.id)
        let retried = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(retried, .sent)
    }

    func testRefusedItemCanGoToAnotherProject() async throws {
        answer(mutation: 403)
        let stored = try box.add(item(project: other, user: user), files: [])
        _ = await box.send(stored.id, client: client, server: server, userID: user)
        answer()
        MockURLProtocol.seen = []
        try box.move(stored.id, to: inbox)
        let result = await box.send(stored.id, client: client, server: server, userID: user)
        XCTAssertEqual(result, .sent)
        XCTAssertEqual(mutations.first?["projectID"] as? String, inbox.uuidString)
    }

    // MARK: what a share turns into

    func testDraftTitlesAndNotes() {
        let url = URL(string: "https://www.example.org/path")!
        XCTAssertEqual(ShareDraft(pageTitle: "Gutter offer", url: url).title, .text("Gutter offer"))
        XCTAssertEqual(ShareDraft(pageTitle: "Gutter offer", url: url, selection: "two lines").notes, "https://www.example.org/path\n\ntwo lines")
        XCTAssertEqual(ShareDraft(url: url).title, .text("example.org"))
        XCTAssertEqual(ShareDraft(text: "first line\nsecond").title, .text("first line"))
        XCTAssertEqual(ShareDraft(text: "first line\nsecond").notes, "first line\nsecond")
        XCTAssertEqual(ShareDraft(files: [("offer.pdf", "application/pdf")]).title, .text("offer"))
        XCTAssertEqual(ShareDraft(files: [("a.jpg", "image/jpeg")]).title, .photos(1))
        XCTAssertEqual(ShareDraft(files: [("a.jpg", "image/jpeg"), ("b.jpg", "image/jpeg")]).title, .photos(2))
        XCTAssertEqual(ShareDraft(files: [("a.jpg", "image/jpeg"), ("b.pdf", "application/pdf")]).title, .files(2))
        XCTAssertTrue(ShareDraft().isEmpty)
    }

    private func picture(_ type: UTType, side: Int) -> Data {
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        var seed: UInt64 = 7
        let pixels = context.data!.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * side)
        for i in 0..<context.bytesPerRow * side { seed = seed &* 6_364_136_223_846_793_005 &+ 1; pixels[i] = UInt8(truncatingIfNeeded: seed >> 33) }
        let out = NSMutableData()
        let destination = CGImageDestinationCreateWithData(out, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return out as Data
    }

    func testFilePreparation() {
        XCTAssertEqual(ShareFiles.prepare(name: "a.png", data: png), .ready(name: "a.png", mediaType: "image/png", data: png))
        guard case .ready(let name, let type, _) = ShareFiles.prepare(name: "IMG_1.heic", data: picture(.heic, side: 64)) else { return XCTFail("heic") }
        XCTAssertEqual([name, type], ["IMG_1.jpg", "image/jpeg"])
        let huge = picture(.png, side: 2200)
        XCTAssertGreaterThan(huge.count, AttachmentRules.maxSize)
        guard case .ready(_, let smallType, let small) = ShareFiles.prepare(name: "big.png", data: huge) else { return XCTFail("big") }
        XCTAssertEqual(smallType, "image/jpeg")
        XCTAssertLessThanOrEqual(small.count, AttachmentRules.maxSize)
        // Any other file goes along as it is and is only ever downloaded.
        for name in ["list.zip", "offer.docx", "clip.mov", "notes.txt"] {
            let data = Data("PK\u{3}\u{4} \(name)".utf8)
            XCTAssertEqual(ShareFiles.prepare(name: name, data: data), .ready(name: name, mediaType: "application/octet-stream", data: data))
        }
        let gif = picture(.gif, side: 16)
        XCTAssertEqual(ShareFiles.prepare(name: "a.gif", data: gif), .ready(name: "a.gif", mediaType: "application/octet-stream", data: gif))
        XCTAssertEqual(ShareFiles.prepare(name: "empty.txt", data: Data()), .unsupported(name: "empty.txt"))
        XCTAssertEqual(ShareFiles.prepare(name: "big.zip", data: Data(count: AttachmentRules.maxSize + 1)), .tooLarge(name: "big.zip"))
        XCTAssertEqual(ShareFiles.prepare(name: "big.pdf", data: Data("%PDF-".utf8) + Data(count: AttachmentRules.maxSize)), .tooLarge(name: "big.pdf"))
    }
}

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [[Int]] = []
    var values: [[Int]] { lock.withLock { list } }
    func add(_ value: [Int]) { lock.withLock { list.append(value) } }
}
