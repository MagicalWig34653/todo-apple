#if os(macOS)
import Foundation
import TodoCore

/// State of „Dieser Mac“: jobs and devices from the server, everything about this Mac from the menu bar app.
@MainActor @Observable
final class ThisMacModel {
    enum Menu: Equatable {
        case loading, ready
        case unavailable(WatchdogInstallation)
    }
    typealias Exchange = (ThisMacAction?) async throws -> ThisMacSnapshot

    let agents: AgentsModel
    private(set) var menu = Menu.loading
    /// Last answer of the menu bar; kept while it does not answer.
    private(set) var snapshot: ThisMacSnapshot?
    private(set) var cancelRequested: Set<UUID> = []
    /// Cancel requests that neither Todolino nor the menu bar received; the agent keeps running.
    private(set) var cancelUnreached: Set<UUID> = []
    /// Planned start of queued cards, by task.
    var planned: [UUID: Date] = [:]
    private(set) var busy = false
    var errorKey: String?
    /// The menu bar's own words for a failed action.
    var errorDetail: String?
    /// Last folder approved from this page (success note).
    private(set) var added: Added?
    private var setupStarted = false
    struct Added: Equatable { let folder: String; let projectID: UUID }
    private let exchange: Exchange
    private let installation: @MainActor () -> WatchdogInstallation

    init(agents: AgentsModel? = nil,
         installation: @escaping @MainActor () -> WatchdogInstallation = { WatchdogInstallation.locate() },
         exchange: @escaping Exchange = { try await WatchdogConnection.send($0) },
         snapshot: ThisMacSnapshot? = nil) {
        self.agents = agents ?? AgentsModel()
        self.installation = installation
        self.exchange = exchange
        self.snapshot = snapshot
        if snapshot != nil { menu = .ready }
    }

    var offline: Bool { agents.offline }
    var status: ThisMacStatus { ThisMacStatus(snapshot: snapshot, offline: offline) }
    var device: RunnerDevice? { agents.devices.first { $0.id == snapshot?.runner?.deviceID } }
    var board: ThisMacBoard {
        ThisMacBoard(jobs: agents.jobs, snapshot: snapshot,
                     deviceBindings: device.map { Set($0.bindings.map(\.id)) },
                     cancelRequested: cancelRequested, offline: offline, planned: planned)
    }

    /// First start, until the first folder is approved.
    var showsSetup: Bool {
        snapshot?.runner?.paired == false || (setupStarted && (snapshot?.bindings ?? []).isEmpty)
    }

    func load(_ app: AppModel) async {
        async let server: Void = agents.load(app)
        await loadMac()
        await server
        guard let client = app.client, !offline else { return }
        for job in agents.jobs.map(\.job) where job.state == "queued" {
            if let card = try? await client.planning(taskID: job.taskID) { planned[job.taskID] = card.planning.plannedAt }
        }
    }

    func loadMac() async { await talk(nil) }

    /// False when the menu bar did not answer or reported that the action failed.
    @discardableResult
    func perform(_ action: ThisMacAction) async -> Bool {
        busy = true
        defer { busy = false }
        return await talk(action)
    }

    /// The server stops the job; a run on this Mac is ended right away through the menu bar (also without network).
    func cancel(_ row: ThisMacBoard.Row, stop: (UUID) async throws -> Void) async {
        cancelRequested.insert(row.id)
        cancelUnreached.remove(row.id)
        var stopped = false
        if ["queued", "claimed", "running", "waiting_for_answer"].contains(row.state) {
            do { try await stop(row.id); stopped = true }
            catch APIError.transport {}
            catch { errorKey = AppModel.key(for: error) }
        }
        var ended = false
        if let run = row.runID { ended = await perform(.cancel(run)) }
        // Neither the server nor this Mac could be asked: nothing is pending, and the page says so.
        if !stopped && !ended {
            cancelRequested.remove(row.id)
            cancelUnreached.insert(row.id)
        }
    }

