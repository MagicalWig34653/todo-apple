import Foundation

// MARK: Compare of a deploy target against GitHub (contracts/deploy.yaml, backend ADR 0041/0042).

public struct DeployTargetInfo: Decodable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let name: String
    public let stage: String
    private let `protocol`: String
    public let host: String
    public let port: Int
    public let basePath: String
    public let username: String

    public var protocolLabel: String { "" }
    public var endpoint: String { "" }
}

public struct DeployGitHubInfo: Equatable, Sendable {
    public let ok: Bool
    public let code: String?
    public let repositories: [String]
    public let repository: String?
    public let defaultBranch: String?
    public let branches: [String]
    public let more: Bool
}

public struct DeploySource: Decodable, Equatable, Sendable {
    public let repository: String
    public let ref: String
    public let commit: String
    public let defaultBranch: String
    public let onDefaultBranch: Bool

    public init(repository: String, ref: String, commit: String, defaultBranch: String, onDefaultBranch: Bool) {
        self.repository = repository; self.ref = ref; self.commit = commit; self.defaultBranch = defaultBranch; self.onDefaultBranch = onDefaultBranch
    }

    public var shortCommit: String { "" }
    public var isCommitChoice: Bool { false }
}

public enum DeployFileStatus: String, CaseIterable, Sendable {
    case changed, new, serverOnly, unverified, same
}

public struct DeployCompareFile: Decodable, Equatable, Sendable {
    public let path: String
    public let serverPath: String
    public let status: String
    public let repoSize: Int?
    public let serverSize: Int?
}

public struct DeployCompareSummary: Decodable, Equatable, Sendable {
    public let same, new, changed, serverOnly, unverified: Int
}

public struct DeployFileGroup: Equatable, Sendable {
    public let status: DeployFileStatus
    public let files: [DeployCompareFile]
}

public struct DeployCompareResult: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let code: String?
    public let summary: DeployCompareSummary?
    public let files: [DeployCompareFile]?
    public let source: DeploySource?

    public func groups(onlyDifferences: Bool) -> [DeployFileGroup] { [] }
}

public enum DeployCompareChoice {
    public static func ref(branch: String, typed: String) -> String { "" }
}

public enum DeployProblem {
    public static let textKeys: [String] = []
    public static func textKey(code: String?) -> String { "" }
    public static func textKey(_ error: any Error) -> String { "" }
}

extension APIClient {
    public func deployTargets(projectID: UUID) async throws -> [DeployTargetInfo] { [] }
    public func deployGitHub(targetID: UUID, repository: String? = nil) async throws -> DeployGitHubInfo { throw APIError.invalidResponse }
    public func compareDeployTarget(id: UUID, repository: String, ref: String) async throws -> DeployCompareResult { throw APIError.invalidResponse }
}
