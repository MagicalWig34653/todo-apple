import Foundation

/// Who may use the assistant (card 5EFACBBD, contracts/assistant-chat.yaml). Administrators only.
public struct AssistantAccount: Decodable, Sendable, Equatable, Identifiable {
    public let userID: UUID
    public let name: String
    public var id: UUID { userID }

    public init(userID: UUID, name: String) {
        self.userID = userID
        self.name = name
    }
}

/// An account of the server as far as picking one needs it (`GET /v1/admin/users`, contracts/admin-settings.yaml).
public struct AdminAccount: Decodable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    /// "disabled" or "anonymized" accounts are not offered.
    public let status: String?

    private enum CodingKeys: String, CodingKey { case id, name = "displayName", status }

    public init(id: UUID, name: String, status: String? = nil) {
        self.id = id
        self.name = name
        self.status = status
    }
}

extension [AdminAccount] {
    /// The active accounts that are not on the list yet, by name.
    public func candidates(without accounts: [AssistantAccount]) -> [AdminAccount] {
        let listed = Set(accounts.map(\.userID))
        return filter { !listed.contains($0.id) && ($0.status ?? "active") == "active" }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

extension APIClient {
    public func assistantAccounts() async throws -> [AssistantAccount] {
        struct Reply: Decodable { let accounts: [AssistantAccount] }
        let reply: Reply = try await send("GET", "v1/admin/assistant-access")
        return reply.accounts
    }

    public func addAssistantAccount(_ userID: UUID) async throws {
        let _: AssistantAccount = try await send("PUT", "v1/admin/assistant-access/accounts/\(userID.uuidString)")
    }

    public func removeAssistantAccount(_ userID: UUID) async throws {
        try await sendNoContent("DELETE", "v1/admin/assistant-access/accounts/\(userID.uuidString)")
    }

    public func adminAccounts() async throws -> [AdminAccount] { try await send("GET", "v1/admin/users") }
}
