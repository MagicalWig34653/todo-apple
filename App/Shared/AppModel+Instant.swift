import Foundation
import TodoCore

/// No waiting and no jumping (card C5E985D4): screens show the remembered answer at once, and what the person has dealt
/// with stays gone, however old the next answer is.
extension AppModel {
    /// Answers only from what this account has already received; nil when nobody is signed in.
    var rememberedClient: APIClient? {
        #if DEBUG
        // Tests of what a screen shows before its first answer (loading, failure) switch the remembered answers off.
        if ProcessInfo.processInfo.environment["TODO_DEBUG_FIRST_LOAD"] != nil { return nil }
        #endif
        return client?.remembered
    }

    /// Cache of one server and account, next to its sync database.
    static func cacheDirectory(server: String, user: UUID) -> URL? {
        guard let dir = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Todo", isDirectory: true)
        else { return nil }
        return dir.appendingPathComponent("cache-\(fileSafe(server))-\(user.uuidString)", isDirectory: true)
    }

    static func fileSafe(_ server: String) -> String {
        String(server.unicodeScalars.map { $0.properties.isAlphabetic || $0.properties.numericType != nil ? Character($0) : "_" })
    }

    /// Opened with the session; a second start of the same session keeps the one in use.
    func openCache(for user: User) {
        let directory = Self.cacheDirectory(server: serverURL, user: user.id)
        #if DEBUG
        // A test signs in with a token: like a fresh installation, so no earlier run shows through.
        if let directory, ProcessInfo.processInfo.environment["TODO_DEBUG_TOKEN"] != nil { try? FileManager.default.removeItem(at: directory) }
        #endif
        cache = ResponseCache(directory: directory)
        settled = cache?.settled ?? []
    }

    // MARK: Dealt with

    func isSettled(_ id: UUID?) -> Bool { id.map { settled.contains($0.uuidString) } ?? false }

    /// Hides a question, a review or a request right away.
    func settle(_ id: UUID) {
        settled.insert(id.uuidString)
        settledAt[id.uuidString] = Date()
        cache?.setSettled(settled)
    }

    /// The send failed, or a decision was taken back: it is shown again.
    func unsettle(_ id: UUID) {
        settled.remove(id.uuidString)
        cache?.setSettled(settled)
    }

    /// A list asked for well after the send that still has the item open means it is open on the server (decision taken back
    /// on another device, or the app ended before the answer got out): it is shown again. Within `sendWindow` the request may
    /// simply have overtaken the send.
    func reconcile(open ids: [UUID?], requestedAt: Date) {
        let sendWindow: TimeInterval = 90
        for case let id? in ids where isSettled(id) {
            if requestedAt > (settledAt[id.uuidString] ?? .distantPast).addingTimeInterval(sendWindow) { unsettle(id) }
        }
    }

    // MARK: Cold start

    /// The lists and numbers of the last run, before the first answer of this one.
    func showRemembered() async {
        guard let old = rememberedClient else { return }
        let generation = sessionGeneration
        async let t = try? old.today()
        async let u = try? old.upcoming()
        async let n = try? old.upNext()
        let (today, upcoming, upNext) = await (t, u, n)
        guard generation == sessionGeneration else { return }
        if let today, let upcoming { self.today = today; self.upcoming = upcoming; self.upNext = upNext ?? []; agendaLoaded = true }
        if let unread = try? await old.chatUnread(), generation == sessionGeneration { chatUnread = unread }
        if let center = try? await old.commandCenter(Self.summaryOptions), generation == sessionGeneration {
            commandSummary = center.summary
            runningCards = center.lanes?.first { $0.lane == .running }?.cards ?? []
        }
        if let teams = try? await old.teams(), let invitations = try? await old.teamInvitations(), generation == sessionGeneration {
            self.teams = teams; teamInvitations = invitations
        }
    }

    /// A card ticked off here must not show open again (or jump back) while the date lists are older than that change.
    func overlayAgenda() {
        let local = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func overlay(_ list: [PlanningTask]) -> [PlanningTask] {
            list.map { entry in
                guard let mine = local[entry.id], mine != entry.task, mine.version >= entry.task.version else { return entry }
                return PlanningTask(task: mine, position: entry.position, planning: entry.planning)
            }
        }
        let next = (overlay(today), overlay(upcoming), overlay(upNext))
        if next.0 != today { today = next.0 }
        if next.1 != upcoming { upcoming = next.1 }
        if next.2 != upNext { upNext = next.2 }
    }

    static var summaryOptions: CommandCenterOptions {
        var options = CommandCenterOptions(view: .kanban)
        options.laneLimit = 3; options.updatesLimit = 0
        return options
    }

    // MARK: Ahead of the tap

    /// Fetches the neighbouring screens and the cards that wait for this person, so their first tap already has content.
    func preload() async {
        guard let client else { return }
        let generation = sessionGeneration
        async let forMe = try? client.forMe()
        async let feed = try? client.feed(limit: 30)
        async let now = try? client.fetchOverviewNow()
        async let questions = try? client.questions(state: .open, limit: 200)
        async let center = try? client.commandCenter(CommandCenterModel.options(projectID: nil, mode: CommandCenterModel.storedMode, sort: .attention))
        let waiting = await forMe
        _ = await (feed, now)
        let options = CommandCenterModel.options(projectID: nil, mode: CommandCenterModel.storedMode, sort: .attention)
        let (overview, open) = await (center, questions)
        if let overview, let open, generation == sessionGeneration, commandSnapshots[options] == nil {
            commandSnapshots[options] = .init(center: overview, questions: open)
        }
        let cards = (waiting?.questions.map(\.taskID) ?? []) + (waiting?.reviews.map(\.taskID) ?? [])
        for taskID in cards.prefix(8) {
            guard !Task.isCancelled else { return }
            async let context = try? client.taskContext(taskID)
            async let comments = try? client.comments(taskID: taskID, thread: .task)
            async let attachments = try? client.attachments(taskID: taskID)
            async let activity = try? client.activity(taskID: taskID, limit: 30)
            async let planning = try? client.planning(taskID: taskID)
            async let labels = try? client.labels(taskID: taskID)
            _ = await (context, comments, attachments, activity, planning, labels)
        }
    }
}
