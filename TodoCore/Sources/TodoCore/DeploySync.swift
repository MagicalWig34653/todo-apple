import Foundation

// MARK: Upload and sync view of a deploy target (card EABB035C, contracts/deploy.yaml 1.9.0).

/// What happens to one file of the compare.
public enum DeployFileAction: String, Sendable, CaseIterable {
    case upload, fetch, delete, skip
}

extension DeployCompareFile {
    public var name: String { serverPath.split(separator: "/").last.map(String.init) ?? serverPath }
    /// How a fetch names the file: the repository path, else the server path (a file only on the server may have none).
    public var fetchPath: String { path.isEmpty ? serverPath : path }

    /// The choice that counts: the one made when this file offers it, else the default.
    public func action(in chosen: [String: DeployFileAction]) -> DeployFileAction {
        chosen[serverPath].flatMap { actions.contains($0) ? $0 : nil } ?? defaultAction
    }

    /// The choices of this file; an equal or held file has none.
    public var actions: [DeployFileAction] {
        guard held == nil else { return [] }
        return switch kind {
        case .new: [.upload, .skip]
        case .changed: [.upload, .fetch, .skip]
        case .unverified: [.skip, .upload]
        case .serverOnly: [.skip, .delete, .fetch]
        case .same: []
        }
    }

    /// New and changed files are uploaded; a delete is never chosen for the person, nor the overwrite of a conflict.
    public var defaultAction: DeployFileAction {
        held == nil && !isConflict && (kind == .new || kind == .changed) ? .upload : .skip
    }
}

/// The chosen files as the server takes them: `only` uploads, `deletes` removes files that are only on the server, `fetch`
/// brings server files into the repository as a pull request.
public struct DeploySelection: Equatable, Sendable {
    public let only: [String]
    public let deletes: [String]
    public let fetch: [String]

    public init(only: [String], deletes: [String], fetch: [String] = []) { self.only = only; self.deletes = deletes; self.fetch = fetch }

    /// `chosen` by server path; files without a choice keep their default, choices a file does not offer are ignored.
    public init(files: [DeployCompareFile], chosen: [String: DeployFileAction]) {
        var only: [String] = [], deletes: [String] = [], fetch: [String] = []
        for file in files {
            switch file.action(in: chosen) {
            case .upload: only.append(file.serverPath)
            case .delete: deletes.append(file.serverPath)
            case .fetch: fetch.append(file.fetchPath)
            case .skip: break
            }
        }
        self.only = only.sorted()
        self.deletes = deletes.sorted()
        self.fetch = fetch.sorted()
    }

    /// Something to plan on the server.
    public var changesServer: Bool { !only.isEmpty || !deletes.isEmpty }
    /// Nothing chosen at all (the server refuses an empty plan, deploy_selection_invalid).
    public var isEmpty: Bool { !changesServer && fetch.isEmpty }
}

/// A requested, unexpired plan this account may decide (deploy.yaml 1.23.0, `summary.waitingDeploys` of the command center).
public struct WaitingDeploy: Codable, Sendable, Equatable, Identifiable {
    public struct Card: Codable, Sendable, Equatable {
        public let taskID: UUID
        public let title: String
    }

    public let planID: UUID
    public let targetName: String
    public let stage: String
    public let kind: String
    public let projectID: UUID
    public let projectName: String
    public let upload: Int
    public let delete: Int
    public let expiresAt: Date
    public let requestedAt: Date?
    public let note: String?
    public let cards: [Card]
    /// Only the full plan can decide: the server changed or is unclear.
    public let blocked: Bool?
    public let ref: String?
    /// `ref` is only the requester's claim, not read from GitHub.
    public let refClaimed: Bool?
    public let commitTitle: String?

    public var id: UUID { planID }
    public var isProd: Bool { stage == "prod" }
    public var isRollback: Bool { kind == "rollback" }
    /// Tag or branch (a full commit hash shortened) and the commit title; nil when the plan names neither.
    public var stand: String? {
        let name = ref.map { $0.count == 40 && $0.allSatisfy(\.isHexDigit) ? String($0.prefix(8)) : $0 }
        let text = [name, commitTitle].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }
}

public struct DeployPlanSummary: Decodable, Equatable, Sendable {
    public let upload, delete, unchanged, serverOnly, blocked, skipped: Int

