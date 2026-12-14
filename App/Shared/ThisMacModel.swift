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
            if action != nil, answer.error != nil { errorKey = "thismac.actionFailed"; return false }
            return true
        } catch {
            guard !Task.isCancelled else { return false }
            menu = .unavailable(installation())
            return false
        }
    }
}
#endif
