import Foundation

// MARK: Internal deploy targets (contracts/deploy.yaml, backend ADR 0039): read only, administrators.

/// The server setting `security.deployPrivateTargets`: internal hosts and networks that administrators may use as deploy
/// targets. The app only shows it; it is changed in the web app.
public struct DeployAllowList: Equatable, Sendable {
    public let entries: [String]
    /// Fixed by `DEPLOY_PRIVATE_TARGETS` on the server.
    public let fixedByServer: Bool

    public init(entries: [String], fixedByServer: Bool) {
        self.entries = entries; self.fixedByServer = fixedByServer
    }
}

private struct AdminSettingsDocument: Decodable {
    struct Setting: Decodable {
        let key: String
        let locked: Bool
        /// Only text values; booleans and numbers of other settings stay nil.
        let value: String?

        private enum CodingKeys: String, CodingKey { case key, locked, value }
        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            locked = try c.decode(Bool.self, forKey: .locked)
            value = try? c.decode(String.self, forKey: .value)
        }
    }
    let settings: [Setting]
}

extension APIClient {
    /// `GET /v1/admin/settings` (administrators only). nil: this server does not know the setting yet.
    public func deployAllowList() async throws -> DeployAllowList? {
        let document: AdminSettingsDocument = try await send("GET", "v1/admin/settings")
        guard let setting = document.settings.first(where: { $0.key == "security.deployPrivateTargets" }) else { return nil }
        let entries = (setting.value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return DeployAllowList(entries: entries, fixedByServer: setting.locked)
    }
}
