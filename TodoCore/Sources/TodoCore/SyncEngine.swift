import Foundation

// MARK: Sync engine (ADR 0009, contracts/sync.yaml)
//
// Reads come from the local store; writes are applied optimistically on top of the confirmed state and queued as
// idempotent mutations. `sync()` first sends the queue (strictly in order, a retry reuses the mutationID), then
// pulls the feed from the stored cursor. The user-visible state is `confirmed + pending queue`.

public struct SyncSnapshot: Sendable, Equatable {
    /// In the viewer's order: own sibling position first, then creation time and name.
    public var projects: [Project]
    public var tasks: [TodoTask]
    /// Board columns of all projects, ordered by project and position.
    public var columns: [ProjectColumn]
    /// Mutations that are still waiting to be sent.
    public var pending: Int
    /// Queue entries stopped by a 409 `version_conflict`; resolve with `SyncEngine.resolveConflict`.
    public var conflicts: [QueuedMutation]
    /// Queue entries the server refused for good; remove with `SyncEngine.dismiss`.
    public var rejected: [QueuedMutation]
    public var cursor: String
    /// Planning of the tasks as last confirmed by the server (feed or mutation answers), without queued edits.
    public var planning: [UUID: PlanningData] = [:]
    /// Labels as last confirmed by the server (with task membership), without queued edits.
    public var labels: [SyncLabel] = []
    /// Queued planning and label edits (`pending` is 0 here: they are counted in `SyncSnapshot.pending`).
    public var metaOverlay = OutboxSnapshot()
}

/// Whether the server understands the planning/label sync of contract 1.4.0 (ADR 0020). Not persisted: it is probed
/// again in every session by the feed (`planning` on task upserts) or by the first such mutation.
public enum PlanningSyncSupport: Sendable, Equatable { case unknown, supported, unsupported }

/// Reason of queue entries that an older server refused as unknown mutation type. The app moves them to the REST outbox.
public let unsupportedByServerReason = "unsupported_by_server"

public struct SyncReport: Sendable, Equatable {
    /// Mutations the server accepted in this run.
    public var pushed = 0
    /// Feed changes applied in this run.
    public var pulled = 0
    /// The feed answered `cursor_ahead`/`invalid_cursor`/410 `cursor_expired`; local entities were replaced from `c0`.
    public var fullResync = false
    /// The server could not be reached (transport failure or 5xx). Local state stays usable.
    public var offline = false
    /// Another `sync()` was already running; it will run once more.
    public var skipped = false
    public var conflicts = 0
    public var rejected = 0
    /// The server does not know the 1.4.0 mutation types: planning/label edits stay in the queue as rejected
    /// entries with `unsupportedByServerReason` until the app moved them to the REST outbox and dismissed them.
    public var legacyFallback = false
}

public enum SyncEngineError: Error, Equatable, Sendable {
    /// The entity is neither confirmed nor created by a pending mutation.
    case unknownEntity(UUID)
    case store(String)
}