    private enum CodingKeys: String, CodingKey { case upload, delete, unchanged, serverOnly, blocked, skipped }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func n(_ key: CodingKeys) throws -> Int { try c.decodeIfPresent(Int.self, forKey: key) ?? 0 }
        upload = try n(.upload); delete = try n(.delete); unchanged = try n(.unchanged)
        serverOnly = try n(.serverOnly); blocked = try n(.blocked); skipped = try n(.skipped)
    }
}

public enum DeployPlanReason: String, Sendable {
    case new, changed, older, drift, restore, remove
}

public struct DeployPlanFile: Decodable, Equatable, Sendable {
    public let path: String
    public let serverPath: String
    public let action: String
    private let rawReason: String
    public let oldSize: Int?
    public let newSize: Int?

    /// An unknown reason of a newer server reads as a plain change.
    public var reason: DeployPlanReason { DeployPlanReason(rawValue: rawReason) ?? .changed }
    public var isDelete: Bool { action == "delete" }

    private enum CodingKeys: String, CodingKey { case path, serverPath, action, rawReason = "reason", oldSize, newSize }
}

public enum DeployBlockReason: String, Sendable {
    case unknownServerState = "unknown_server_state", serverNewer = "server_newer", serverChanged = "server_changed"
    case serverDeleted = "server_deleted", symlink, unverified
}

public struct DeployPlanBlocker: Decodable, Equatable, Sendable {
    public let path: String
    public let serverPath: String
    private let reason: String
    public let overridable: Bool
    public let serverModified: Date?

    /// An unknown reason of a newer server is treated as not checked.
    public var kind: DeployBlockReason { DeployBlockReason(rawValue: reason) ?? .unverified }
}

/// How a blocked plan can still be uploaded.
public enum DeployOverride: Equatable, Sendable {
    /// Not blocked.
    case none
    /// Every block only says the server has a state Todolino did not write (often the person's own old upload).
    case ownOldState
    /// Some block says the server was changed since Todolino wrote it.
    case serverChanges
    /// At least one block cannot be overridden.
    case impossible
}

public struct DeployPlan: Decodable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let targetID: UUID
    public let targetName: String
    /// Missing on servers before contracts/deploy.yaml 1.10.0, which wrote test targets only.
    public let stage: String?
    public let kind: String
    public let state: String
    public let ref: String?
    public let source: DeploySource?
    /// Cards of the plan; a refusal's reason is written there.
    public let taskIDs: [UUID]?
    public let summary: DeployPlanSummary
    public let files: [DeployPlanFile]
    public let blockers: [DeployPlanBlocker]
    public let blocked: Bool
    public let overridable: Bool
    public let overrideDrift: Bool
    public let written: [String]
    public let code: String?
    public let failedStep: String?
    public let failedFolder: String?
    /// The history of a target: when, and by whom it was made, asked for and decided.
    public let createdAt: Date?
    public let createdBy: String?
    public let requestedBy: String?
    public let decidedBy: String?

    public var override: DeployOverride {
        guard blocked else { return .none }
        guard overridable else { return .impossible }
        let first: Set<DeployBlockReason> = [.serverNewer, .unknownServerState]
        return blockers.allSatisfy { first.contains($0.kind) } ? .ownOldState : .serverChanges
    }

    /// Production: the approval needs the person's explicit confirmation (ADR 0045).
    public var isProd: Bool { stage == "prod" }

    /// The confirm button names the effect, as the web app does.
    public var prodConfirmKey: String {
        if kind == "rollback" { return "deploy.plan.confirmRollback" }
        if summary.delete == 0 { return "deploy.plan.confirmUpload" }
        return summary.upload == 0 ? "deploy.plan.confirmDelete" : "deploy.plan.confirmBoth"
    }

    /// The run is over (or will never come): nothing more to request or approve.
    public var isFinished: Bool { !["planned", "requested", "running"].contains(state) }
}

public struct DeployPlanResult: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let code: String?
    public let missing: [String]?
    public let plan: DeployPlan?
}

public enum DeployLineEnding: String, Sendable {
    case lf, crlf, mixed, none
}

/// One file of the repository against the server, as text (nil when missing on that side or binary).
public struct DeployDiff: Decodable, Equatable, Sendable {
    public let ok: Bool
    public let code: String?
    public let path: String?
    public let serverPath: String?
    public let repoText: String?
    public let serverText: String?
    public let repoEol: DeployLineEnding?
    public let serverEol: DeployLineEnding?
    public let binary: Bool

