import Foundation

// MARK: Compare of a deploy target against GitHub (contracts/deploy.yaml, backend ADR 0041/0042).

public struct DeployTargetInfo: Decodable, Equatable, Sendable, Identifiable {
    public let id: UUID
    /// Missing in answers of old servers; the app needs it for the right to approve an upload.
    public let projectID: UUID?
    public let name: String
    public let stage: String
    private let `protocol`: String
    public let host: String
    public let port: Int
    public let basePath: String
    public let username: String
    /// Missing on servers before contracts/deploy.yaml 1.0 had rules in the answer.
    public let rules: DeployRulesInfo?
    private let effectiveExcludes: [String]?

    /// The excludes the server adds on top of the target's own (VCS, tooling, secrets), unless the target switched them off.
    public var defaultExcludes: [String] {
        let own = Set(rules?.excludes ?? [])
        return (effectiveExcludes ?? []).filter { !own.contains($0) }
    }

    public var protocolLabel: String { `protocol`.uppercased() }
    public var isProd: Bool { stage == "prod" }
    /// Todolino writes test targets and production only encrypted (SFTP or FTPS, ADR 0045).
    public var writable: Bool { stage == "test" || (isProd && `protocol` != "ftp") }
    /// `user@host:port/base/path`, as the web app shows it.
    /// `host/path`, as the deploy page of the web app names the connection.
    public var webAddress: String {
        let path = basePath.drop(while: { $0 == "/" })
        return path.isEmpty ? host : "\(host)/\(path)"
    }

    public var endpoint: String {
        let path = String(basePath.drop { $0 == "/" })
        return "\(username)@\(host):\(port)" + (path.isEmpty ? "" : "/\(path)")
    }
}

public struct DeployMapping: Codable, Equatable, Sendable {
    public let local: String
    public let remote: String
    public init(local: String, remote: String) { self.local = local; self.remote = remote }
}

/// Includes, excludes and path mappings of a target (card 2A06456E: the apps show and change the excludes).
public struct DeployRulesInfo: Codable, Equatable, Sendable {
    public var includes: [String]
    public var excludes: [String]
    public var mappings: [DeployMapping]
    public var defaultExcludes: Bool

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        includes = try c.decodeIfPresent([String].self, forKey: .includes) ?? []
        excludes = try c.decodeIfPresent([String].self, forKey: .excludes) ?? []
        mappings = try c.decodeIfPresent([DeployMapping].self, forKey: .mappings) ?? []
        defaultExcludes = try c.decodeIfPresent(Bool.self, forKey: .defaultExcludes) ?? true
    }

    /// One pattern per line, trimmed, empty lines and repeats dropped.
    public static func lines(_ text: String) -> [String] {
        var out: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let p = line.trimmingCharacters(in: .whitespaces)
            if !p.isEmpty, !out.contains(p) { out.append(p) }
        }
        return out
    }
}

/// Repositories and branches the compare of one target can choose from.
public struct DeployGitHubInfo: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let code: String?
    public let repositories: [String]
    public let repository: String?
    public let defaultBranch: String?
    public let branches: [String]
    /// There are more branches than listed.
    public let more: Bool

    public init(ok: Bool, code: String?, repositories: [String], repository: String?, defaultBranch: String?, branches: [String], more: Bool) {
        self.ok = ok; self.code = code; self.repositories = repositories; self.repository = repository
        self.defaultBranch = defaultBranch; self.branches = branches; self.more = more
    }

    private enum CodingKeys: String, CodingKey { case ok, code, repositories, repository, defaultBranch, branches, more }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = try c.decode(Bool.self, forKey: .ok)
        code = try c.decodeIfPresent(String.self, forKey: .code)
        repositories = try c.decodeIfPresent([String].self, forKey: .repositories) ?? []
        repository = try c.decodeIfPresent(String.self, forKey: .repository)
        defaultBranch = try c.decodeIfPresent(String.self, forKey: .defaultBranch)
        branches = try c.decodeIfPresent([String].self, forKey: .branches) ?? []
        more = try c.decodeIfPresent(Bool.self, forKey: .more) ?? false
    }
}

/// The repository state the server read from GitHub.
public struct DeploySource: Decodable, Equatable, Sendable {
    public let repository: String
    public let ref: String
    public let commit: String
    public let defaultBranch: String
    public let onDefaultBranch: Bool
    /// Date of the commit (contract 1.9.0), when GitHub sent one.
    public let committedAt: Date?

    public init(repository: String, ref: String, commit: String, defaultBranch: String, onDefaultBranch: Bool, committedAt: Date? = nil) {
        self.repository = repository; self.ref = ref; self.commit = commit; self.defaultBranch = defaultBranch; self.onDefaultBranch = onDefaultBranch
        self.committedAt = committedAt
    }

    public var shortCommit: String { String(commit.prefix(7)) }
    /// The state was chosen by commit id, not by branch name.
    public var isCommitChoice: Bool { commit.hasPrefix(ref.lowercased()) }
}

public enum DeployFileStatus: String, Sendable {
    case changed, new, serverOnly, unverified, same
}

public struct DeployCompareFile: Decodable, Equatable, Sendable {
    /// A status of a newer server counts as not checked.
    public var kind: DeployFileStatus { DeployFileStatus(rawValue: status) ?? .unverified }

    public let path: String
    public let serverPath: String
    public let status: String
    public let repoSize: Int?
    public let serverSize: Int?
    /// Contract 1.9.0: when the server tells it.
    public let serverModified: Date?
    /// Contract 1.9.0 (`secret_name`, `blocked_path`): never uploaded, shown or deleted.
    public let held: String?
    /// What an upload would meet on the server; "conflict": it was changed there after the repository's state.
    public let uploadState: String?
    public var isConflict: Bool { held == nil && uploadState == "conflict" }
}

