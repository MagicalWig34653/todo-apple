import XCTest
@testable import TodoCore

/// Opt-in seed for the screenshot runs of card 65124E26 (time display like the PWA): a project "Zeitanzeige" in board view with
/// a changed card, an unchanged card, a card with an answered question and a card with a pending review. Writes `{"token":...}`
/// to `TODO_LIVE_SEED_OUT`. Needs a fresh scratch backend (`TODO_LIVE_BASE_URL`), like `LiveReviewVariantsTests`.
final class LiveZeitanzeigeTests: XCTestCase {
    struct ReviewInput: Encodable { let summary: String; let agentName: String? }

    func testSeedZeitanzeige() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["TODO_LIVE_SEED_OUT"], let raw = env["TODO_LIVE_BASE_URL"], let url = URL(string: raw) else { throw XCTSkip("seed variables not set") }
        let store = InMemoryTokenStore()
        let a = APIClient(baseURL: url, tokenStore: store)
        guard try await a.capabilities().bootstrapOpen else { throw XCTSkip("bootstrap already used; start a fresh backend database") }
        _ = try await a.registerWithPasskey(token: env["TODO_LIVE_BOOTSTRAP_TOKEN"] ?? "dev-bootstrap-only", displayName: "Lino zeit",
                                            authenticator: VirtualPasskey(origin: env["TODO_LIVE_RP_ORIGIN"] ?? "http://localhost:25173"))
        let p = try await a.createProject(name: "Zeitanzeige")
        let prefs = try await a.projectPrefs(for: p.id)
        _ = try await a.patchProjectPrefs(p.id, revision: prefs.revision, ProjectPrefsPatch(view: "board"))

        let changed = try await a.createTask(projectID: p.id, title: "Karte geändert")
        _ = try await a.createTask(projectID: p.id, title: "Karte unverändert")
        let asked = try await a.createTask(projectID: p.id, title: "Frage beantwortet")
        let q = try await a.askQuestion(taskID: asked.id, prompt: "Soll die Startseite zuerst auf Mobil optimiert werden?", options: ["Ja, mobil zuerst", "Desktop zuerst"], agentName: "Claude")
        let review = try await a.createTask(projectID: p.id, title: "Review offen")
        let _: Review = try await a.send("POST", "v1/tasks/\(review.id.uuidString.lowercased())/review", body: ReviewInput(summary: "Texte sind eingebaut. Bitte freigeben.", agentName: "Claude"))
        try await Task.sleep(for: .seconds(3))
        _ = try await a.answerQuestion(q.id, answer: "Ja, mobil zuerst")
        _ = try await a.updateTask(changed.id, version: changed.version, TaskUpdate(description: "Nachträglich ergänzt."))
        try await a.saveDecisionStack(false) // these UI tests read the "Für dich" lists
        try JSONSerialization.data(withJSONObject: ["token": try XCTUnwrap(try store.load())]).write(to: URL(fileURLWithPath: out))
    }
}
