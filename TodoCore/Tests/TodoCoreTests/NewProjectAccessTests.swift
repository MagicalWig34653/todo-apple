import XCTest
@testable import TodoCore

/// Card 752EA185: "Freigeben für" in the new-project dialog, same choices and defaults as the PWA (todo 995ab04,
/// `web/tests/newProjectAccess.test.ts`): own living connections, the brain (active mandate) checked the first time,
/// afterwards the last choice; creating the project adds it to the checked connections and to a checked brain's mandate.
final class NewProjectAccessTests: XCTestCase {
    let old = UUID(), new = UUID(), deleted = UUID(), group = UUID()
    let b = UUID(), w = UUID(), c = UUID(), x = UUID(), a = UUID()

    private func grant(_ id: UUID, _ name: String, revoked: Bool = false, selection: ProjectSelection? = nil) -> Connection {
        Connection(id: id, name: name, projectIDs: [old], selection: selection, revoked: revoked)
    }
    private func mandate(_ id: UUID, explicit: [UUID]? = nil, selection: ProjectSelection? = nil, active: Bool = true,
                         revokedAt: Date? = nil, reason: String? = nil) -> BrainMandate {
        BrainMandate(grantID: id, grantName: nil, projectIDs: [old], explicitProjectIDs: explicit, selection: selection,
                     active: active, revokedAt: revokedAt, grantRevokedReason: reason)
    }
    private var everything: ProjectSelection { ProjectSelection(mode: .allExcept) }
    private var brain: Connection { grant(b, "Brain (Mac)") }
    private var waechter: Connection { grant(w, "Wächter (Mac)") }
    private var codex: Connection { grant(c, "Codex") }

    // MARK: choices

    func testChoicesListLivingConnectionsByNameAndMarkBrainAndAutomatic() {
        let all = grant(a, "Alles", selection: everything)
        let choices = NewProjectAccess.choices(grants: [waechter, grant(x, "Alt", revoked: true), codex, brain, all],
                                               mandates: [mandate(b), mandate(c, active: false, revokedAt: Date())])
        XCTAssertEqual(choices.map(\.grantID), [a, b, c, w])
        XCTAssertEqual(choices.first { $0.grantID == b }?.name, "Brain (Mac)")
        XCTAssertEqual(choices.first { $0.grantID == b }?.brain, true)
        XCTAssertEqual(choices.first { $0.grantID == c }?.brain, false, "revoked mandate")
        XCTAssertEqual(choices.first { $0.grantID == a }?.automatic, true, "\"alle außer …\" covers new projects")
    }

    func testBrainWithAllExceptMandateIsNotAutomaticBecauseTheConnectionStillNeedsTheProject() {
        let choices = NewProjectAccess.choices(grants: [brain], mandates: [mandate(b, selection: everything)])
        XCTAssertEqual(choices.first?.automatic, false)
        XCTAssertEqual(choices.first?.brain, true)
    }

    func testSupersededOrGrantRevokedMandateIsNoBrain() {
        let choices = NewProjectAccess.choices(grants: [brain, waechter],
                                               mandates: [mandate(b, reason: "superseded"), mandate(w, active: false, reason: "grant_revoked")])
        XCTAssertEqual(choices.map(\.brain), [false, false])
    }

    // MARK: defaults

    func testFirstTimeOnlyTheBrainIsChecked() {
        let choices = NewProjectAccess.choices(grants: [brain, waechter, codex], mandates: [mandate(b)])
        XCTAssertEqual(NewProjectAccess.checkedByDefault(choices, remembered: nil), [b])
    }

    func testAfterwardsTheLastChoiceAsFarAsTheConnectionsExist() {
        let choices = NewProjectAccess.choices(grants: [brain, waechter, codex], mandates: [mandate(b)])
        let gone = UUID()
        let last = RememberedAccess(known: [b, c, w, gone], checked: [w, b, gone])
        XCTAssertEqual(Set(NewProjectAccess.checkedByDefault(choices, remembered: last)), [b, w])
        XCTAssertEqual(NewProjectAccess.checkedByDefault(choices, remembered: RememberedAccess(known: [b, c, w], checked: [])), [],
                       "nothing chosen last time stays nothing")
    }

    func testBrainThatSignedInAgainStartsLikeTheFirstTime() {
        let choices = NewProjectAccess.choices(grants: [brain, waechter, codex], mandates: [mandate(b)])
        let last = RememberedAccess(known: [UUID(), c, w], checked: [w])
        XCTAssertEqual(Set(NewProjectAccess.checkedByDefault(choices, remembered: last)), [b, w])
    }

