import XCTest
@testable import TodoCore

/// Card 752EA185 end to end against a real backend (skipped without `TODO_LIVE_BASE_URL`; needs a fresh database): a new project
/// is shared with "Brain" (connection and mandate) and "Wächter" (connection only) exactly as the new-project dialog does, and a
/// connection that was not checked does not see it. `testSeedAccessTour` seeds the account of the picture tour
/// (`App/UITests/NewProjectAccessTour.swift`).
final class LiveNewProjectAccessTests: XCTestCase {
    private struct Seeded { let a: APIClient; let old: Project; let brain: Connection; let waechter: Connection; let codex: Connection }

    private func seed(_ f: LiveEtappe2Tests.Fixture) async throws -> Seeded {
        let a = f.admin
        let old = try await a.createProject(name: "Umzug")
        _ = try await a.createProject(name: "Steuer 2026")
        _ = try await LiveMCPConnection.connect(a, name: "Brain", projects: [old.id])
        _ = try await LiveMCPConnection.connect(a, name: "Wächter", projects: [old.id])
        _ = try await LiveMCPConnection.connect(a, name: "Codex", projects: [old.id])
        let conns = try await a.connections().active
        let brain = try XCTUnwrap(conns.first { $0.displayName == "Brain" })
        _ = try await a.saveBrainMandate(grantID: brain.id, selection: ProjectSelection(projectIDs: [old.id]))
        return Seeded(a: a, old: old, brain: brain, waechter: try XCTUnwrap(conns.first { $0.displayName == "Wächter" }),
                      codex: try XCTUnwrap(conns.first { $0.displayName == "Codex" }))
    }

    func testNewProjectIsSharedWithBrainAndWaechterOnly() async throws {
        let f = try await LiveEtappe2Tests().fixture()
        let s = try await seed(f)
        let a = s.a

        // What the dialog offers: the three connections, the brain checked the first time.
        let choices = NewProjectAccess.choices(grants: try await a.connections(), mandates: try await a.brainMandates())
        XCTAssertEqual(choices.map(\.name), ["Brain", "Codex", "Wächter"])
        XCTAssertEqual(choices.filter(\.brain).map(\.name), ["Brain"])
        let byDefault = NewProjectAccess.checkedByDefault(choices, remembered: nil)
        XCTAssertEqual(byDefault, [s.brain.id])

        // The person also checks "Wächter" and creates the project (same calls as `AppModel.addProject`).
        let checked = byDefault + [s.waechter.id]
        let created = try await a.createProject(name: "Neues Projekt \(f.suffix)")
        let plan = NewProjectAccess.plan(projectID: created.id, checked: checked, grants: try await a.connections(),
                                         mandates: try await a.brainMandates(), readable: try await a.projects().map(\.id))
        try await NewProjectAccess.apply(plan, projectID: created.id, client: a)

        let after = try await a.connections()
        func reaches(_ grant: UUID) -> Bool { after.first { $0.id == grant }?.projectIDs.contains(created.id) ?? false }
        XCTAssertTrue(reaches(s.brain.id), "brain connection")
        XCTAssertTrue(reaches(s.waechter.id), "wächter connection")
        XCTAssertFalse(reaches(s.codex.id), "not checked")
        let mandates = try await a.brainMandates()
        let mandate = try XCTUnwrap(mandates.first { $0.grantID == s.brain.id })
        XCTAssertTrue(mandate.projectIDs.contains(created.id), "brain mandate")
        XCTAssertTrue(mandate.projectIDs.contains(s.old.id), "the old project stays in the mandate")
    }

    /// Account of the picture tour: connections Brain (with mandate), Wächter, Codex; writes `{"token":...}` to
    /// `TODO_LIVE_SEED_ACCESS_OUT`.
    func testSeedAccessTour() async throws {
        guard let out = ProcessInfo.processInfo.environment["TODO_LIVE_SEED_ACCESS_OUT"] else { throw XCTSkip("TODO_LIVE_SEED_ACCESS_OUT not set") }
        let f = try await LiveEtappe2Tests().fixture()
        _ = try await seed(f)
        let token = try XCTUnwrap(try f.adminStore.load())
        try JSONSerialization.data(withJSONObject: ["token": token]).write(to: URL(fileURLWithPath: out))
    }
}
