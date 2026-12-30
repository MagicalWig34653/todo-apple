import Foundation
import XCTest

@testable import TodoCore

/// Opt-in seed of `scripts/ui-tests-assignments.sh` (card E9300901): two accounts in one shared project with cards,
/// questions and reviews assigned to Bert, to Anna and to nobody. Needs a fresh database and `PASSWORD_LOGIN_ENABLED`.
final class LiveAssignmentSeed: XCTestCase {
    private struct Account: Encodable { let userID: UUID; let token: String }
    private struct Item: Encodable { let taskID: UUID; let title: String; var itemID: UUID? }
    private struct Seed: Encodable { let anna, bert: Account; let projectID: UUID; let items: [String: Item] }

    func testSeedAssignments() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["TODO_LIVE_ASSIGN_OUT"], let url = env["TODO_LIVE_BASE_URL"].flatMap(URL.init(string:)),
              let origin = env["TODO_LIVE_RP_ORIGIN"] else { throw XCTSkip("TODO_LIVE_ASSIGN_OUT / _BASE_URL not set") }

        func register(_ token: String, _ name: String) async throws -> (APIClient, Account) {
            let store = InMemoryTokenStore()
            let client = APIClient(baseURL: url, tokenStore: store)
            let user = try await client.registerWithPasskey(token: token, displayName: name, authenticator: VirtualPasskey(origin: origin))
            return (client, Account(userID: user.id, token: try XCTUnwrap(store.load())))
        }
        let (anna, annaAccount) = try await register("dev-bootstrap-only", "Anna")
        let invite = try await anna.createInvitation()
        let (bertClient, bertAccount) = try await register(invite.token, "Bert")
        // These tests read the "Für dich" lists: the decision stack has its own tests (card 2D66CC0A).
        try await anna.saveDecisionStack(false)
        try await bertClient.saveDecisionStack(false)
        let project = try await anna.createProject(name: "Garten")
        _ = try await anna.setGrant(projectID: project.id, principalType: .person, principalID: bertAccount.userID, role: .edit)

        var items: [String: Item] = [:]
        func task(_ title: String) async throws -> TodoTask { try await anna.createTask(projectID: project.id, title: title) }
        func question(_ key: String, _ title: String, _ prompt: String, to person: UUID?) async throws {
            let card = try await task(title)
            let q = try await anna.askQuestion(taskID: card.id, prompt: prompt, options: ["Ja", "Nein"])
            if let person { _ = try await anna.setQuestionAssignee(q.id, to: person) }
            items[key] = Item(taskID: card.id, title: title, itemID: q.id)
        }
        func review(_ key: String, _ title: String, _ summary: String, to person: UUID?) async throws {
            let card = try await task(title)
            let r = try await anna.requestReview(taskID: card.id, summary: summary)
            if let person { _ = try await anna.setReviewAssignee(r.id, to: person) }
            items[key] = Item(taskID: card.id, title: title, itemID: r.id)
        }
        func assigned(_ key: String, _ title: String, to person: UUID) async throws {
            let card = try await task(title)
            _ = try await anna.setTaskAssignee(card.id, to: person)
            items[key] = Item(taskID: card.id, title: title)
        }
        let bert = bertAccount.userID, me = annaAccount.userID
        try await question("question", "Beet planen", "Soll Lavendel ins Beet?", to: bert)
        try await review("review", "Zaun streichen", "Der Zaun ist gestrichen.", to: bert)
        try await assigned("task", "Rosen schneiden", to: bert)
        try await question("open", "Teich anlegen", "Soll der Teich tief werden?", to: nil)
        try await review("annaReview", "Weg pflastern", "Der Weg liegt.", to: me)
        try await question("pushQuestion", "Hecke schneiden", "Soll die Hecke niedriger werden?", to: me)
        try await review("pushReview", "Schuppen aufräumen", "Der Schuppen ist leer.", to: me)
        try await assigned("pushTask", "Rasen mähen", to: me)

        let mine = try await APIClient(baseURL: url, tokenStore: InMemoryTokenStore(token: bertAccount.token)).forMe()
        XCTAssertEqual(mine.count, 3, "Bert is responsible for exactly one question, one review and one card")
        try JSONEncoder().encode(Seed(anna: annaAccount, bert: bertAccount, projectID: project.id, items: items))
            .write(to: URL(fileURLWithPath: out))
    }
}
