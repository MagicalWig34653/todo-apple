import Foundation
import TodoCore

/// No waiting and no jumping (card C5E985D4): screens show the remembered answer at once, and what the person has dealt
/// with stays gone, however old the next answer is.
/// What "Für dich" showed last, read before the first screen (its own models are only made with that screen).
struct ColdStart: Sendable {
    var forMe: ForMe?
    var feed: FeedPage?
    var choiceReviewIDs: Set<UUID> = []
    var roleAsks: [RoleAsk] = []
    /// Due dates, subtasks and lanes of the lists, filled before the first screen.
    var meta: TaskMeta?
}

extension AppModel {
    /// Answers only from what this account has already received; nil when nobody is signed in.
    var rememberedClient: APIClient? {
        #if DEBUG
        // Tests of what a screen shows before its first answer (loading, failure) switch the remembered answers off.
        if ProcessInfo.processInfo.environment["TODO_DEBUG_FIRST_LOAD"] != nil { return nil }
        #endif
        var copy = client?.remembered
        copy?.cache = cache  // also before the first screen, while the session is still opening
        return copy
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
        // A test signs in with a token: like a fresh installation, so no earlier run shows through. `TODO_DEBUG_KEEP_CACHE`
        // is the restart of an installed app: what the last run remembered stays.
        let environment = ProcessInfo.processInfo.environment
        if let directory, environment["TODO_DEBUG_TOKEN"] != nil, environment["TODO_DEBUG_KEEP_CACHE"] == nil {
            try? FileManager.default.removeItem(at: directory)
        }
        #endif
        cache = ResponseCache(directory: directory)
        settled = cache?.settled ?? []
    }

    // MARK: Dealt with

    func isSettled(_ id: UUID?) -> Bool { id.map { settled.contains($0.uuidString) } ?? false }

    /// Hides a question, a review or a request right away; the counters drop with it.
    func settle(_ id: UUID, as kind: CountedKind? = nil) {
        if let kind { capCount(kind, without: id) }
        settled.insert(id.uuidString)
        settledAt[id.uuidString] = Date()
        cache?.setSettled(settled)
    }

    /// The send failed, or a decision was taken back: it is shown again.
    func unsettle(_ id: UUID) {
        settled.remove(id.uuidString)
        countCaps = countCaps.filter { !$0.value.ids.contains(id) }
        cache?.setSettled(settled)
    }

    // MARK: Counters

    /// A summary still on its way (or asked for before the answer arrived) counts the item that was just dealt with.
    /// For `capWindow` the shown number is therefore at most "one less than at the tap"; `min` never subtracts twice.
    private func capCount(_ kind: CountedKind, without id: UUID) {
        guard let summary = commandSummary.map(shown) else { return }
        let now = kind == .question ? summary.openQuestions : summary.pendingReviews
        var ids = countCaps[kind]?.ids ?? []
        ids.insert(id)
        countCaps[kind] = CountCap(limit: max(0, now - 1), until: Date().addingTimeInterval(Self.capWindow), ids: ids)
    }

    static let capWindow: TimeInterval = 10