    private enum CodingKeys: String, CodingKey { case ok, code, path, serverPath, repoText, serverText, repoEol, serverEol, binary }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = try c.decode(Bool.self, forKey: .ok)
        code = try c.decodeIfPresent(String.self, forKey: .code)
        path = try c.decodeIfPresent(String.self, forKey: .path)
        serverPath = try c.decodeIfPresent(String.self, forKey: .serverPath)
        repoText = try c.decodeIfPresent(String.self, forKey: .repoText)
        serverText = try c.decodeIfPresent(String.self, forKey: .serverText)
        repoEol = try c.decodeIfPresent(String.self, forKey: .repoEol).flatMap(DeployLineEnding.init(rawValue:))
        serverEol = try c.decodeIfPresent(String.self, forKey: .serverEol).flatMap(DeployLineEnding.init(rawValue:))
        binary = try c.decodeIfPresent(Bool.self, forKey: .binary) ?? false
    }
}

/// Both sides line by line, aligned; line endings do not count (they are named separately).
public struct DeployLineDiff: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let id: Int
        public let repo: String?
        public let server: String?
        public let changed: Bool
    }

    public let rows: [Row]
    /// Index of the first row of each run of changed rows.
    public let differences: [Int]

    public init(repo: String?, server: String?) {
        let left = Self.lines(repo), right = Self.lines(server)
        let diff = right.difference(from: left)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in diff {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var pairs: [(String?, String?, Bool)] = []
        var i = 0, j = 0
        while i < left.count || j < right.count {
            let gone = i < left.count && removed.contains(i), added = j < right.count && inserted.contains(j)
            if gone && added { pairs.append((left[i], right[j], true)); i += 1; j += 1 }
            else if gone { pairs.append((left[i], nil, true)); i += 1 }
            else if added { pairs.append((nil, right[j], true)); j += 1 }
            else { pairs.append((left[i], right[j], false)); i += 1; j += 1 }
        }
        let rows = pairs.enumerated().map { Row(id: $0.offset, repo: $0.element.0, server: $0.element.1, changed: $0.element.2) }
        self.rows = rows
        differences = rows.indices.filter { rows[$0].changed && ($0 == 0 || !rows[$0 - 1].changed) }
    }

    /// The next difference after a row, from the start again after the last one.
    public func next(after row: Int?) -> Int? {
        guard let row else { return differences.first }
        return differences.first { $0 > row } ?? differences.first
    }

    private static func lines(_ text: String?) -> [String] {
        guard let text, !text.isEmpty else { return [] }
        // "\r\n" is one character and a newline, so both endings split alike.
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        if text.last?.isNewline == true { lines.removeLast() }
        return lines
    }
}

private struct DeployPlanBody: Encodable {
    let repository: String?
    let ref: String?
    let only: [String]?
    let deletes: [String]?
}

private struct DeployDiffBody: Encodable {
    let serverPath: String
    let repository: String?
    let ref: String?
}

private struct DeployRejectBody: Encodable {
    /// Written as a comment on the plan's cards; nil is left out.
    let reason: String?
}

private struct DeployApproveBody: Encodable {
    let overrideDrift: Bool
    /// Sent only for production; nil is left out.
    let confirmProd: Bool?
}
private struct DeployPullBody: Encodable { let paths: [String]; let repository: String? }

/// Answer of the pull request for fetched files.
public struct DeployPullRequestResult: Decodable, Equatable, Sendable {
    public struct Link: Decodable, Equatable, Sendable {
        public let number: Int
        public let url: URL
    }

    public let ok: Bool
    public let code: String?
    public let pullRequest: Link?
    /// Repository paths that did not fit into this pull request.
    public let remaining: [String]?
    public let remainingTotal: Int?
    /// Files the server held back (secrets, excluded, too large).
    public let findingsTotal: Int?
}

/// What "Ausgewählte synchronisieren" did.
public struct DeploySyncOutcome: Equatable, Sendable {
    public var pullRequest: DeployPullRequestResult?
    /// Server paths that are in the pull request; the view sets them to skip.
    public var fetched: [String] = []
    public var plan: DeployPlan?
    public var errorKey: String?
}

extension APIClient {
    /// One file from GitHub against the server, read only. Needs the right to edit.
    public func deployDiff(targetID: UUID, serverPath: String, repository: String?, ref: String?) async throws -> DeployDiff {
        try await slowPost("v1/deploy-targets/\(targetID.uuidString)/diff",
                           body: DeployDiffBody(serverPath: serverPath, repository: repository, ref: ref), timeout: 120)
    }