    func testRememberedChoiceSurvivesTheStore() {
        let suite = UserDefaults(suiteName: "NewProjectAccessTests-\(UUID())")!
        XCTAssertNil(NewProjectAccess.remembered(in: suite))
        let value = RememberedAccess(known: [b, w], checked: [w])
        NewProjectAccess.remember(value, in: suite)
        XCTAssertEqual(NewProjectAccess.remembered(in: suite), value)
    }

    // MARK: plan

    func testPlanAddsTheProjectToCheckedConnectionsAndToTheMandateOfACheckedBrain() {
        let plan = NewProjectAccess.plan(projectID: new, checked: [b, w], grants: [brain, waechter, codex],
                                         mandates: [mandate(b, explicit: [old])], readable: [old, new])
        XCTAssertEqual(plan.connect, [b, w])
        XCTAssertEqual(plan.mandates.map(\.grantID), [b])
        XCTAssertEqual(plan.mandates.first?.selection, ProjectSelection(projectIDs: [old, new]))
    }

    func testPlanLeavesOutProjectsTheCurrentPersonCanNoLongerRead() {
        let plan = NewProjectAccess.plan(projectID: new, checked: [b], grants: [brain],
                                         mandates: [mandate(b, explicit: [old, deleted])], readable: [old, new])
        XCTAssertEqual(plan.mandates.first?.selection.projectIDs, [old, new])
    }

    func testPlanKeepsTheRuleAndLeavesOutWhatCoversTheProjectAnyway() {
        let rule = ProjectSelection(projectIDs: [old], groupIDs: [group])
        let plan = NewProjectAccess.plan(projectID: new, checked: [b, a], grants: [brain, grant(a, "Alles", selection: everything)],
                                         mandates: [mandate(b, explicit: [old], selection: rule), mandate(a, selection: everything)],
                                         readable: [old, new])
        XCTAssertEqual(plan.connect, [b], "\"alle außer …\" gets the project anyway")
        XCTAssertEqual(plan.mandates.map(\.grantID), [b])
        XCTAssertEqual(plan.mandates.first?.selection, ProjectSelection(projectIDs: [old, new], groupIDs: [group]))
    }

    func testPlanWithNothingCheckedOrOnlyUnknownAndRevokedConnectionsDoesNothing() {
        XCTAssertEqual(NewProjectAccess.plan(projectID: new, checked: [], grants: [brain], mandates: [mandate(b)], readable: [new]),
                       NewProjectAccess.Plan(connect: [], mandates: []))
        XCTAssertEqual(NewProjectAccess.plan(projectID: new, checked: [x, UUID()], grants: [grant(x, "Alt", revoked: true)], mandates: [], readable: [new]),
                       NewProjectAccess.Plan(connect: [], mandates: []))
    }

    func testPlanDoesNotBringAnInactiveMandateBack() {
        let plan = NewProjectAccess.plan(projectID: new, checked: [b], grants: [brain],
                                         mandates: [mandate(b, active: false, revokedAt: Date())], readable: [new])
        XCTAssertEqual(plan.connect, [b])
        XCTAssertTrue(plan.mandates.isEmpty)
    }

    // MARK: requests

    func testApplyingThePlanSendsPutConnectionThenPutMandate() async throws {
        let store = InMemoryTokenStore(); try store.save("tok")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
        MockURLProtocol.seen = []
        MockURLProtocol.handler = { req in
            let path = req.url?.path ?? ""
            if path.hasSuffix("/connections") { return (200, Data("[]".utf8)) }
            return (200, Data(#"{"grantID":"\#(self.b)","projectIDs":[],"active":true}"#.utf8))
        }
        let plan = NewProjectAccess.plan(projectID: new, checked: [b, w], grants: [brain, waechter],
                                         mandates: [mandate(b, explicit: [old])], readable: [old, new])
        try await NewProjectAccess.apply(plan, projectID: new, client: client)
        let calls = MockURLProtocol.seen.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" }
        XCTAssertEqual(calls, ["PUT /v1/projects/\(new.uuidString)/connections", "PUT /v1/projects/\(new.uuidString)/connections",
                               "PUT /v1/settings/brain-mandate"])
        let first = (try JSONSerialization.jsonObject(with: MockURLProtocol.seen[0].httpBody ?? Data())) as? [String: Any]
        XCTAssertEqual(first?["grantID"] as? String, b.uuidString)
    }
}