    /// The numbers to put on screen.
    func shown(_ summary: CommandSummary) -> CommandSummary {
        var result = summary
        if let cap = countCaps[.question], cap.until > Date() {
            result.openQuestions = min(result.openQuestions, cap.limit)
            result.concerningQuestions = result.concerningQuestions.map { min($0, cap.limit) }
        }
        if let cap = countCaps[.review], cap.until > Date() {
            result.pendingReviews = min(result.pendingReviews, cap.limit)
            result.concerningReviews = result.concerningReviews.map { min($0, cap.limit) }
        }
        return result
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
        async let forMe = try? old.forMe()
        async let feed = try? old.feed(limit: 30)
        async let reviews = try? old.reviews(state: .pending, limit: 200)
        async let roles = try? old.roleAsks()
        async let unread = try? old.chatUnread()
        async let center = try? old.commandCenter(Self.summaryOptions)
        async let teams = try? old.teams()
        async let invitations = try? old.teamInvitations()
        // Numbers at "Aufgaben" and the day meter need overdue cards and subtasks; read alongside the rest.
        let meta = TaskMeta()
        meta.overlay = outboxSnapshot
        async let numbers: Void = meta.refresh(self, from: old)
        let cold = await ColdStart(forMe: forMe, feed: feed, choiceReviewIDs: reviews?.choiceReviewIDs ?? [], roleAsks: roles ?? [])
        if generation == sessionGeneration { coldStart = cold }
        logStart("remembered: for you")
        let (today, upcoming, upNext) = await (t, u, n)
        guard generation == sessionGeneration else { return }
        if let today, let upcoming { self.today = today; self.upcoming = upcoming; self.upNext = upNext ?? []; agendaLoaded = true }
        logStart("remembered: agenda")
        await numbers
        logStart("remembered: numbers")
        guard generation == sessionGeneration else { return }
        coldStart.meta = meta
        #if os(iOS)
        let account = try? await old.phoneAccount()
        guard generation == sessionGeneration else { return }
        phone.show(account)
        logStart("remembered: phone")
        #endif
        if let unread = await unread, generation == sessionGeneration { chatUnread = unread }
        if let center = await center, generation == sessionGeneration {
            commandSummary = center.summary
            runningCards = center.lanes?.first { $0.lane == .running }?.cards ?? []
        }
        if let teams = await teams, let invitations = await invitations, generation == sessionGeneration {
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
            await prefetchSlots.acquire()
            defer { prefetchSlots.release() }
            guard !Task.isCancelled else { return }
            await fetchAhead(taskID, client)
        }
    }

    /// A card row on screen: what opening it shows is fetched before the tap.
    func prefetch(_ taskID: UUID) async {
        // Rows that are only scrolled past do not ask.
        guard !prefetched.contains(taskID), (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
        await prefetchSlots.acquire()
        defer { prefetchSlots.release() }
        // The open card reads itself: the row behind it (a tapped notification switches the list) must not read it twice.
        guard !Task.isCancelled, let client, !prefetched.contains(taskID), path.last?.id != taskID else { return }
        // Its own task: opening the card ends the row, not the fetch.
        await Task { await fetchAhead(taskID, client) }.value
    }

    /// Everything a card shows above its chat; the answers land in the account's cache. Never more than three requests at
    /// once: a connection over HTTP/1.1 has six, and the tap that follows must not wait behind this.
    func fetchAhead(_ taskID: UUID, _ client: APIClient) async {
        prefetched.insert(taskID)
        // What would move the card when it arrives late comes first.
        async let context = try? client.taskContext(taskID)
        async let attachments = try? client.attachments(taskID: taskID)
        async let planning = try? client.planning(taskID: taskID)
        _ = await (attachments, planning)
        if await context == nil { prefetched.remove(taskID); return }
        async let activity = try? client.activity(taskID: taskID, limit: 30)
        async let comments = try? client.comments(taskID: taskID, thread: .task)
        async let labels = try? client.labels(taskID: taskID)
        _ = await (activity, comments, labels)
        async let allLabels = try? client.labels()
        async let dependencies = try? client.dependencies(taskID: taskID)
        async let pipeline = try? client.taskPipelineIfAvailable(taskID: taskID)
        _ = await (allLabels, dependencies, pipeline)
    }
}

enum CountedKind: Hashable { case question, review }

struct CountCap {
    var limit: Int
    var until: Date
    var ids: Set<UUID>
}

/// At most `free` pieces of background work at once. By default the newest waiter goes first (it is what is on screen
/// now); `oldestFirst` keeps the order of asking, which for the rows of a list is top to bottom.
@MainActor
final class Slots {
    private var free: Int
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private let oldestFirst: Bool
    init(_ count: Int, oldestFirst: Bool = false) { free = count; self.oldestFirst = oldestFirst }

    func acquire() async {
        if free > 0 { free -= 1; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func release() {
        if waiting.isEmpty { free += 1; return }
        (oldestFirst ? waiting.removeFirst() : waiting.removeLast()).resume()
    }
}
