import Foundation

// Card 752EA185: "Freigeben für" in the new-project dialog, the same choices and defaults as the PWA (todo 995ab04,
// `web/src/lib/newProjectAccess.ts`). No UI; the dialog and `AppModel.addProject` use it.

/// One checkbox of the dialog. `brain`: holds an active mandate (the project joins it too). `automatic`: the connection reaches
/// "all my projects except …", so a new project is in anyway.
public struct AccessChoice: Equatable, Identifiable, Sendable {
    public let grantID: UUID
    public let name: String
    public let brain: Bool
    public let automatic: Bool
    public var id: UUID { grantID }
}

/// The last choice of this device: which connections were offered and which of them were checked.
public struct RememberedAccess: Codable, Equatable, Sendable {
    public var known: [UUID]
    public var checked: [UUID]
    public init(known: [UUID], checked: [UUID]) { self.known = known; self.checked = checked }
}

extension BrainMandate {
    /// Not revoked, not void because its connection was revoked, not moved to a newer connection (the PWA's `mandateStatus`).
    public var isActive: Bool { grantRevokedReason != "superseded" && revokedAt == nil && active }
}

public enum NewProjectAccess {
    /// What creating the project still has to do: add it to these connections and save these mandates.
    public struct Plan: Equatable, Sendable {
        public struct MandateSave: Equatable, Sendable { public let grantID: UUID; public let selection: ProjectSelection }
        public var connect: [UUID]
        public var mandates: [MandateSave]
        public init(connect: [UUID], mandates: [MandateSave]) { self.connect = connect; self.mandates = mandates }
    }

    /// The person's living connections, by name.
    public static func choices(grants: [Connection], mandates: [BrainMandate]) -> [AccessChoice] {
        grants.active
            .map { g in
                AccessChoice(grantID: g.id, name: g.displayName.isEmpty ? "?" : g.displayName,
                             brain: mandates.contains { $0.grantID == g.id && $0.isActive }, automatic: g.selection?.mode == .allExcept)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The last choice for every connection offered then; the others (all of them the first time, or a brain that signed in
    /// again under a new id) are checked if they hold a brain mandate.
    public static func checkedByDefault(_ choices: [AccessChoice], remembered: RememberedAccess?) -> [UUID] {
        choices
            .filter { c in
                if let remembered, remembered.known.contains(c.grantID) { return remembered.checked.contains(c.grantID) }
                return c.brain
            }
            .map(\.grantID)
    }

    /// Checked connections get the project; a checked brain also gets it in its mandate (its rule stays). What covers the
    /// project anyway ("alle außer …") and inactive mandates are left alone. `readable`: the person's projects now; the server
    /// refuses a mandate that still names a deleted or withdrawn one, so those drop out.
    public static func plan(projectID: UUID, checked: [UUID], grants: [Connection], mandates: [BrainMandate], readable: [UUID]) -> Plan {
        var plan = Plan(connect: [], mandates: [])
        for g in grants where !g.revoked && checked.contains(g.id) {
            if g.selection?.mode != .allExcept { plan.connect.append(g.id) }
            guard let m = mandates.first(where: { $0.grantID == g.id && $0.isActive }), m.selection?.mode != .allExcept else { continue }
            var selection = ProjectSelection.from(explicit: m.explicitProjectIDs ?? m.projectIDs, rule: m.selection)
            selection.projectIDs = selection.projectIDs.filter { $0 != projectID && readable.contains($0) } + [projectID]
            plan.mandates.append(.init(grantID: g.id, selection: selection))
        }
        return plan
    }

    /// Connections first, then mandates (a mandate needs the project in the connection's reach).
    public static func apply(_ plan: Plan, projectID: UUID, client: APIClient) async throws {
        for grantID in plan.connect { try await client.addProjectConnection(projectID, grantID: grantID) }
        for m in plan.mandates { _ = try await client.saveBrainMandate(grantID: m.grantID, selection: m.selection) }
    }

    // MARK: Memory (UserDefaults, like the PWA's localStorage)

    static let storeKey = "todo.newProjectAccess"

    public static func remembered(in defaults: UserDefaults = .standard) -> RememberedAccess? {
        defaults.data(forKey: storeKey).flatMap { try? JSONDecoder().decode(RememberedAccess.self, from: $0) }
    }

    public static func remember(_ value: RememberedAccess, in defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: storeKey) }
    }
}

private struct ConnectBody: Encodable { let grantID: UUID }

extension APIClient {
    /// Adds the project to a connection (`PUT /v1/projects/{id}/connections`, needs manage on the project).
    public func addProjectConnection(_ projectID: UUID, grantID: UUID) async throws {
        try await sendNoContent("PUT", "v1/projects/\(projectID.uuidString)/connections", body: ConnectBody(grantID: grantID))
    }
}
