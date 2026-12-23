import Foundation

/// An open request for a higher role that this account may answer (contract `chat.yaml`, `GET /v1/me/role-requests`).
public struct RoleAsk: Decodable, Sendable, Equatable, Identifiable {
    /// The request itself (`subjectID` of its notification); nil on servers before `chat.yaml` 1.4.0.
    public let requestID: UUID?
    public let projectID: UUID
    public let projectName: String
    public let userID: UUID
    public let userName: String
    public let role: ShareRole

    /// At most one open request per person and project.
    public var id: String { "\(projectID.uuidString)/\(userID.uuidString)" }

    private enum CodingKeys: String, CodingKey { case requestID = "id", projectID, projectName, userID, userName, role }

    public init(requestID: UUID?, projectID: UUID, projectName: String, userID: UUID, userName: String, role: ShareRole) {
        self.requestID = requestID; self.projectID = projectID; self.projectName = projectName
        self.userID = userID; self.userName = userName; self.role = role
    }

    /// The request a tapped notification is about; nil if it is not open any more. Servers without ids: the first one of
    /// the notification's project.
    public static func tapped(in asks: [RoleAsk], requestID: UUID?, projectID: UUID?) -> RoleAsk? {
        if let found = asks.first(where: { $0.requestID != nil && $0.requestID == requestID }) { return found }
        return asks.first { $0.requestID == nil && $0.projectID == projectID }
    }
}

extension APIClient {
    public func roleAsks() async throws -> [RoleAsk] { try await send("GET", "v1/me/role-requests") }

    /// "Ablehnen"; granting goes through `setGrant`.
    public func declineRoleAsk(projectID: UUID, userID: UUID) async throws {
        try await sendNoContent("DELETE", "v1/projects/\(projectID.uuidString)/role-requests/\(userID.uuidString)")
    }
}