    // MARK: Setup without Terminal

    /// „Mac koppeln“: a one-time code from the server goes straight to the menu bar; nobody types it.
    @discardableResult
    func pair(server: String, name: String, issue: (String) async throws -> RunnerPairing,
              discard: (UUID) async throws -> Void) async -> Bool {
        busy = true
        defer { busy = false }
        let pairing: RunnerPairing
        do { pairing = try await issue(name) } catch { fail(error); return false }
        if await talk(.pair(server: server, code: pairing.code)) { setupStarted = true; return true }
        // The device stays if this Mac did pair and only the autostart failed.
        if snapshot?.runner?.deviceID != pairing.deviceID { try? await discard(pairing.deviceID) }
        return false
    }

    /// Approves the chosen folder on this Mac, then connects it to the project on the server.
    @discardableResult
    func addFolder(_ path: String, projectID: UUID, command: [String],
                   bind: (_ project: UUID, _ device: UUID, _ key: UUID, _ label: String) async throws -> Void) async -> Bool {
        guard let device = snapshot?.runner?.deviceID, await perform(.approve(path)),
              let key = snapshot?.approved?.repositoryKey else { return false }
        let label = URL(fileURLWithPath: path).lastPathComponent
        let used = isUsed(key.uuidString.lowercased())
        do { try await bind(projectID, device, key, label) } catch {
            fail(error)
            if !used { await perform(.revoke(key.uuidString.lowercased())) }
            return false
        }
        if !command.isEmpty { await perform(.validation(key.uuidString.lowercased(), command)) }
        setupStarted = false
        added = Added(folder: label, projectID: projectID)
        return true
    }

    @discardableResult
    func setCommand(_ folder: ThisMacSnapshot.Folder, _ argv: [String]) async -> Bool {
        guard let key = folder.repositoryKey else { return false }
        return await perform(.validation(key, argv))
    }

    /// „Freigabe entfernen“: the server first; this Mac keeps the folder while another project uses it.
    @discardableResult
    func removeFolder(_ folder: ThisMacSnapshot.Folder, revoke: (UUID) async throws -> Void) async -> Bool {
        do { try await revoke(folder.id) }
        catch APIError.notFound {}
        catch { fail(error); return false }
        added = nil
        if let key = folder.repositoryKey, !isUsed(key, except: folder.id) { await perform(.revoke(key)) }
        else { await loadMac() }
        return true
    }

    @discardableResult
    func unpair(revoke: (UUID) async throws -> Void) async -> Bool {
        if let id = snapshot?.runner?.deviceID {
            do { try await revoke(id) }
            catch APIError.notFound {}
            catch { fail(error); return false }
        }
        setupStarted = false
        added = nil
        return await perform(.unpair)
    }

    private func isUsed(_ key: String, except: UUID? = nil) -> Bool {
        (snapshot?.bindings ?? []).contains { $0.id != except && $0.repositoryKey == key }
    }

    private func fail(_ error: Error) {
        errorDetail = nil
        errorKey = AppModel.key(for: error)
    }

    func openMenuBar(_ url: URL) async {
        try? await WatchdogInstallation.open(url)
        let deadline = ContinuousClock().now + .seconds(4)
        repeat {
            await loadMac()
            if menu == .ready { return }
            try? await Task.sleep(for: .milliseconds(200))
        } while !Task.isCancelled && ContinuousClock().now < deadline
    }

    @discardableResult
    private func talk(_ action: ThisMacAction?) async -> Bool {
        do {
            let answer = try await exchange(action)
            guard !Task.isCancelled else { return false }
            snapshot = answer
            menu = .ready
            if action != nil, let error = answer.error { errorDetail = error; errorKey = "thismac.actionFailed"; return false }
            return true
        } catch {
            guard !Task.isCancelled else { return false }
            menu = .unavailable(installation())
            return false
        }
    }
}
#endif