public struct DeployCompareSummary: Decodable, Equatable, Sendable {
    public let same, new, changed, serverOnly, unverified: Int
}

public struct DeployCompareResult: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let code: String?
    public let summary: DeployCompareSummary?
    public let files: [DeployCompareFile]?
    public let source: DeploySource?
}

public enum DeployCompareChoice {
    /// A typed commit (or a branch that is not listed) wins over the chosen branch.
    public static func ref(branch: String, typed: String) -> String {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? branch : typed
    }
}

/// Why a compare did not happen, as a key of the app's string catalog.
public enum DeployProblem {
    private static let codes = [
        "deploy_github_not_configured", "deploy_github_config_invalid", "deploy_github_repository_not_allowed", "deploy_github_repository_required",
        "deploy_github_branch_missing", "deploy_github_commit_missing", "deploy_github_commit_foreign", "deploy_github_ref_invalid",
        "deploy_github_repository_too_large", "deploy_github_assignment_revoked", "deploy_github_installation_removed",
        "deploy_github_installation_suspended", "deploy_github_repository_removed", "deploy_github_repository_changed",
        "deploy_github_repository_access_lost", "deploy_github_auth_failed", "deploy_github_forbidden", "deploy_github_not_found",
        "deploy_github_unavailable", "deploy_github_failed", "deploy_host_key_unconfirmed", "deploy_host_key_mismatch", "deploy_auth_failed",
        "deploy_unreachable", "deploy_base_path_missing", "deploy_tls_untrusted", "deploy_transport_unavailable", "deploy_secret_unreadable",
        "deploy_target_blocked", "deploy_target_not_allowed", "deploy_planning_busy", "deploy_failed",
        // Card A6B8A6E0: a missing right on the server, not a failed login.
        "deploy_read_denied", "deploy_write_denied",
        // Card 2A06456E: a pattern or mapping the server refuses.
        "deploy_rules_invalid",
        // Card EABB035C: fetching as a pull request.
        "deploy_pull_nothing", "deploy_pull_invalid", "deploy_manifest_invalid", "deploy_branch_forbidden", "deploy_github_repository_public",
        "deploy_github_base_unknown", "deploy_github_branch_exists", "deploy_github_pr_failed",
        // Card EABB035C: choice, plan, run and diff.
        "deploy_selection_invalid", "deploy_diff_unavailable", "deploy_diff_too_large", "deploy_diff_secret",
        "deploy_stage_not_supported", "deploy_plan_decided", "deploy_plan_stale", "deploy_plan_blocked", "deploy_plan_expired", "deploy_plan_limit",
        "deploy_target_busy", "deploy_plan_content_missing", "deploy_verify_failed",
        // Card 682BB5C2: production only encrypted and with the person's confirmation.
        "deploy_prod_confirm_required", "deploy_prod_unencrypted",
    ]
    public static let textKeys = codes.map { "deploy.error.\($0)" }

    public static func textKey(code: String?) -> String {
        guard let code, codes.contains(code) else { return "deploy.error.generic" }
        return "deploy.error.\(code)"
    }

    public static func textKey(_ error: any Error) -> String {
        switch error as? APIError {
        // The server does not tell a missing object from a missing right.
        case .notFound, .forbidden: return "deploy.error.notFound"
        case .transport: return "deploy.error.offline"
        case .invalidInput(let reason), .conflict(let reason), .server(_, let reason): return textKey(code: reason)
        default: return "deploy.error.generic"
        }
    }
}

private struct DeployCompareBody: Encodable { let repository: String; let ref: String }
private struct DeployRulesBody: Encodable { let rules: DeployRulesInfo }

extension APIClient {
    /// Needs the right to read the project.
    public func deployTargets(projectID: UUID) async throws -> [DeployTargetInfo] {
        struct List: Decodable { let items: [DeployTargetInfo] }
        let list: List = try await send("GET", "v1/projects/\(projectID.uuidString)/deploy-targets")
        return list.items
    }

    /// Only the rules change (excludes replaced, all else as stored); without an endpoint field the server never asks for the
    /// secret again. Needs manage at the project.
    public func saveDeployExcludes(_ target: DeployTargetInfo, excludes: [String]) async throws -> DeployTargetInfo {
        guard var rules = target.rules else { throw APIError.invalidInput(reason: "deploy_rules_invalid") }
        rules.excludes = excludes
        return try await send("PATCH", "v1/deploy-targets/\(target.id.uuidString)", body: DeployRulesBody(rules: rules))
    }

    /// For the choice before a compare; the server asks GitHub, not the target. Needs the right to edit.
    public func deployGitHub(targetID: UUID, repository: String? = nil) async throws -> DeployGitHubInfo {
        try await send("GET", "v1/deploy-targets/\(targetID.uuidString)/github", query: repository.map { [URLQueryItem(name: "repository", value: $0)] } ?? [])
    }

    /// The server reads the repository state from GitHub and compares it with the target; read only, nothing is uploaded.
    public func compareDeployTarget(id: UUID, repository: String, ref: String) async throws -> DeployCompareResult {
        var request = try makeRequest("POST", "v1/deploy-targets/\(id.uuidString)/compare", query: [],
                                      body: DeployCompareBody(repository: repository, ref: ref), auth: true)
        // GitHub is read and the whole server listed before the answer comes.
        request.timeoutInterval = 180
        let (data, _) = try await performWithStatus(request)
        do { return try Self.decoder.decode(DeployCompareResult.self, from: data) }
        catch { throw APIError.decoding(String(describing: error)) }
    }
}
