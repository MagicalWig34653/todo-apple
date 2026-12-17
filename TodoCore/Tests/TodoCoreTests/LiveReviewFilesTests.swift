#if canImport(CoreText)
import CoreText
import XCTest
@testable import TodoCore

/// Seed for the app test `ReviewFilesServerE2E` (card BE8064D1), against a real backend with a fresh scratch database
/// (`TODO_LIVE_BASE_URL`, `TODO_LIVE_RP_ORIGIN`): a card with an old result file, a reference file and its identical copy,
/// and a pending review whose two variants are PDFs. Writes `{"token":...}` to `TODO_LIVE_SEED_OUT`.
final class LiveReviewFilesTests: XCTestCase {
    private struct VariantInput: Encodable { let id: String; let label: String; let description: String; let attachmentID: UUID }
    private struct ReviewInput: Encodable { let summary: String; let agentName: String; let variants: [VariantInput] }

    private static func pdf(_ title: String, pages: Int) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        for page in 1...pages {
            context.beginPDFPage(nil)
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 32, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: "\(title), Seite \(page)", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
            context.textPosition = CGPoint(x: 50, y: 700)  // a real page has a top margin; the viewer's page pill sits in it
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    func testSeedReviewFiles() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["TODO_LIVE_BASE_URL"], let url = URL(string: raw), let out = env["TODO_LIVE_SEED_OUT"] else {
            throw XCTSkip("TODO_LIVE_BASE_URL / TODO_LIVE_SEED_OUT not set")
        }
        let store = InMemoryTokenStore()
        let client = APIClient(baseURL: url, tokenStore: store)
        guard try await client.capabilities().bootstrapOpen else { throw XCTSkip("start a fresh backend database") }
        _ = try await client.registerWithPasskey(
            token: env["TODO_LIVE_BOOTSTRAP_TOKEN"] ?? "dev-bootstrap-only", displayName: "Lino",
            authenticator: VirtualPasskey(origin: env["TODO_LIVE_RP_ORIGIN"] ?? "http://localhost:25173"))
        let project = try await client.createProject(name: "Küche")
        let task = try await client.createTask(projectID: project.id, title: "Angebot Küche")

        func upload(_ name: String, _ role: AttachmentRole, _ data: Data) async throws -> UUID {
            try await client.uploadAttachment(taskID: task.id, filename: name, role: role, mediaType: "application/pdf", data: data).id
        }
        let measure = Self.pdf("Aufmass", pages: 1)
        _ = try await upload("Entwurf-alt.pdf", .result, Self.pdf("Alter Entwurf", pages: 1))
        _ = try await upload("Aufmass.pdf", .reference, measure)
        _ = try await upload("Aufmass-Kopie.pdf", .reference, measure)
        let a = try await upload("Angebot-Eiche.pdf", .result, Self.pdf("Angebot Eiche", pages: 2))
        let b = try await upload("Angebot-Stein.pdf", .result, Self.pdf("Angebot Stein", pages: 1))
        let _: Review = try await client.send(
            "POST", "v1/tasks/\(task.id.uuidString.lowercased())/review",
            body: ReviewInput(summary: "Zwei Angebote für die Arbeitsplatte, bitte eines wählen.", agentName: "Claude", variants: [
                VariantInput(id: "a", label: "Eiche massiv", description: "Warm, muss geölt werden.", attachmentID: a),
                VariantInput(id: "b", label: "Naturstein", description: "Hart und teurer.", attachmentID: b),
            ]))
        try JSONSerialization.data(withJSONObject: ["token": try XCTUnwrap(try store.load())]).write(to: URL(fileURLWithPath: out))
    }
}
#endif