    /// Plans an upload from GitHub; without a selection everything that differs (the target's button), with one only the chosen
    /// files. Writes nothing on the server. Needs the right to edit.
    public func planDeploy(targetID: UUID, repository: String?, ref: String?, selection: DeploySelection?) async throws -> DeployPlanResult {
        try await slowPost("v1/deploy-targets/\(targetID.uuidString)/plans",
                           body: DeployPlanBody(repository: repository, ref: ref, only: selection?.only,
                                                deletes: selection.flatMap { $0.deletes.isEmpty ? nil : $0.deletes }), timeout: 180)
    }

    /// Server files as one pull request on GitHub; nothing changes on the server. Needs the right to edit.
    public func openDeployPullRequest(targetID: UUID, paths: [String], repository: String?) async throws -> DeployPullRequestResult {
        try await slowPost("v1/deploy-targets/\(targetID.uuidString)/pull-request", body: DeployPullBody(paths: paths, repository: repository), timeout: 180)
    }

    /// Fetched files first (a pull request), then one plan for uploads and deletions. A refused pull request plans nothing.
    public func syncDeploy(targetID: UUID, repository: String?, ref: String?, files: [DeployCompareFile],
                           chosen: [String: DeployFileAction]) async -> DeploySyncOutcome {
        let selection = DeploySelection(files: files, chosen: chosen)
        var outcome = DeploySyncOutcome()
        do {
            if !selection.fetch.isEmpty {
                let answer = try await openDeployPullRequest(targetID: targetID, paths: selection.fetch, repository: repository)
                guard answer.ok else {
                    outcome.errorKey = DeployProblem.textKey(code: answer.code)
                    return outcome
                }
                outcome.pullRequest = answer
                let left = Set(answer.remaining ?? [])
                outcome.fetched = files.filter { $0.action(in: chosen) == .fetch && !left.contains($0.fetchPath) }.map(\.serverPath)
            }
            if selection.changesServer {
                let answer = try await planDeploy(targetID: targetID, repository: repository, ref: ref, selection: selection)
                if answer.ok, let plan = answer.plan { outcome.plan = plan }
                else { outcome.errorKey = DeployProblem.textKey(code: answer.code) }
            }
        } catch is CancellationError {
        } catch { outcome.errorKey = DeployProblem.textKey(error) }
        return outcome
    }

    /// Asks for approval. Needs the right to edit.
    public func requestDeployPlan(id: UUID) async throws -> DeployPlan {
        try await send("POST", "v1/deploy-plans/\(id.uuidString)/request")
    }

    /// Declines a waiting plan; nothing is written. Needs the right to edit.
    public func rejectDeployPlan(id: UUID, reason: String) async throws -> DeployPlan {
        let text = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await send("POST", "v1/deploy-plans/\(id.uuidString)/reject",
                              body: DeployRejectBody(reason: text.isEmpty ? nil : String(text.prefix(2000))))
    }

    /// Approves and runs; the answer comes after the run. Needs edit; a prod plan needs `confirmProd` every time.
    public func approveDeployPlan(id: UUID, overrideDrift: Bool, confirmProd: Bool = false) async throws -> DeployPlan {
        try await slowPost("v1/deploy-plans/\(id.uuidString)/approve",
                           body: DeployApproveBody(overrideDrift: overrideDrift, confirmProd: confirmProd ? true : nil), timeout: 600)
    }

    /// The plans of a target, newest first (history and waiting approvals).
    public func deployPlans(targetID: UUID) async throws -> [DeployPlan] {
        struct List: Decodable { let items: [DeployPlan] }
        let list: List = try await send("GET", "v1/deploy-targets/\(targetID.uuidString)/plans")
        return list.items
    }

    public func deployPlan(id: UUID) async throws -> DeployPlan {
        try await send("GET", "v1/deploy-plans/\(id.uuidString)")
    }

    /// Reads a running plan until the run is over. For a lost answer: the server writes on. A failed read is retried.
    public func finishedDeployPlan(id: UUID, every: Duration = .seconds(3)) async throws -> DeployPlan {
        while true {
            try await Task.sleep(for: every)
            do {
                let plan = try await deployPlan(id: id)
                if plan.state != "running" { return plan }
            } catch is CancellationError { throw CancellationError() }
            catch { continue }
        }
    }

    private func slowPost<T: Decodable>(_ path: String, body: any Encodable, timeout: TimeInterval) async throws -> T {
        var request = try makeRequest("POST", path, query: [], body: body, auth: true)
        request.timeoutInterval = timeout
        let (data, _) = try await performWithStatus(request)
        do { return try Self.decoder.decode(T.self, from: data) }
        catch { throw APIError.decoding(String(describing: error)) }
    }
}