public actor SyncEngine {
    private let client: APIClient
    private let store: any SyncStore
    private var state: SyncState
    private var invalidated = false
    private var syncing = false
    private var rerun = false
    /// Mutation currently on the wire (never merged away by newer edits).
    private var inFlight: UUID?
    /// Probed per session, see `PlanningSyncSupport`.
    public private(set) var planningSyncSupport: PlanningSyncSupport = .unknown
    private let pageSize: Int
    /// When the last full resync from `c0` completed (cursor lost/ahead/expired). UI hint only; not persisted.
    /// Observe by polling after `sync()` or via `fullResyncEvents()`.
    public private(set) var lastFullResyncAt: Date?
    private var resyncContinuations: [UUID: AsyncStream<Date>.Continuation] = [:]

    /// Emits the completion time of every full resync (publisher-style hook for the UI, no UI types involved).
    public func fullResyncEvents() -> AsyncStream<Date> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Date>.makeStream()
        resyncContinuations[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.removeResyncContinuation(id) } }
        return stream
    }

    private func removeResyncContinuation(_ id: UUID) { resyncContinuations[id] = nil }

    public init(client: APIClient, store: any SyncStore, pageSize: Int = 200) throws {
        self.client = client
        self.store = store
        self.pageSize = pageSize
        var loaded = try store.load()
        // Caches written before ranks existed: rank the unranked tasks once, in the old alphabetical order.
        loaded.nextRank = (loaded.ranks.values.max() ?? 0) + 1
        let unranked = loaded.tasks.values.filter { loaded.ranks[$0.id] == nil }
            .sorted { ($0.title.lowercased(), $0.id.uuidString) < ($1.title.lowercased(), $1.id.uuidString) }
        if !unranked.isEmpty {
            let before = loaded
            for t in unranked { Self.assignRank(t.id, in: &loaded) }
            try? store.commit(Self.diff(from: before, to: loaded))
        }
        self.state = loaded
    }

    /// Gives an entity its rank on first sight (see `SyncState.ranks`).
    static func assignRank(_ id: UUID, in s: inout SyncState) {
        guard s.ranks[id] == nil else { return }
        s.ranks[id] = s.nextRank
        s.nextRank += 1
    }

    // MARK: Reading

    public func snapshot() -> SyncSnapshot {
        let (projects, tasks, columns) = overlay()
        return SyncSnapshot(
            projects: projects.values.sorted(by: Self.siblingOrder),
            tasks: tasks.values.sorted { a, b in
                // Stable first-seen order; alphabetical only as a tie-break for ranks that are missing.
                let (ra, rb) = (state.ranks[a.id] ?? Int.max, state.ranks[b.id] ?? Int.max)
                if ra != rb { return ra < rb }
                return (a.title.lowercased(), a.id.uuidString) < (b.title.lowercased(), b.id.uuidString)
            },
            columns: columns.values.sorted { ($0.projectID.uuidString, $0.position, $0.id.uuidString) < ($1.projectID.uuidString, $1.position, $1.id.uuidString) },
            pending: state.queue.filter { $0.status == .pending }.count,
            conflicts: state.queue.filter { $0.status == .conflict },
            rejected: state.queue.filter { $0.status == .rejected },
            cursor: state.cursor,
            planning: state.planning,
            labels: state.labels.values.sorted { ($0.name.lowercased(), $0.id.uuidString) < ($1.name.lowercased(), $1.id.uuidString) },
            metaOverlay: metaOverlay())
    }

    /// Entities that still have a queued (pending, conflicting or rejected) mutation. REST-only follow-up writes
    /// (see `PlanningOutbox`) wait for these, because the server may not know the entity yet.
    public func queuedEntityIDs() -> Set<UUID> {
        Set(state.queue.map(\.mutation.id))
    }

    /// Own sibling order of the viewer (ADR 0012): positioned first, then creation time, name and id.
    static func siblingOrder(_ a: Project, _ b: Project) -> Bool {
        let (pa, pb) = (a.position ?? Int.max, b.position ?? Int.max)
        if pa != pb { return pa < pb }
        let (ca, cb) = (a.createdAt ?? .distantFuture, b.createdAt ?? .distantFuture)
        if ca != cb { return ca < cb }
        return (a.name.lowercased(), a.id.uuidString) < (b.name.lowercased(), b.id.uuidString)
    }

    /// Confirmed state plus pending mutations. Entities with a stopped (conflict/rejected) mutation show the server
    /// state; later mutations on them stay queued but invisible until the user resolves the stop.
    private func overlay() -> (projects: [UUID: Project], tasks: [UUID: TodoTask], columns: [UUID: ProjectColumn]) {
        var projects = state.projects
        var tasks = state.tasks
        var columns = state.columns
        let blocked = blockedIDs()
        for q in state.queue where q.status == .pending && !blocked.contains(q.mutation.id) {
            let m = q.mutation
            switch m.type {
            case .projectCreate:
                if projects[m.id] == nil {
                    projects[m.id] = Project(
                        id: m.id, parentID: m.parentID, name: m.name ?? "", version: 1,
                        description: m.description.flatMap { $0.isEmpty ? nil : $0 }, color: m.color.flatMap { $0.isEmpty ? nil : $0 })
                }
            case .projectUpdate:
                if var p = projects[m.id] {
                    p.parentID = m.moveToRoot == true ? nil : (m.parentID ?? p.parentID)
                    p.name = m.name ?? p.name
                    if let d = m.description { p.description = d.isEmpty ? nil : d }
                    if let c = m.color { p.color = c.isEmpty ? nil : c }
                    projects[m.id] = p
                }
            case .projectPosition:
                guard projects[m.id] != nil, let index = m.index else { break }
                let reparent = m.moveToRoot == true || m.parentID != nil
                let parent: UUID?? = reparent ? .some(m.moveToRoot == true ? nil : m.parentID) : nil
                Self.place(project: m.id, parent: parent, index: index, in: &projects)
            case .projectDelete:
                Self.removeProjectTree(m.id, projects: &projects, tasks: &tasks, columns: &columns)
            case .taskCreate:
                if tasks[m.id] == nil, let pid = m.projectID {
                    tasks[m.id] = TodoTask(id: m.id, projectID: pid, title: m.title ?? "", description: m.description ?? "", status: m.status ?? "open", version: 1)
                }
            case .taskUpdate:
                if let t = tasks[m.id] {
                    tasks[m.id] = TodoTask(
                        id: t.id, projectID: m.projectID ?? t.projectID, title: m.title ?? t.title,
                        description: m.description ?? t.description, status: m.status ?? t.status, version: t.version,
                        columnID: t.columnID, boardPosition: t.boardPosition, createdAt: t.createdAt, updatedAt: t.updatedAt,
                        assigneeID: t.assigneeID, assigneeName: t.assigneeName)
                }
            case .taskDelete:
                tasks[m.id] = nil
            case .taskMoveColumn:
                Self.place(task: m.id, in: m.columnID.flatMap { columns[$0] }, at: m.index, tasks: &tasks)
            case .columnCreate:
                if columns[m.id] == nil, let pid = m.projectID {
                    var list = columns.values.filter { $0.projectID == pid }.sorted { $0.position < $1.position }
                    let column = ProjectColumn(
                        id: m.id, projectID: pid, name: m.name ?? "", color: m.color.flatMap { $0.isEmpty ? nil : $0 },
                        isDone: m.isDone ?? false, position: list.count, version: 1)
                    list.insert(column, at: min(max(m.index ?? list.count, 0), list.count))
                    for (i, var c) in list.enumerated() { c.position = i; columns[c.id] = c }
                }
            case .columnUpdate:
                if var c = columns[m.id] {
                    if let n = m.name { c.name = n }
                    if let color = m.color { c.color = color.isEmpty ? nil : color }
                    if let d = m.isDone { c.isDone = d }
                    columns[c.id] = c
                    if let index = m.index {
                        var list = columns.values.filter { $0.projectID == c.projectID && $0.id != c.id }.sorted { $0.position < $1.position }
                        list.insert(c, at: min(max(index, 0), list.count))
                        for (i, var x) in list.enumerated() { x.position = i; columns[x.id] = x }
                    }
                }
            case .columnDelete:
                guard let c = columns[m.id] else { break }
                let remaining = columns.values.filter { $0.projectID == c.projectID && $0.id != c.id }.sorted { $0.position < $1.position }
                var target: ProjectColumn?
                if let raw = m.moveTo {
                    target = UUID(uuidString: raw).flatMap { id in remaining.first { $0.id == id } }
                } else {
                    target = remaining.first
                }
                for t in tasks.values.filter({ $0.columnID == c.id }).sorted(by: { ($0.boardPosition, $0.id.uuidString) < ($1.boardPosition, $1.id.uuidString) }) {
                    Self.place(task: t.id, in: target, at: nil, tasks: &tasks)
                }
                columns[c.id] = nil
                for (i, var x) in remaining.enumerated() { x.position = i; columns[x.id] = x }
            case .taskPlanning, .labelCreate, .labelRename, .labelDelete, .taskLabelAdd, .taskLabelRemove:
                break  // planning and labels are not part of the task/project overlay, see `metaOverlay()`
            }
        }
        return (projects, tasks, columns)
    }

    /// Queued planning and label edits for the UI (same shape as the REST outbox overlay).
    private func metaOverlay() -> OutboxSnapshot {
        var o = OutboxSnapshot()
        var created: [UUID: TaskLabel] = [:]
        let blocked = blockedIDs()
        for q in state.queue where q.status == .pending && !blocked.contains(q.mutation.id) {
            let m = q.mutation
            switch m.type {
            case .taskPlanning:
                var d = m.planningData
                // A plain edit (1.4.0 wire) does not carry duration and all-day: the server keeps them, so does the view.
                if m.plannedAllDay == nil, d.plannedAt != nil, let known = state.planning[m.id] {
                    d.plannedMinutes = known.plannedMinutes; d.plannedAllDay = known.plannedAllDay
                }
                if let known = state.planning[m.id] { d.autoStart = known.autoStart; d.autoStartedAt = known.autoStartedAt }
                o.planning[m.id] = d
            case .labelCreate:
                created[m.id] = TaskLabel(id: m.id, name: m.name ?? "")
            case .labelRename:
                if let n = m.name, let known = created[m.id] {
                    created[m.id] = TaskLabel(id: known.id, name: n, version: known.version)
                } else if let n = m.name {
                    o.renamedLabels[m.id] = n
                }
            case .labelDelete:
                if created.removeValue(forKey: m.id) == nil {
                    o.deletedLabels.insert(m.id)
                    o.renamedLabels[m.id] = nil
                }
            case .taskLabelAdd:
                guard let l = m.labelID else { continue }
                o.labelAdds[m.id, default: []].insert(l); o.labelRemoves[m.id]?.remove(l)
            case .taskLabelRemove:
                guard let l = m.labelID else { continue }
                o.labelRemoves[m.id, default: []].insert(l); o.labelAdds[m.id]?.remove(l)
            default: break
            }
        }
        o.newLabels = created.values.sorted { $0.name.lowercased() < $1.name.lowercased() }
        return o
    }

    /// Mirrors the server's board placement: dense positions in the target, done column completes, other column reopens.
    private static func place(task id: UUID, in target: ProjectColumn?, at index: Int?, tasks: inout [UUID: TodoTask]) {
        guard let t = tasks[id] else { return }
        var status = t.status
        if let target {
            if target.isDone && status != TaskStatus.done.rawValue { status = TaskStatus.done.rawValue }
            else if !target.isDone && status == TaskStatus.done.rawValue { status = TaskStatus.open.rawValue }
        }
        var others = tasks.values.filter { $0.projectID == t.projectID && $0.columnID == target?.id && $0.id != id }
            .sorted { ($0.boardPosition, $0.id.uuidString) < ($1.boardPosition, $1.id.uuidString) }
        let at = min(max(index ?? others.count, 0), others.count)
        others.insert(t, at: at)
        for (i, o) in others.enumerated() {
            tasks[o.id] = TodoTask(
                id: o.id, projectID: o.projectID, title: o.title, description: o.description,
                status: o.id == id ? status : o.status, version: o.version, columnID: target?.id, boardPosition: i,
                createdAt: o.createdAt, updatedAt: o.updatedAt, assigneeID: o.assigneeID, assigneeName: o.assigneeName)
        }
    }

    /// Mirrors `project.position`: the sibling group of the (new) parent gets dense positions 0..n-1.
    /// `parent`: nil = keep the current one; `.some(nil)` = root; `.some(id)` = that parent.
    private static func place(project id: UUID, parent: UUID??, index: Int, in projects: inout [UUID: Project]) {
        guard var p = projects[id] else { return }
        func effectiveParent(_ q: Project) -> UUID? { q.parentID.flatMap { projects[$0] != nil ? $0 : nil } }
        let newParent: UUID? = parent.map { $0 } ?? effectiveParent(p)
        if parent != nil { p.parentID = newParent }
        var siblings = projects.values.filter { $0.id != id && effectiveParent($0) == newParent }.sorted(by: siblingOrder)
        siblings.insert(p, at: min(max(index, 0), siblings.count))
        for (i, var s) in siblings.enumerated() { s.position = i; projects[s.id] = s }
    }

    /// Entities that have a queue entry stopped by a conflict or rejection.
    private func blockedIDs() -> Set<UUID> {
        // Entries parked for the REST outbox (older server) do not hold back unrelated edits of the same entity.
        Set(state.queue.filter { $0.status != .pending && $0.reason != unsupportedByServerReason }.map { $0.mutation.id })
    }

    // MARK: Local writes (optimistic, queued)

    @discardableResult
    public func createProject(id: UUID = UUID(), name: String, parentID: UUID? = nil, color: String? = nil) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .projectCreate, id: id, name: name, parentID: parentID, color: color))
    }

    @discardableResult
    public func updateProject(_ id: UUID, _ update: ProjectUpdate) throws -> SyncSnapshot {
        try enqueue(
            SyncMutation(
                type: .projectUpdate, id: id, name: update.name, parentID: update.parentID, moveToRoot: update.moveToRoot,
                description: update.description, color: update.color))
    }

    /// Places a project among its siblings. `.keep` is the personal order only; `.root`/`.parent` also change the
    /// shared tree (needs the `manage` role; the project version is taken at send time).
    @discardableResult
    public func moveProject(_ id: UUID, index: Int, parent: ProjectParentChange = .keep) throws -> SyncSnapshot {
        var m = SyncMutation(type: .projectPosition, id: id, index: index)
        switch parent {
        case .keep: break
        case .root: m.moveToRoot = true
        case .parent(let p): m.parentID = p
        }
        return try enqueue(m)
    }

    @discardableResult
    public func createColumn(id: UUID = UUID(), projectID: UUID, name: String, color: String? = nil, isDone: Bool? = nil, index: Int? = nil) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .columnCreate, id: id, name: name, projectID: projectID, color: color, isDone: isDone, index: index))
    }

    /// `color == ""` clears the colour; `index` reorders.
    @discardableResult
    public func updateColumn(_ id: UUID, name: String? = nil, color: String? = nil, isDone: Bool? = nil, index: Int? = nil) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .columnUpdate, id: id, name: name, color: color, isDone: isDone, index: index))
    }

    /// The tasks go to `moveTo` (nil = the first remaining column; `.some(nil)` is not representable, use `toUnassigned`).
    @discardableResult
    public func deleteColumn(_ id: UUID, moveTo: UUID? = nil, toUnassigned: Bool = false) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .columnDelete, id: id, moveTo: toUnassigned ? "none" : moveTo?.uuidString.lowercased()))
    }

    /// Moves a task into a board column (nil = "Ohne Spalte") at `index` (nil = end).
    @discardableResult
    public func moveTask(_ id: UUID, toColumn columnID: UUID?, index: Int? = nil) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .taskMoveColumn, id: id, index: index, columnID: columnID))
    }

    @discardableResult
    public func deleteProject(_ id: UUID) throws -> SyncSnapshot { try enqueue(SyncMutation(type: .projectDelete, id: id)) }

    @discardableResult
    public func createTask(id: UUID = UUID(), projectID: UUID, title: String, description: String? = nil) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .taskCreate, id: id, projectID: projectID, title: title, description: description))
    }

    @discardableResult
    public func updateTask(_ id: UUID, _ update: TaskUpdate, expectedVersion: Int? = nil) throws -> SyncSnapshot {
        if let expectedVersion, let current = state.tasks[id], current.version != expectedVersion {
            throw APIError.versionConflict
        }
        return try enqueue(
            SyncMutation(
                type: .taskUpdate, id: id, projectID: update.projectID, title: update.title, description: update.description,
                status: update.status?.rawValue))
    }

    @discardableResult
    public func deleteTask(_ id: UUID) throws -> SyncSnapshot { try enqueue(SyncMutation(type: .taskDelete, id: id)) }

    // MARK: Planning and labels (contract 1.4.0, ADR 0020)

    /// Replaces the whole planning of the task. A queued, not yet sent planning of the same task is superseded.
    @discardableResult
    public func setPlanning(_ taskID: UUID, _ data: PlanningData) throws -> SyncSnapshot {
        // A queued calendar edit of the same card is superseded: its duration and all-day must not get lost with it.
        if let queued = state.queue.last(where: { $0.status == .pending && $0.mutation.id == taskID && $0.mutation.isScheduleEdit }) {
            var merged = data
            merged.plannedMinutes = queued.mutation.plannedMinutes
            merged.plannedAllDay = queued.mutation.plannedAllDay ?? false
            return try enqueue(.schedule(taskID: taskID, merged))
        }
        return try enqueue(.planning(taskID: taskID, data))
    }

    /// Queues a calendar move, resize, all-day or unschedule while the server is not reachable (contract sync 1.5.0: `task.planning`
    /// is a full replacement, so it is built from the card's current planning, including earlier queued edits, and carries
    /// duration and all-day). `dueAt` is never changed. A conflict on replay stops the entry for the user to decide.
    /// Throws `ScheduleError.notFound` for an unknown card and `.notAvailableOffline` for a `null` duration.
    @discardableResult
    public func setSchedule(_ taskID: UUID, _ patch: SchedulePatch) throws -> SyncSnapshot {
        guard state.tasks[taskID] != nil else { throw ScheduleError.notFound }
        if patch.plannedMinutes == .clear { throw ScheduleError.notAvailableOffline }
        let current = metaOverlay().planning[taskID] ?? state.planning[taskID] ?? PlanningData()
        var entry = ScheduleEntry(
            taskID: taskID, projectID: state.tasks[taskID]?.projectID ?? taskID, title: "", plannedAt: current.plannedAt,
            plannedMinutes: current.plannedMinutes, plannedAllDay: current.plannedAllDay)
        entry = patch.applied(to: entry)
        var next = current
        next.plannedAt = entry.plannedAt; next.plannedMinutes = entry.plannedMinutes; next.plannedAllDay = entry.plannedAllDay
        return try enqueue(.schedule(taskID: taskID, next))
    }

    @discardableResult
    /// Throws `LabelNameError` for a name the server would refuse (empty, over 200 characters); the name is sent trimmed.
    public func createLabel(id: UUID = UUID(), name: String) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .labelCreate, id: id, name: LabelName.normalized(name)))
    }

    /// Throws `LabelNameError` like `createLabel`; renaming to the confirmed name queues nothing.
    @discardableResult
    public func renameLabel(_ id: UUID, name: String) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: .labelRename, id: id, name: LabelName.normalized(name)))
    }

    @discardableResult
    public func deleteLabel(_ id: UUID) throws -> SyncSnapshot { try enqueue(SyncMutation(type: .labelDelete, id: id)) }

    /// Adds or removes the label on the task (idempotent on the server; the last queued choice per pair wins).
    @discardableResult
    public func setLabel(_ labelID: UUID, on taskID: UUID, enabled: Bool) throws -> SyncSnapshot {
        try enqueue(SyncMutation(type: enabled ? .taskLabelAdd : .taskLabelRemove, id: taskID, labelID: labelID))
    }

    /// Adds the label with this name (case-insensitive) to the task; an unknown name is created first (client-chosen id).
    @discardableResult
    public func addLabel(named raw: String, to taskID: UUID) throws -> SyncSnapshot {
        let name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return snapshot() }
        let lower = name.lowercased()
        var known = state.labels.values.first { $0.name.lowercased() == lower }?.id
        if known == nil {
            known = state.queue.first { $0.mutation.type == .labelCreate && $0.mutation.name?.lowercased() == lower }?.mutation.id
        }
        let id = known ?? UUID()
        if known == nil { try enqueue(SyncMutation(type: .labelCreate, id: id, name: name)) }
        return try setLabel(id, on: taskID, enabled: true)
    }

    /// The label id to use for a label the UI holds: its own id if the label is known (or about to be created), else
    /// the known/queued label of the same name (UI placeholders carry a name-derived id), else the id as given.
    public func resolvedLabelID(_ label: TaskLabel) -> UUID {
        if state.labels[label.id] != nil || state.queue.contains(where: { $0.mutation.type == .labelCreate && $0.mutation.id == label.id }) { return label.id }
        let lower = label.name.lowercased()
        return state.labels.values.first { $0.name.lowercased() == lower }?.id
            ?? state.queue.first { $0.mutation.type == .labelCreate && $0.mutation.name?.lowercased() == lower }?.mutation.id
            ?? label.id
    }

    /// Queue entries that a server without contract 1.4.0 refused (see `unsupportedByServerReason`).
    public func unsupportedMutations() -> [QueuedMutation] {
        state.queue.filter { $0.status == .rejected && $0.reason == unsupportedByServerReason }
    }

    static func isCreate(_ type: SyncMutationType) -> Bool { type == .projectCreate || type == .taskCreate || type == .columnCreate || type == .labelCreate }

    /// Mutations that carry the entity version (a `project.position` only when it also changes the parent).
    static func needsVersion(_ m: SyncMutation) -> Bool {
        switch m.type {
        case .projectCreate, .taskCreate, .columnCreate, .labelCreate, .taskLabelAdd, .taskLabelRemove: false
        case .projectPosition: m.moveToRoot == true || m.parentID != nil
        default: true
        }
    }

    private func confirmedVersion(_ id: UUID) -> Int? {
        state.projects[id]?.version ?? state.tasks[id]?.version ?? state.columns[id]?.version ?? state.labels[id]?.version
    }

    /// Queued edits that a new planning/label edit makes redundant, and whether the new one is itself unnecessary.
    /// Only entries that are not on the wire are touched; a later edit supersedes earlier ones of the same target
    /// (the server applies full replacements and idempotent adds/removes, so only the last choice matters).
    private func merge(_ m: SyncMutation) -> (drop: Set<UUID>, fold: (UUID, String)?, skip: Bool) {
        var drop: Set<UUID> = []
        var skip = false
        var fold: (UUID, String)?
        let queue = state.queue.filter { $0.id != inFlight }
        func pendingCreate(of label: UUID) -> QueuedMutation? {
            queue.first { $0.mutation.type == .labelCreate && $0.mutation.id == label }
        }
        switch m.type {
        case .taskPlanning:
            for q in queue where q.mutation.type == .taskPlanning && q.mutation.id == m.id { drop.insert(q.id) }
        case .taskLabelAdd, .taskLabelRemove:
            guard let label = m.labelID else { break }
            for q in queue where (q.mutation.type == .taskLabelAdd || q.mutation.type == .taskLabelRemove)
                && q.mutation.id == m.id && q.mutation.labelID == label { drop.insert(q.id) }
            let member = state.labels[label]?.taskIDs.contains(m.id) ?? false
            // A pair that nets out against the confirmed membership needs no request at all.
            if !drop.isEmpty, m.type == .taskLabelAdd, member { skip = true }
            if m.type == .taskLabelRemove, (!drop.isEmpty && !member) || pendingCreate(of: label) != nil { skip = true }
        case .labelRename:
            for q in queue where q.mutation.type == .labelRename && q.mutation.id == m.id { drop.insert(q.id) }
            if let c = pendingCreate(of: m.id), let n = m.name { fold = (c.id, n); skip = true }
            // The confirmed name again (and no rename on the wire right now): nothing to send, earlier queued renames are dropped.
            else if let n = m.name, state.labels[m.id]?.name == n, !state.queue.contains(where: { $0.id == inFlight && $0.mutation.id == m.id }) { skip = true }
        case .labelDelete:
            let created = pendingCreate(of: m.id)
            for q in queue where q.mutation.id == m.id && [.labelRename, .labelCreate].contains(q.mutation.type) { drop.insert(q.id) }
            for q in queue where [.taskLabelAdd, .taskLabelRemove].contains(q.mutation.type) && q.mutation.labelID == m.id { drop.insert(q.id) }
            // A label that never reached the server is simply forgotten.
            if created != nil { skip = true }
        case .taskDelete:
            for q in queue where q.mutation.id == m.id && q.mutation.type == .taskPlanning { drop.insert(q.id) }
            for q in queue where q.mutation.id == m.id && [.taskLabelAdd, .taskLabelRemove].contains(q.mutation.type) { drop.insert(q.id) }
        default: break
        }
        return (drop, fold, skip)
    }

    private func enqueue(_ template: SyncMutation) throws -> SyncSnapshot {
        try checkActive()
        var m = template
        let merged = merge(m)
        if merged.skip {
            if !merged.drop.isEmpty || merged.fold != nil {
                try transact { s in
                    s.queue.removeAll { merged.drop.contains($0.id) }
                    if let (id, name) = merged.fold, let i = s.queue.firstIndex(where: { $0.id == id }) { s.queue[i].mutation.name = name }
                }
            }
            return snapshot()
        }
        var chained = state.queue.contains { $0.mutation.id == m.id && !merged.drop.contains($0.id) }
        if !Self.isCreate(m.type) {
            if chained {
                m.version = nil
            } else if confirmedVersion(m.id) != nil {
                if Self.needsVersion(m) { m.version = confirmedVersion(m.id) }
            } else {
                throw SyncEngineError.unknownEntity(m.id)
            }
            // Board columns change version whenever a neighbour moves; their edits are not conflict-sensitive.
            if m.type == .columnUpdate || m.type == .columnDelete { m.version = nil; chained = true }
        }
        let order = (state.queue.map(\.order).max() ?? 0) + 1
        try transact {
            $0.queue.removeAll { merged.drop.contains($0.id) }
            $0.queue.append(QueuedMutation(mutation: m, order: order, chained: chained))
            if m.type == .taskCreate { Self.assignRank(m.id, in: &$0) }
        }
        return snapshot()
    }

    /// Takes a server-confirmed entity (for example after a REST edit) into the store. Older versions are ignored.
    public func acceptServer(task: TodoTask) throws {
        try transact { s in
            if let old = s.tasks[task.id], old.version > task.version { return }
            s.tasks[task.id] = task
            Self.assignRank(task.id, in: &s)
        }
    }

    public func acceptServer(project: Project) throws {
        try transact { s in
            if let old = s.projects[project.id], old.version > project.version { return }
            s.projects[project.id] = project
        }
    }

    /// Takes the account's favourite list (answer of `PUT/GET /v1/me/favorites`) into the cached projects.
    public func applyFavorites(_ entries: [FavoriteEntry]) throws {
        let byProject = Dictionary(entries.map { ($0.projectID, $0.position) }, uniquingKeysWith: { a, _ in a })
        try transact { s in
            for id in s.projects.keys {
                s.projects[id]?.isFavorite = byProject[id] != nil
                s.projects[id]?.favoritePosition = byProject[id]
            }
        }
    }

    // MARK: Conflict handling

    /// `keepMine`: send the change again on top of the current server version. Otherwise discard it.
    @discardableResult
    public func resolveConflict(_ mutationID: UUID, keepMine: Bool) throws -> SyncSnapshot {
        try transact { s in
            guard let i = s.queue.firstIndex(where: { $0.id == mutationID && $0.status == .conflict }) else { return }
            if keepMine {
                s.queue[i].status = .pending
                s.queue[i].reason = nil
                s.queue[i].chained = true  // version is taken from the (refreshed) confirmed state at send time
            } else {
                s.queue.remove(at: i)
            }
        }
        return snapshot()
    }

    /// Removes a stopped entry (rejected or conflict). Dismissing a rejected create also drops later changes to it.
    @discardableResult
    public func dismiss(_ mutationID: UUID) throws -> SyncSnapshot {
        try transact { s in
            guard let q = s.queue.first(where: { $0.id == mutationID && $0.status != .pending }) else { return }
            let isCreate = Self.isCreate(q.mutation.type)
            s.queue.removeAll { $0.id == mutationID || (isCreate && $0.mutation.id == q.mutation.id) }
        }
        return snapshot()
    }

    /// Permanently fences this engine off from storage and subsequent requests.
    public func invalidate() { invalidated = true; rerun = false }

    /// Invalidates the engine and wipes the account cache, including pending mutations.
    public func reset() throws {
        invalidate()
        do { try store.wipe() } catch { throw SyncEngineError.store(String(describing: error)) }
        state = SyncState()
    }

    // MARK: Sync

    /// Sends the queue, then pulls the feed. Transport/5xx problems set `offline` instead of throwing; `unauthorized`
    /// and unexpected feed errors (for example `notFound` when the server has no sync feed) are thrown.
    public func sync() async throws -> SyncReport {
        try checkActive()
        if syncing { rerun = true; var r = SyncReport(); r.skipped = true; return r }
        syncing = true
        defer { syncing = false }
        var report = SyncReport()
        repeat {
            rerun = false
            try await flush(&report)
            if !report.offline { try await pull(&report) }
        } while rerun && !report.offline
        report.conflicts = state.queue.filter { $0.status == .conflict }.count
        report.rejected = state.queue.filter { $0.status == .rejected }.count
        return report
    }

    private func nextSendable() -> QueuedMutation? {
        let blocked = blockedIDs()
        return state.queue.first { $0.status == .pending && !blocked.contains($0.mutation.id) }
    }

    /// Mutation types whose 409 is retried once on the refreshed version before the user is asked: they replace a
    /// whole value (planning, label name), so the newest local edit simply wins, like the former REST write.
    private static func retriesConflict(_ m: SyncMutation) -> Bool {
        let type = m.type
        if m.isScheduleEdit { return false }  // a calendar move must not overwrite the other person's move unasked
        return type == .taskPlanning || type == .labelRename || type == .labelDelete
    }

    /// Older servers answer the 1.4.0 types with `400 unknown_mutation_type` (or an unreasoned 400/422).
    private static func isUnknownType(_ error: APIError) -> Bool {
        if case .invalidInput(let reason) = error { return reason == nil || reason == "unknown_mutation_type" }
        return false
    }

    /// Parks every queued planning/label mutation as rejected (`unsupportedByServerReason`) for the app to move to
    /// the REST outbox. Nothing is lost: the entries stay in the persistent queue until they were handed over.
    private func parkUnsupported(_ report: inout SyncReport) throws {
        let ids = state.queue.filter { $0.status == .pending && $0.mutation.type.isPlanningSync }.map(\.id)
        guard !ids.isEmpty else { return }
        try transact { s in
            for i in s.queue.indices where ids.contains(s.queue[i].id) { s.queue[i].status = .rejected; s.queue[i].reason = unsupportedByServerReason }
        }
        report.legacyFallback = true
    }

    private func flush(_ report: inout SyncReport) async throws {
        try checkActive()
        if planningSyncSupport == .unsupported { try parkUnsupported(&report) }
        while let next = nextSendable() {
            var m = next.mutation
            if next.chained, !Self.isCreate(m.type), Self.needsVersion(m) { m.version = confirmedVersion(m.id) }
            inFlight = next.id
            defer { inFlight = nil }
            do {
                let result = try await client.applyMutation(m)
                try checkActive()
                if m.type.isPlanningSync { planningSyncSupport = .supported }
                try transact { s in
                    s.queue.removeAll { $0.id == next.id }
                    Self.confirm(result, into: &s)
                }
                report.pushed += 1
            } catch let error as APIError {
                try checkActive()
                switch error {
                case .transport, .server:
                    report.offline = true
                    return
                case .unauthorized:
                    throw error
                case _ where m.type.isPlanningSync && Self.isUnknownType(error) && planningSyncSupport != .supported:
                    planningSyncSupport = .unsupported
                    try parkUnsupported(&report)
                case .versionConflict where Self.retriesConflict(m) && (next.autoRetries ?? 0) < 1:
                    // The pull that follows delivers the newer version; then the same edit is sent again.
                    try transact { s in
                        guard let i = s.queue.firstIndex(where: { $0.id == next.id }) else { return }
                        s.queue[i].autoRetries = (s.queue[i].autoRetries ?? 0) + 1
                        s.queue[i].chained = true
                    }
                    try await pullAfterConflict(&report)
                case .notFound where m.type == .taskLabelRemove || m.type == .labelDelete:
                    // Removing something that is already gone is a success (idempotent).
                    try transact { s in
                        s.queue.removeAll { $0.id == next.id }
                        if m.type == .labelDelete { s.labels[m.id] = nil }
                    }
                    report.pushed += 1
                case .versionConflict:
                    try mark(next.id, .conflict, "version_conflict")
                case .conflict(let reason) where reason == "mutation_id_reused" && !next.idRegenerated:
                    // The server holds a different mutation under this ID, so ours was never applied under it.
                    try transact { s in
                        guard let i = s.queue.firstIndex(where: { $0.id == next.id }) else { return }
                        s.queue[i].mutation.mutationID = UUID()
                        s.queue[i].idRegenerated = true
                    }
                case .forbidden:
                    try mark(next.id, .rejected, "forbidden")
                case .conflict(let reason), .invalidInput(let reason):
                    try mark(next.id, .rejected, reason ?? "rejected")
                case .notFound:
                    try mark(next.id, .rejected, "not_found")
                default:
                    throw error
                }
            }
        }
    }

    private func pullAfterConflict(_ report: inout SyncReport) async throws {
        do { try await pullFeed(from: state.cursor, report: &report) }
        catch APIError.transport { report.offline = true }
        catch APIError.server { report.offline = true }
        catch let error as APIError {
            switch error {
            case .cursorExpired, .conflict, .invalidInput: break  // the regular pull after the flush resyncs
            default: throw error
            }
        }
    }

    private func mark(_ id: UUID, _ status: QueuedMutation.Status, _ reason: String) throws {
        try transact { s in
            guard let i = s.queue.firstIndex(where: { $0.id == id }) else { return }
            s.queue[i].status = status
            s.queue[i].reason = reason
        }
    }

    private static func confirm(_ result: SyncMutationResult, into s: inout SyncState) {
        if result.deleted {
            let before = Set(s.tasks.keys)
            removeProjectTree(result.id, projects: &s.projects, tasks: &s.tasks, columns: &s.columns)
            s.tasks[result.id] = nil
            s.columns[result.id] = nil
            s.labels[result.id] = nil
            purge(before.subtracting(s.tasks.keys), from: &s)
            return
        }
        if let d = result.planning, result.task != nil { s.planning[result.id] = d }
        if let l = result.label, (s.labels[l.id]?.version ?? 0) <= l.version { s.labels[l.id] = l }
        if let c = result.column, (s.columns[c.id]?.version ?? 0) <= c.version { s.columns[c.id] = c }
        if let p = result.project, (s.projects[p.id]?.version ?? 0) <= p.version { s.projects[p.id] = p }
        if let t = result.task, (s.tasks[t.id]?.version ?? 0) <= t.version {
            s.tasks[t.id] = t
            assignRank(t.id, in: &s)
        }
    }

    private func pull(_ report: inout SyncReport) async throws {
        try checkActive()
        do {
            try await pullFeed(from: state.cursor, report: &report)
        } catch let error as APIError {
            switch error {
            case .transport, .server:
                report.offline = true
            case .conflict(let reason) where reason == "cursor_ahead":
                try await resync(&report)
            case .invalidInput(let reason) where reason == "invalid_cursor":
                try await resync(&report)
            case .cursorExpired:
                try await resync(&report)
            default:
                throw error
            }
        }
    }

    /// Reloads everything from `c0`. The confirmed cache is replaced in one commit after the whole feed arrived (no
    /// empty intermediate state, so no UI flicker); the offline queue is untouched and re-overlaid by `snapshot()`.
    /// At most one full resync per `sync()` run: a second stale-cursor answer is surfaced as an error (no loops).
    private func resync(_ report: inout SyncReport) async throws {
        if report.fullResync { throw APIError.cursorExpired }
        report.fullResync = true
        do {
            try await pullFeed(from: "c0", report: &report)
            let now = Date()
            lastFullResyncAt = now
            for c in resyncContinuations.values { c.yield(now) }
        }
        catch APIError.transport { report.offline = true }
        catch APIError.server { report.offline = true }
    }

    /// From `c0` the whole feed is collected first and then replaces the confirmed entities in one commit, so an
    /// interrupted full sync never leaves a half-empty store and a resync drops what the server no longer shows.
    private func pullFeed(from start: String, report: inout SyncReport) async throws {
        try checkActive()
        var cursor = start
        if start == "c0" {
            var all: [SyncChange] = []
            while true {
                let page = try await client.syncChanges(cursor: cursor, limit: pageSize)
                try checkActive()
                all += page.changes
                cursor = page.cursor
                if !page.hasMore { break }
            }
            try transact { s in
                s.projects = [:]
                s.tasks = [:]
                s.columns = [:]
                s.planning = [:]
                s.labels = [:]
                for change in all { Self.apply(change, to: &s) }
                s.cursor = cursor
            }
            report.pulled += all.count
            observePlanningSupport(all)
            return
        }
        while true {
            let page = try await client.syncChanges(cursor: cursor, limit: pageSize)
            try checkActive()
            let next = page.cursor
            try transact { s in
                for change in page.changes { Self.apply(change, to: &s) }
                s.cursor = next
            }
            report.pulled += page.changes.count
            observePlanningSupport(page.changes)
            cursor = next
            if !page.hasMore { return }
        }
    }

    /// Task upserts of a 1.4.0 server always carry `planning`; older servers never do.
    private func observePlanningSupport(_ changes: [SyncChange]) {
        let tasks = changes.filter { $0.entityType == .task && $0.kind == .upsert && $0.task != nil }
        if tasks.contains(where: { $0.planning != nil }) { planningSyncSupport = .supported }
        else if !tasks.isEmpty, planningSyncSupport == .unknown { planningSyncSupport = .unsupported }
    }

    /// Feed entries arrive in sequence order. A delete (tombstone or revoke) removes the entity and, for projects,
    /// whatever hangs below it locally.
    private static func apply(_ change: SyncChange, to s: inout SyncState) {
        switch (change.entityType, change.kind) {
        case (.project, .upsert):
            if let p = change.project { s.projects[p.id] = p }
        case (.task, .upsert):
            if let t = change.task {
                s.tasks[t.id] = t
                assignRank(t.id, in: &s)
                if let d = change.planning { s.planning[t.id] = d }
            }
        case (.label, .upsert):
            if let l = change.label { s.labels[l.id] = l }
        case (.label, .delete):
            s.labels[change.entityID] = nil
        case (.column, .upsert):
            if let c = change.column { s.columns[c.id] = c }
        case (.project, .delete):
            let before = Set(s.tasks.keys)
            removeProjectTree(change.entityID, projects: &s.projects, tasks: &s.tasks, columns: &s.columns)
            purge(before.subtracting(s.tasks.keys), from: &s)
        case (.task, .delete):
            s.tasks[change.entityID] = nil
            purge([change.entityID], from: &s)
        case (.column, .delete):
            s.columns[change.entityID] = nil
        }
    }

    /// Planning and label links of tasks that are gone (tombstone, lost access, deleted project): the feed sends no
    /// label update for those, so the client removes them itself.
    private static func purge(_ taskIDs: Set<UUID>, from s: inout SyncState) {
        guard !taskIDs.isEmpty else { return }
        for id in taskIDs { s.planning[id] = nil }
        for (lid, l) in s.labels where l.taskIDs.contains(where: taskIDs.contains) {
            var next = l
            next.taskIDs.removeAll { taskIDs.contains($0) }
            s.labels[lid] = next
        }
    }

    private static func removeProjectTree(
        _ id: UUID, projects: inout [UUID: Project], tasks: inout [UUID: TodoTask], columns: inout [UUID: ProjectColumn]
    ) {
        guard projects[id] != nil else { return }
        var doomed: Set<UUID> = [id]
        var grew = true
        while grew {
            grew = false
            for p in projects.values where !doomed.contains(p.id) && p.parentID.map(doomed.contains) == true {
                doomed.insert(p.id)
                grew = true
            }
        }
        for pid in doomed { projects[pid] = nil }
        for (tid, t) in tasks where doomed.contains(t.projectID) { tasks[tid] = nil }
        for (cid, c) in columns where doomed.contains(c.projectID) { columns[cid] = nil }
    }

    // MARK: Persistence

    /// Mutates a copy, writes the difference atomically and only then adopts the copy, so memory and disk agree.
    private func checkActive() throws {
        if invalidated { throw CancellationError() }
    }

    private func transact(_ body: (inout SyncState) -> Void) throws {
        try checkActive()
        var next = state
        body(&next)
        // Ranks live only as long as their task (confirmed or about to be created by a queued mutation).
        let creating = Set(next.queue.filter { $0.mutation.type == .taskCreate }.map(\.mutation.id))
        for id in next.ranks.keys where next.tasks[id] == nil && !creating.contains(id) { next.ranks[id] = nil }
        let batch = Self.diff(from: state, to: next)
        do { try store.commit(batch) } catch { throw SyncEngineError.store(String(describing: error)) }
        state = next
    }

    static func diff(from old: SyncState, to new: SyncState) -> SyncBatch {
        var b = SyncBatch()
        for (id, p) in new.projects where old.projects[id] != p { b.projectUpserts.append(p) }
        for (id, t) in new.tasks where old.tasks[id] != t { b.taskUpserts.append(t) }
        b.projectDeletes = old.projects.keys.filter { new.projects[$0] == nil }
        b.taskDeletes = old.tasks.keys.filter { new.tasks[$0] == nil }
        for (id, d) in new.planning where old.planning[id] != d { b.planningUpserts[id] = d }
        b.planningDeletes = old.planning.keys.filter { new.planning[$0] == nil }
        for (id, l) in new.labels where old.labels[id] != l { b.labelUpserts.append(l) }
        b.labelDeletes = old.labels.keys.filter { new.labels[$0] == nil }
        for (id, c) in new.columns where old.columns[id] != c { b.columnUpserts.append(c) }
        b.columnDeletes = old.columns.keys.filter { new.columns[$0] == nil }
        if old.cursor != new.cursor { b.cursor = new.cursor }
        let oldQueue = Dictionary(uniqueKeysWithValues: old.queue.map { ($0.id, $0) })
        let newIDs = Set(new.queue.map(\.id))
        b.queueRemovals = old.queue.map(\.id).filter { !newIDs.contains($0) }
        b.queueUpserts = new.queue.filter { oldQueue[$0.id] != $0 }
        for (id, r) in new.ranks where old.ranks[id] != r { b.rankUpserts[id] = r }
        b.rankDeletes = old.ranks.keys.filter { new.ranks[$0] == nil }
        return b
    }
}
