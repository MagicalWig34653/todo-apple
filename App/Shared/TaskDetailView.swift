import SwiftUI
import TodoCore

@MainActor @Observable
final class TaskDetailModel {
    var task: TodoTask
    /// Version and field values the editable text was based on.
    var textBase: TodoTask
    var planning = PlanningData()
    /// The task's own chat (question and review chats live in the agent card).
    let chat: ConversationModel
    var activity: [Activity] = []
    var attachments: [TaskAttachment] = []
    var labels: [TaskLabel] = []
    var allLabels: [TaskLabel] = []
    var subtasks: [TodoTask] = []
    /// Agent work on this card (claim, progress, questions, review, criteria, builds); nil until loaded or offline.
    var context: TaskContext?
    @ObservationIgnored private var assignChain: Task<Void, Never>?
    /// Criterion changes on their way: the last server state and the edits laid over it, oldest first.
    private var criterionBase: [UUID: TaskCriterion] = [:]
    private var criterionEdits: [UUID: [(text: String?, completed: Bool?)]] = [:]
    @ObservationIgnored private var criterionChains: [UUID: Task<Void, Never>] = [:]
    private(set) var newCriteria: [TaskCriterion] = []
    private(set) var deletingCriteria: Set<UUID> = []
    private var subtaskStatus: [UUID: String] = [:]
    private(set) var newSubtasks: [TodoTask] = []
    var loaded = false
    /// Attachments and agent work are known (remembered or fresh): the card can be laid out in one piece.
    var ready = false
    /// Acceptance criteria (editable here, like the PWA); kept apart from `context` so edits show at once.
    var criteria: [TaskCriterion] = []
    /// Prerequisites and the milestone of the card (read only); empty while offline or on servers without them.
    var dependencies: [TodoTask] = []
    var milestone: MilestoneWithTasks?
    /// Plan, steps and log of the card (contract pipeline 1.0.0); nil on a server without it, or while offline.
    var pipeline: TaskPipeline?
    var pipelineBusy = false
    // Stage 3 (card BEE2417E): execution on a runner, like the PWA's section "Ausführung".
    /// Own bindings (device and folder) of the card's project; empty without the start right.
    var startBindings: [PipelineStartBinding] = []
    var bindingID: UUID?
    /// The start right (project owner) and the edit right (retry); they only hide controls, the server checks them.
    var mayStart = false
    var canEdit = false
    /// Only the answer of the latest pipeline read (or action) is applied: an older poll never overwrites a newer state.
    private var pipelineSequence = 0
    var executionActing: PipelineExecutionAction?
    var retrying: PipelineStepName?
    var executionFeedback: PipelineFeedback?
    /// Set when the message belongs to a retry: it is then shown below that step, where the person tapped.
    var feedbackStep: PipelineStepName?
    var readGuard = PlanReadGuard()
    private var startAttempt = PipelineStartAttempt()

    /// Everything the card shows above its chat, kept for the next opening (`AppModel.cardSnapshots`).
    struct Snapshot {
        var planning: PlanningData
        var activity: [Activity], attachments: [TaskAttachment]
        var labels: [TaskLabel], allLabels: [TaskLabel]
        var subtasks: [TodoTask], criteria: [TaskCriterion], dependencies: [TodoTask]
        var context: TaskContext?
        var milestone: MilestoneWithTasks?
        var pipeline: TaskPipeline?
        var startBindings: [PipelineStartBinding], bindingID: UUID?
        var mayStart: Bool, canEdit: Bool
    }

    /// Called when the card closes; a card that never got as far as its content is not kept.
    func keep(_ app: AppModel) {
        guard ready else { return }
        app.cardSnapshots[task.id] = Snapshot(
            planning: planning, activity: activity, attachments: attachments, labels: labels, allLabels: allLabels,
            subtasks: subtasks, criteria: criteria, dependencies: dependencies, context: context, milestone: milestone,
            pipeline: pipeline, startBindings: startBindings, bindingID: bindingID, mayStart: mayStart, canEdit: canEdit)
    }

    /// Called as the card appears, before anything is awaited; `load` then replaces what changed.
    func restore(_ app: AppModel) {
        guard !ready, let kept = app.cardSnapshots[task.id] else { return }
        if let local = app.tasks.first(where: { $0.id == task.id }) { task = local }
        planning = app.outboxSnapshot.planning[task.id] ?? kept.planning
        (activity, attachments, labels, allLabels) = (kept.activity, kept.attachments, kept.labels, kept.allLabels)
        (subtasks, criteria, dependencies) = (kept.subtasks, kept.criteria, kept.dependencies)
        (context, milestone, pipeline) = (kept.context, kept.milestone, kept.pipeline)
        (startBindings, bindingID, mayStart, canEdit) = (kept.startBindings, kept.bindingID, kept.mayStart, kept.canEdit)
        ready = true
    }

    init(task: TodoTask) {
        self.task = task
        self.textBase = task
        chat = ConversationModel(taskID: task.id, thread: .task)
    }

    /// Reads the card's agent context again; false if there was no answer (offline), the last reading then stays.
    @discardableResult
    func loadSubtasks(_ app: AppModel, client: APIClient? = nil) async -> Bool {
        guard let client = client ?? app.client, let context = try? await client.taskContext(task.id) else { return false }
        take(subtasks: context.subtasks, app)
        if self.context != context { self.context = context }
        take(criteria: context.criteria)
        app.restoreReviewUndo(from: context.review)
        return true
    }

    // MARK: Server state under running changes

    private func take(subtasks fresh: [TodoTask], _ app: AppModel) {
        let shown = fresh.map { entry -> TodoTask in
            // A tick still in the sync queue is newer than what the server says.
            var sub = app.tasks.first { $0.id == entry.id && $0.version >= entry.version } ?? entry
            if let status = subtaskStatus[entry.id] { sub = sub.with(status: status) }
            return sub
        } + newSubtasks
        if subtasks != shown { subtasks = shown }
    }

    private func take(criteria fresh: [TaskCriterion]) {
        for c in fresh where criterionBase[c.id].map({ c.version > $0.version }) == true { criterionBase[c.id] = c }
        let shown = fresh.map { shownCriterion($0.id) ?? $0 } + newCriteria
        if criteria != shown { criteria = shown }
    }

    /// Server state of a criterion with its running edits; nil when nothing is on the way.
    private func shownCriterion(_ id: UUID) -> TaskCriterion? {
        guard let base = criterionBase[id] else { return nil }
        return (criterionEdits[id] ?? []).reduce(base) { c, edit in
            TaskCriterion(id: c.id, taskID: c.taskID, text: edit.text ?? c.text, completed: edit.completed ?? c.completed, version: c.version)
        }
    }

    private func redraw(_ id: UUID) {
        guard let shown = shownCriterion(id), let i = criteria.firstIndex(where: { $0.id == id }) else { return }
        criteria[i] = shown
    }

    // MARK: Acceptance criteria

    /// False if the server refused it; the text then goes back into the field.
    func addCriterion(_ text: String, _ app: AppModel) async -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client = app.client, !text.isEmpty else { return false }
        let placeholder = TaskCriterion(id: UUID(), taskID: task.id, text: text, completed: false, version: 0)
        newCriteria.append(placeholder)
        criteria.append(placeholder)
        do {
            let created = try await client.createCriterion(taskID: task.id, text: text)
            newCriteria.removeAll { $0.id == placeholder.id }
            criteria.removeAll { $0.id == placeholder.id }
            criteria = criteria.replacing(created)
            return true
        } catch {
            newCriteria.removeAll { $0.id == placeholder.id }
            criteria.removeAll { $0.id == placeholder.id }
            await app.refuse(error, entry: text)
            return false
        }
    }

    /// Ticks or edits; shown at the tap, sent one after the other with the newest version.
    func updateCriterion(_ c: TaskCriterion, text: String? = nil, completed: Bool? = nil, _ app: AppModel) async {
        guard let client = app.client, c.version > 0 else { return }
        if criterionBase[c.id] == nil { criterionBase[c.id] = c }
        criterionEdits[c.id, default: []].append((text, completed))
        redraw(c.id)
        let previous = criterionChains[c.id]
        let chain = Task {
            await previous?.value
            guard let base = criterionBase[c.id] else { return }
            var refusal: Error?
            do {
                criterionBase[c.id] = try await client.updateCriterion(taskID: task.id, id: c.id, version: base.version, text: text, completed: completed)
                if completed == true { Haptics.success() }
            } catch {
                refusal = error
                if case APIError.versionConflict = error, let fresh = try? await client.criteria(taskID: task.id).first(where: { $0.id == c.id }) {
                    criterionBase[c.id] = fresh
                }
            }
            criterionEdits[c.id]?.removeFirst()
            redraw(c.id)
            if criterionEdits[c.id]?.isEmpty == true { criterionEdits[c.id] = nil; criterionBase[c.id] = nil }
            if let refusal { await app.refuse(refusal, entry: c.text) }
        }
        criterionChains[c.id] = chain
        await chain.value
    }

    /// Deleting is final and waits for the server (like the web app); the row shows the press at once.
    func deleteCriterion(_ c: TaskCriterion, _ app: AppModel) async {
        guard let client = app.client, deletingCriteria.insert(c.id).inserted else { return }
        defer { deletingCriteria.remove(c.id) }
        do {
            try await client.deleteCriterion(taskID: task.id, id: c.id, version: c.version)
            criteria.removeAll { $0.id == c.id }
        } catch {
            await app.refuse(error, entry: c.text)
            if let fresh = try? await client.criteria(taskID: task.id) { take(criteria: fresh) }
        }
    }

    /// Prerequisites and milestone; failures (older server, offline) just leave the section out.
    func loadLinks(_ app: AppModel, client: APIClient? = nil) async {
        guard let client = client ?? app.client else { return }
        async let d = try? client.dependencies(taskID: task.id)
        async let m = try? client.milestones(projectID: task.projectID)
        let (deps, stones) = await (d, m)
        if let deps, deps != dependencies { dependencies = deps }
        let mine = stones?.milestone(of: task.id)
        if mine != milestone { milestone = mine }
    }

    /// Failures (older server, offline) just leave the card out.
    func loadPipeline(_ app: AppModel, client: APIClient? = nil) async {
        guard let client = client ?? app.client else { return }
        pipelineSequence += 1
        let mine = pipelineSequence
        guard let fresh = try? await client.taskPipelineIfAvailable(taskID: task.id), mine == pipelineSequence else { return }
        readGuard.shown(planVersion: fresh.plan?.version)
        // A message about the execution belongs to the state it was said about.
        if executionActing == nil, executionFeedback?.isSuccess == true, pipeline?.execution?.state != fresh.execution?.state { executionFeedback = nil }
        if pipeline != fresh { pipeline = fresh }
    }

    /// How much of the pipeline the detail shows (plain to-dos stay short).
    func pipelineDetail(management: Bool) -> PipelineDetail {
        pipeline?.detail(bindings: startBindings, mayStart: mayStart, management: management, hasMessage: executionFeedback != nil) ?? .none
    }

    /// Start and edit right, own bindings of the project; failures (older server, offline) leave the start out.
    func loadStartBindings(_ app: AppModel) async {
        guard let client = app.client else { return }
        let rights = (try? await client.pipelineRights(projectID: task.projectID)) ?? nil
        let owner = rights?.mayStart ?? false
        if canEdit != (rights?.canEdit ?? false) { canEdit = rights?.canEdit ?? false }
        var found: [PipelineStartBinding] = []
        if owner, let devices = try? await client.agentDevices() { found = PipelineStartBinding.forProject(task.projectID, devices: devices) }
        if mayStart != owner { mayStart = owner }
        if startBindings != found { startBindings = found }
        if !found.contains(where: { $0.id == bindingID }) { bindingID = found.first?.id }
    }

    func startExecution(_ app: AppModel) async {
        guard let client = app.client, executionActing == nil, let pipeline, let bindingID,
              pipeline.executionSection(bindings: startBindings, mayStart: mayStart).start else { return }
        if readGuard.needsConfirmation(for: .start) { feedbackStep = nil; executionFeedback = .readFirst(version: pipeline.plan?.version ?? 0); return }
        let taskID = task.id, id = startAttempt.id(taskID: taskID, bindingID: bindingID)
        await act(.start, app) { [self] in
            do {
                let fresh = try await client.startPipelineExecution(taskID: taskID, executionID: id, bindingID: bindingID)
                startAttempt.finished(with: nil)
                return fresh
            } catch { startAttempt.finished(with: error); throw error }
        }
    }

    func continueExecution(_ app: AppModel) async {
        guard let client = app.client, mayStart, executionActing == nil, pipeline?.execution?.stateKind == .paused else { return }
        if readGuard.needsConfirmation(for: .continue) { feedbackStep = nil; executionFeedback = .readFirst(version: pipeline?.plan?.version ?? 0); return }
        let taskID = task.id, version = pipeline?.plan?.version
        await act(.continue, app) { try await client.continuePipelineExecution(taskID: taskID, planVersion: version) }
    }

    func stopExecution(_ app: AppModel) async {
        guard let client = app.client, mayStart, executionActing == nil, pipeline?.execution?.isActive == true else { return }
        let taskID = task.id
        await act(.stop, app) { try await client.stopPipelineExecution(taskID: taskID) }
    }

    /// One action at a time; the card is read again when the server says the shown state is outdated (never sent again on its own).
    private func act(_ action: PipelineExecutionAction, _ app: AppModel, _ send: () async throws -> TaskPipeline) async {
        executionActing = action
        executionFeedback = nil
        feedbackStep = nil
        defer { executionActing = nil }
        do {
            let fresh = try await send()
            pipelineSequence += 1
            readGuard.shown(planVersion: fresh.plan?.version)
            if action != .stop { readGuard.sent() }
            if pipeline != fresh { pipeline = fresh }
            executionFeedback = .done(action)
            Haptics.success()
            if let client = app.client, let items = try? await client.activity(taskID: task.id, limit: 30).items, items != activity { activity = items }
        } catch {
            await refused(error, app)
        }
        await app.refreshCommandSummary()
    }

    /// A failed step back to pending (one fix round); with an active execution the step runs again (owner) or waits for "Fortsetzen".
    func retry(_ step: PipelineStepName, _ app: AppModel) async {
        guard let client = app.client, retrying == nil, executionActing == nil else { return }
        retrying = step
        executionFeedback = nil
        feedbackStep = step
        defer { retrying = nil }
        do {
            let fresh = try await client.retryPipelineStep(taskID: task.id, step: step, planVersion: pipeline?.plan?.version)
            pipelineSequence += 1
            readGuard.shown(planVersion: fresh.plan?.version)
            if pipeline != fresh { pipeline = fresh }
            let execution = fresh.execution
            executionFeedback = .retried(step: step, mode: !(execution?.isActive ?? false) ? .open : execution?.stateKind == .paused ? .paused : .running)
            Haptics.success()
        } catch {
            await refused(error, app)
        }
        await app.refreshCommandSummary()
    }

    private func refused(_ error: any Error, _ app: AppModel) async {
        if error is CancellationError { return }
        guard let refusal = PipelineExecutionError(error) else {
            if case APIError.unauthorized = error { await app.handle(error) }
            executionFeedback = .failed
            return
        }
        if refusal.showsOutdatedState { await loadPipeline(app) }
        if refusal == .notFound { await loadStartBindings(app) }
        executionFeedback = .refused(refusal)
    }

    /// Approves the shown plan version or asks for changes; the server refuses a version that is no longer current (`plan_changed`).
    func decidePlan(_ decision: PlanDecision, comment: String?, _ app: AppModel) async {
        guard let client = app.client, !pipelineBusy, let version = pipeline?.plan?.version else { return }
        pipelineBusy = true; defer { pipelineBusy = false }
        do {
            pipeline = try await client.decidePlan(taskID: task.id, decision: decision, version: version, comment: comment)
            Haptics.success()
            if let items = try? await client.activity(taskID: task.id, limit: 30).items, items != activity { activity = items }
        } catch let error as PlanDecisionError {
            app.noticeKey = AppModel.key(for: error)
            if error == .planChanged || error == .planNotPending || error == .noPlan { await loadPipeline(app) }
        } catch let error where PlanDecisionError(error) != nil {
            app.noticeKey = AppModel.key(for: PlanDecisionError(error)!)
            await loadPipeline(app)
        } catch { await app.handle(error) }
        await app.refreshCommandSummary()
    }

    func answer(_ question: Question, with text: String, _ app: AppModel) async {
        guard let client = app.client, !app.isSettled(question.id) else { return }
        app.sentAnswers[question.id] = text
        app.settle(question.id, as: .question)
        do { _ = try await client.answerQuestion(question.id, answer: text); Haptics.success() }
        // Somebody else was faster: it stays gone.
        catch APIError.conflict { await app.handle(APIError.conflict(reason: nil)) }
        catch { app.unsettle(question.id); await app.refuse(error, entry: question.prompt) }
        await loadSubtasks(app)
        await app.refreshCommandSummary()
    }

    func decide(_ decision: ReviewDecision, note: String?, variantID: String? = nil, _ app: AppModel) async {
        let reviewID = context?.review?.id
        guard let client = app.client, !app.isSettled(reviewID) else { return }
        if let reviewID { app.sentDecisions[reviewID] = decision; app.settle(reviewID, as: .review) }
        do {
            let review = try await client.decideReview(taskID: task.id, decision: decision, note: note, variantID: variantID)
            app.offerReviewUndo(for: review, message: AppModel.decisionMessage(for: review, decision: decision))
            Haptics.success()
        }
        catch APIError.conflict { await app.handle(APIError.conflict(reason: nil)) }
        catch let error where ReviewVariantError(error) != nil {
            if let reviewID { app.unsettle(reviewID) }
            app.noticeKey = AppModel.key(for: ReviewVariantError(error)!)
        }
        catch {
            if let reviewID { app.unsettle(reviewID) }
            await app.refuse(error, entry: task.title)
        }
        await loadSubtasks(app)
        await app.reload()
        await app.refreshCommandSummary()
    }

    /// False if the server refused it; the text then goes back into the field.
    func addSubtask(_ title: String, _ app: AppModel) async -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client = app.client, !title.isEmpty else { return false }
        let placeholder = TodoTask(id: UUID(), projectID: task.projectID, title: title, version: 0)
        newSubtasks.append(placeholder)
        subtasks.append(placeholder)
        do {
            let created = try await client.createTask(projectID: task.projectID, title: title)
            try await client.setTaskStructure(created.id, parentTaskID: task.id)
            newSubtasks.removeAll { $0.id == placeholder.id }
            subtasks.removeAll { $0.id == placeholder.id || $0.id == created.id }
            app.apply(created)
            subtasks.append(created)
            return true
        } catch {
            newSubtasks.removeAll { $0.id == placeholder.id }
            subtasks.removeAll { $0.id == placeholder.id }
            await app.refuse(error, entry: title)
            return false
        }
    }

    func toggleSubtask(_ sub: TodoTask, _ app: AppModel) async {
        guard sub.version > 0, subtaskStatus[sub.id] == nil else { return }
        let status: TaskStatus = sub.isDone ? .open : .done
        func show(_ value: TodoTask) { if let i = subtasks.firstIndex(where: { $0.id == value.id }) { subtasks[i] = value } }
        subtaskStatus[sub.id] = status.rawValue
        show(sub.with(status: status.rawValue))
        let updated = await app.updateTask(sub, TaskUpdate(status: status))
        subtaskStatus[sub.id] = nil
        if let updated { show(updated) }
        else {
            show(sub)
            if app.noticeKey != nil { app.noticeSubject = sub.title }
        }
    }

    /// Detail and the task chat load side by side.
    func load(_ app: AppModel, meta: TaskMeta? = nil) async {
        await loadDetail(app, meta: meta)
        ready = true
    }

    private func loadDetail(_ app: AppModel, meta: TaskMeta?) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in await self?.refreshLive(app) }
        // The text fields come from the local store (optimistic, works offline). Planning and labels fall back to the
        // cached values plus the unsent outbox edits; chat, activity and attachments stay empty while offline.
        let local = app.tasks.first { $0.id == task.id }
        if let local { task = local }
        await showRemembered(app)
        // Never opened: labels and planning are known from the sync feed, so they stand before the first answer.
        if !ready { offlineFallback(app, meta) }
        chat.onChange = { [weak self] in
            guard let self, let items = try? await client.activity(taskID: self.task.id, limit: 30).items else { return }
            if self.activity != items { self.activity = items }
        }
        // First what decides where things stand (six requests, as many as HTTP/1.1 has connections); the history, the
        // labels and the chat follow, below or in place.
        var chatStarted = false
        do {
            async let p = client.planning(taskID: task.id)
            async let f = client.attachments(taskID: task.id)
            async let agent = loadSubtasks(app)
            async let links: Void = loadLinks(app)
            async let pipe: Void = loadPipeline(app)
            let planned = try await p
            // Keep queued (not yet confirmed) edits visible instead of the older server state.
            task = (app.pendingChanges > 0 ? app.tasks.first { $0.id == task.id } : nil) ?? planned.task
            planning = app.outboxSnapshot.planning[task.id] ?? planned.planning
            attachments = try await f
            app.warmThumbnails(attachments, named: context?.review?.namedAttachmentIDs ?? [])
            _ = await (agent, links, pipe)
            ready = true  // the chat below has its own loading state
            chatStarted = true
            async let chatLoad: Void = chat.load(app)
            async let a = client.activity(taskID: task.id, limit: 30)
            async let l = client.labels(taskID: task.id)
            async let al = client.labels()
            activity = try await a.items
            allLabels = LabelEditing.applying(app.outboxSnapshot, to: try await al.items)
            labels = Self.applyOutbox(try await l.items, task: task.id, known: allLabels, app.outboxSnapshot)
            loaded = true
            await loadStartBindings(app)
            await chatLoad
        } catch APIError.transport {
            offlineFallback(app, meta)
        } catch { await app.handle(error) }
        if !chatStarted { await chat.load(app) }
    }

    /// What was shown last for this card, right away; the fresh answers below then replace only what changed.
    private func showRemembered(_ app: AppModel) async {
        guard !loaded, !ready, let old = app.rememberedClient else { return }
        // Read side by side: one after the other, each read waits for its turn on the busy main actor.
        async let p = try? old.planning(taskID: task.id)
        async let a = try? old.activity(taskID: task.id, limit: 30)
        async let f = try? old.attachments(taskID: task.id)
        async let al = try? old.labels()
        async let l = try? old.labels(taskID: task.id)
        if let planned = await p { planning = app.outboxSnapshot.planning[task.id] ?? planned.planning }
        if let items = await a?.items { activity = items }
        let files = await f
        if let files { attachments = files }
        if let all = await al?.items { allLabels = LabelEditing.applying(app.outboxSnapshot, to: all) }
        if let own = await l?.items { labels = Self.applyOutbox(own, task: task.id, known: allLabels, app.outboxSnapshot) }
        let known = await loadSubtasks(app, client: old)
        await loadLinks(app, client: old)
        await loadPipeline(app, client: old)
        if files != nil, known { ready = true; app.warmThumbnails(attachments, named: context?.review?.namedAttachmentIDs ?? []) }
    }

    /// Live refresh: only what others change behind the user's back (activity, attachments, subtasks), and only if it
    /// differs. Title, description and planning are never touched, so editing is not disturbed. The chats refresh
    /// themselves (`ConversationModel` subscribes on its own).
    func refreshLive(_ app: AppModel) async {
        guard loaded, let client = app.client else { return }
        async let a = client.activity(taskID: task.id, limit: 30)
        async let f = client.attachments(taskID: task.id)
        guard let activity = try? await a.items, let attachments = try? await f else { return }
        if self.activity != activity { self.activity = activity }
        if self.attachments != attachments { self.attachments = attachments }
        if let context = try? await client.taskContext(task.id) {
            take(subtasks: context.subtasks, app)
            if self.context != context { self.context = context }
            take(criteria: context.criteria)
            app.restoreReviewUndo(from: context.review)
        }
        await loadLinks(app)
        await loadPipeline(app)
    }

    /// Offline: show the cached planning/labels with the unsent edits on top.
    private func offlineFallback(_ app: AppModel, _ meta: TaskMeta?) {
        if let cached = app.outboxSnapshot.planning[task.id] ?? meta?.planning(for: task.id) { planning = cached }
        if let meta {
            allLabels = meta.allLabels
            labels = meta.labels(for: task.id)
        }
    }

    static func applyOutbox(_ confirmed: [TaskLabel], task: UUID, known: [TaskLabel], _ outbox: OutboxSnapshot) -> [TaskLabel] {
        var list = LabelEditing.applying(outbox, to: confirmed)
        if let removed = outbox.labelRemoves[task] { list.removeAll { removed.contains($0.id) } }
        for id in outbox.labelAdds[task] ?? [] where !list.contains(where: { $0.id == id }) {
            if let l = known.first(where: { $0.id == id }) ?? outbox.newLabels.first(where: { $0.id == id }) { list.append(l) }
        }
        for name in outbox.namedAdds[task] ?? [] where !list.contains(where: { $0.name.lowercased() == name.lowercased() }) {
            list.append(known.first { $0.name.lowercased() == name.lowercased() } ?? TaskMeta.placeholder(name))
        }
        return list
    }

    /// Queues the edited planning (works offline); the outbox replays it and the task version follows via `apply`.
    func savePlanning(_ app: AppModel) async {
        await app.savePlanning(taskID: task.id, planning)
    }

    /// Called after the asynchronous initial load; each edited field keeps its draft and original version.
    func initialText(title: String, description: String, initialTitle: String, initialDescription: String) -> (title: String, description: String) {
        let titleEdited = title != initialTitle, descriptionEdited = description != initialDescription
        if !titleEdited && !descriptionEdited { textBase = task }
        textBase = TodoTask(id: textBase.id, projectID: textBase.projectID,
                            title: titleEdited ? textBase.title : task.title,
                            description: descriptionEdited ? textBase.description : task.description,
                            status: textBase.status, version: textBase.version,
                            columnID: textBase.columnID, boardPosition: textBase.boardPosition,
                            createdAt: textBase.createdAt, updatedAt: textBase.updatedAt,
                            assigneeID: textBase.assigneeID, assigneeName: textBase.assigneeName)
        return (titleEdited ? title : task.title, descriptionEdited ? description : task.description)
    }

    func textUpdate(title: String, description: String) -> TaskUpdate {
        TaskUpdate(title: title != textBase.title ? title : nil,
                   description: description != textBase.description ? description : nil)
    }

    func saveText(title: String, description: String, _ app: AppModel) async {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let update = textUpdate(title: title, description: description)
        guard !title.isEmpty, update.title != nil || update.description != nil else { return }
        if let updated = await app.updateTask(textBase, update) { task = updated; textBase = updated }
    }

    // MARK: Responsibility ("Zuständig", card E9300901)

    /// The responsible person as the newest reading of the card has it; the name only comes with REST answers.
    func responsible(in app: AppModel) -> (id: UUID?, name: String?) {
        if let pending = app.pendingAssignees[task.id] { return (pending, nil) }
        return responsible
    }

    var responsible: (id: UUID?, name: String?) {
        let read = context?.task
        let newest = read.flatMap { $0.version >= task.version ? $0 : nil } ?? task
        return (newest.assigneeID, newest.assigneeName ?? (read?.assigneeID == newest.assigneeID ? read?.assigneeName : nil))
    }

    /// Runs only over the assignee route. Unsent edits go first: assigning raises the version on the server.
    func assign(to person: UUID?, title: String, description: String, _ app: AppModel) async {
        guard let client = app.client, person != responsible(in: app).id else { return }
        let id = task.id, before = task.assigneeID
        app.pendingAssignees[id] = .some(person)
        func show(_ assignee: UUID?) {
            if let i = app.tasks.firstIndex(where: { $0.id == id }) { app.tasks[i] = app.tasks[i].with(assignee: assignee) }
        }
        show(person)
        let previous = assignChain
        let chain = Task {
            await previous?.value
            await saveText(title: title, description: description, app)
            for attempt in 0..<4 {
                if attempt > 0 { try? await Task.sleep(for: .milliseconds(500)) }
                await app.syncNow()
                if app.pendingChanges == 0 { break }
            }
            // A later tap has replaced this choice on screen; only its answer may end the pending state.
            var refusal: Error?
            do {
                let updated = try await client.setTaskAssignee(id, to: person)
                if app.pendingAssignees[id] == .some(person) { app.pendingAssignees[id] = nil }
                await app.accept(updated)
                task = updated; textBase = updated
                Haptics.success()
            } catch {
                refusal = error
                if app.pendingAssignees[id] == .some(person) { app.pendingAssignees[id] = nil; show(before) }
            }
            if let refusal { await app.refuse(refusal, entry: task.title) }
            await loadSubtasks(app)
            await app.refreshCommandSummary()
        }
        assignChain = chain
        await chain.value
    }

    func setStatus(_ status: TaskStatus, _ app: AppModel) async {
        guard status.rawValue != task.status else { return }
        let before = task
        task = before.with(status: status.rawValue)
        if let updated = await app.updateTask(before, TaskUpdate(status: status)) { task = updated }
        else {
            task = before
            if app.noticeKey != nil { app.noticeSubject = before.title }
        }
    }

    func toggleLabel(_ label: TaskLabel, _ app: AppModel) async {
        let enabled = !labels.contains(where: { $0.id == label.id })
        if enabled { labels.append(label) } else { labels.removeAll { $0.id == label.id } }
        await app.setLabel(label, on: task.id, enabled: enabled)
    }

    func createLabel(_ name: String, _ app: AppModel) async {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let known = allLabels.first { $0.name.lowercased() == name.lowercased() }
        let label = known ?? TaskMeta.placeholder(name)
        if !labels.contains(where: { $0.id == label.id }) { labels.append(label) }
        await app.addLabel(named: name, to: task.id, known: allLabels)
    }
}

struct TaskDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(TaskMeta.self) private var meta
    @Environment(\.dismiss) private var dismiss
    @State private var model: TaskDetailModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var title: String
    @State private var text: String
    @State private var newLabel = ""
    @State private var newSubtask = ""
    @State private var pickingDate = false
    @State private var showActivity = false
    @State private var pendingDelete: PendingDelete?
    /// The push asked for a question or review that is answered, withdrawn or replaced meanwhile.
    @State private var focusClosed = false
    /// Width of the icon column of property rows; reminder chips and the new-label field align to it.
    @ScaledMetric(relativeTo: .body) private var iconSide: CGFloat = 26

    init(task: TodoTask) {
        _model = State(initialValue: TaskDetailModel(task: task))
        _title = State(initialValue: task.title)
        _text = State(initialValue: task.description)
    }

    private var statusBinding: Binding<TaskStatus> {
        Binding(
            get: { TaskStatus(rawValue: model.task.status) ?? .open },
            set: { s in Task { await model.setStatus(s, app) } })
    }

    @ViewBuilder private func statusLabel(_ s: TaskStatus) -> some View {
        switch s {
        case .open: Text("status.open")
        case .inProgress: Text("status.in_progress")
        case .inReview: Text("status.in_review")
        case .done: Text("status.done")
        }
    }

    private func priorityLabel(_ p: Int) -> Text { Text(TaskRow.priorityName(p)) }

    private var project: Project? { app.projects.first { $0.id == model.task.projectID } }
    private var management: Bool { app.mode(for: model.task.projectID) == .management }

    private func executionState(_ pipeline: TaskPipeline) -> PipelineCard.Execution {
        PipelineCard.Execution(
            section: pipeline.executionSection(bindings: model.startBindings, mayStart: model.mayStart),
            bindings: model.startBindings, bindingID: $model.bindingID, mayStart: model.mayStart, canEdit: model.canEdit,
            acting: model.executionActing, retrying: model.retrying, confirming: model.readGuard.confirming, feedback: model.executionFeedback, feedbackStep: model.feedbackStep,
            reviewPending: model.context?.review?.state == "pending",
            onAct: { action in
                Task {
                    switch action {
                    case .start: await model.startExecution(app)
                    case .continue: await model.continueExecution(app)
                    case .stop: await model.stopExecution(app)
                    }
                }
            },
            onRetry: { step in Task { await model.retry(step, app) } })
    }

    var body: some View {
        ScrollViewReader { proxy in
            detail
                // Cold (opened by the tap) and warm (this card already open): read the card again, then say if it is gone.
                .task(id: focusRequest) {
                    focusClosed = false
                    guard focusRequest != nil else { return }
                    // Offline there is no fresh reading: nothing to claim.
                    if await model.loadSubtasks(app), !Task.isCancelled { focusClosed = focusRequest?.focus != .chat && focused == nil }
                    if focusRequest?.focus == .chat {
                        await untilReady()
                        try? await Task.sleep(for: .milliseconds(500)) // the sheet is up and the card is laid out
                        if !Task.isCancelled { withAnimation { proxy.scrollTo(Self.chatAnchor, anchor: .top) } }
                    }
                }
                .task(id: focused) {
                    guard let focused else { return }
                    await untilReady()
                    try? await Task.sleep(for: .milliseconds(500)) // the sheet is up and the card is laid out
                    if !Task.isCancelled { withAnimation { proxy.scrollTo(AgentContextCard.anchor(focused), anchor: .top) } }
                }
        }
    }

    /// Kept in the app model until the card is closed, so a rebuild of this view (tab change under the sheet, text size)
    /// does not lose the target.
    private var focusRequest: AppModel.CardFocusRequest? { app.cardFocus.flatMap { $0.taskID == model.task.id ? $0 : nil } }

    /// Question or review a push or "Für mich" asked for (outlined).
    private var focused: UUID? {
        guard let request = focusRequest, let context = model.context else { return nil }
        return switch request.focus {
        // A link can name a question that is answered by now: outline that one, not another open one.
        case .question(let id): context.questions.first { $0.isOpen && (id == nil || $0.id == id) }?.id
            ?? context.answeredQuestions.first { $0.id == id }?.id
        case .review(let id): context.review.flatMap { id == nil || $0.id == id ? $0.id : nil }
        case .chat: nil
        }
    }

    /// Open questions and a pending review can be answered here whatever the project mode.
    private func needsAnAnswer(_ context: TaskContext) -> Bool {
        context.questions.contains(where: \.isOpen) || context.review?.isPending == true
    }

    private static let chatAnchor = "card.chat"

    /// The scroll targets appear with the loaded card.
    private func untilReady() async {
        while !model.ready, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// Agent work sits above the short detail: showing that first and pushing it down later would jump.
    private var awaitsAgentWork: Bool { !model.ready && (management || meta.agentState(for: model.task) != nil) }

    private var detail: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.l) {
                header
                if focusClosed {
                    Label("push.card.closed", systemImage: "checkmark.circle")
                        .font(.subheadline).foregroundStyle(Color.textSecondary)
                        .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
                        .cardSurface()
                        .accessibilityIdentifier("card.closed")
                }
                if !awaitsAgentWork {
                    // Classic projects keep the short detail, except for a review with variants (the default for new projects is
                    // classic; the choice must be reachable from the card and the chosen variant stays visible afterwards).
                    if let context = model.context, AgentContextCard.hasContent(context),
                       management || context.review.map({ !$0.variants.isEmpty }) == true || needsAnAnswer(context) || !context.answeredQuestions.isEmpty || focused != nil {
                        AgentContextCard(context: context,
                                         onAnswer: { q, text in Task { await model.answer(q, with: text, app) } },
                                         onDecide: { d, note in Task { await model.decide(d, note: note, app) } },
                                         onChoose: { variantID in Task { await model.decide(.accept, note: nil, variantID: variantID, app) } },
                                         focused: focused,
                                         taskTitle: model.task.title,
                                         onHandOver: { await model.loadSubtasks(app) })
                    }
                    if model.pipelineDetail(management: management) != .none, let pipeline = model.pipeline {
                        PipelineCard(pipeline: pipeline, busy: model.pipelineBusy, execution: executionState(pipeline),
                                     startOnly: model.pipelineDetail(management: management) == .startOnly) { d, comment in
                            Task { await model.decidePlan(d, comment: comment, app) }
                        }
                    }
                    // Classic projects keep the short to-do detail; criteria still show once a card has some.
                    if model.loaded || model.ready, management || !model.criteria.isEmpty {
                        CriteriaCard(criteria: model.criteria, deleting: model.deletingCriteria,
                                     onAdd: { text in await model.addCriterion(text, app) },
                                     onToggle: { c in Task { await model.updateCriterion(c, completed: !c.completed, app) } },
                                     onEdit: { c, text in Task { await model.updateCriterion(c, text: text, app) } },
                                     onDelete: { c in Task { await model.deleteCriterion(c, app) } })
                    }
                    if management, !model.dependencies.isEmpty || model.milestone != nil {
                        PlanningLinksCard(dependencies: model.dependencies, milestone: model.milestone) { t in app.path = [app.tasks.first { $0.id == t.id } ?? t] }
                    }
                    propertiesCard
                    subtasksCard
                }
                if model.ready {
                    AttachmentsSection(taskID: model.task.id, attachments: $model.attachments, named: model.context?.review?.namedAttachmentIDs ?? [])
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardSurface()
                    ConversationView(model: model.chat, title: "chat.title.task")
                        .padding(Space.m)
                        .cardSurface()
                        .id(Self.chatAnchor)
                    activityCard
                } else {
                    SkeletonRows(count: 4)
                        .cardSurface()
                        .accessibilityIdentifier("card.loading")
                }
            }
            .padding(.top, Space.s).padding(.bottom, Space.xxl)
            .pageMargins()
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.canvas)
        .reviewUndoBar()
        .safeAreaInset(edge: .bottom, spacing: 0) { commentComposer }
        .navigationTitle("")
        .deleteConfirmation($pendingDelete) { app.path = []; dismiss() }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("done") { saveText(); app.path = []; dismiss() }.fontWeight(.semibold) }
            ToolbarItem(placement: .principal) { breadcrumb }
            if app.detailAsSheet { ToolbarItem(placement: .primaryAction) { AssistantButton() } }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { Task { await model.setStatus(model.task.isDone ? .open : .done, app) } } label: {
                        Label(model.task.isDone ? "task.markOpen" : "task.markDone", systemImage: "checkmark.circle")
                    }
                    Button(role: .destructive) {
                        pendingDelete = .task(model.task)
                    } label: { Label("task.delete", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(Text("project.more"))
            }
        }
        .task {
            restoreDrafts()
            let initialTitle = title, initialDescription = text
            await model.load(app, meta: meta)
            let merged = model.initialText(title: title, description: text, initialTitle: initialTitle, initialDescription: initialDescription)
            title = merged.title; text = merged.description
        }
        // While an execution runs, the runner's progress is read every few seconds (the live channel does not carry it).
        .task(id: model.pipeline?.execution.flatMap { $0.isActive ? $0.id : nil }) {
            guard model.pipeline?.execution?.isActive == true else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { break }
                await model.loadPipeline(app)
            }
        }
        .onChange(of: app.reviewUndoGeneration) { _, _ in Task { await model.loadSubtasks(app) } }
        // A queued change was refused: read the card's entry again, only that one has changed back.
        .onChange(of: app.rejectionCount) { Task { await model.load(app, meta: meta) } }
        .onChange(of: newSubtask) { _, new in keepDraft(\.subtask, new) }
        .onChange(of: newLabel) { _, new in keepDraft(\.label, new) }
        .onChange(of: model.chat.draft) { _, new in keepDraft(\.message, new) }
        .onAppear { model.restore(app) }
        .onDisappear {
            model.keep(app)
            saveText()
            // Closed (or another task opened) rather than rebuilt for a text size change: the open task is gone from the path.
            if app.path.last?.id != model.task.id {
                app.detailDrafts[model.task.id] = nil
                if app.cardFocus?.taskID == model.task.id { app.cardFocus = nil }
            }
        }
    }

    /// Unsent input survives the rebuild when a text size change swaps inspector and sheet (see `AppModel.DetailDraft`).
    private func keepDraft(_ field: WritableKeyPath<AppModel.DetailDraft, String>, _ value: String) {
        var draft = app.detailDrafts[model.task.id] ?? AppModel.DetailDraft()
        draft[keyPath: field] = value
        app.detailDrafts[model.task.id] = draft.isEmpty ? nil : draft
    }

    private func restoreDrafts() {
        guard let draft = app.detailDrafts[model.task.id] else { return }
        newSubtask = draft.subtask; newLabel = draft.label; model.chat.draft = draft.message
    }

    private var breadcrumb: some View {
        Menu {
            ForEach(app.projects) { p in
                Button { moveTask(to: p.id) } label: { Label(p.name, systemImage: p.id == model.task.projectID ? "checkmark" : "number") }
            }
        } label: {
            HStack(spacing: Space.xs) {
                ProjectDot(id: model.task.projectID, size: 8)
                Text(verbatim: project?.name ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Color.textSecondary)
            }
            .foregroundStyle(Color.primary)
            .tapTarget()
        }
    }

    // MARK: header (checkbox, title, description)

    private var header: some View {
        // Always side by side (like TaskRow): the checkbox keeps its 44 pt target without negative padding and the
        // title wraps next to it at accessibility sizes instead of leaving a lone circle above.
        HStack(alignment: .top, spacing: Space.xs) {
            TaskCheckbox(checked: model.task.isDone, priority: model.planning.priority, size: 28) {
                Task { await model.setStatus(model.task.isDone ? .open : .done, app) }
                Haptics.success()
            }
            VStack(alignment: .leading, spacing: Space.s) {
                TextField(accessible: "task.title", text: $title, axis: .vertical)
                    .font(.detailTitle)
                    .strikethrough(model.task.isDone)
                    .foregroundStyle(model.task.isDone ? Color.textSecondary : Color.primary)
                    .onSubmit(saveText)
                    .accessibilityIdentifier("task.title")
                HStack(alignment: .top, spacing: Space.s) {
                    Image(systemName: "text.alignleft").font(.footnote).foregroundStyle(Color.textSecondary).padding(.top, Space.xs)
                    TextField(accessible: "task.description", text: $text, axis: .vertical)
                        .font(.body).foregroundStyle(Color.textSecondary).lineLimit(1...12)
                        .accessibilityIdentifier("task.description")
                }
                AdaptiveStack(spacing: Space.s) {
                    // With a question or review on the card, "erstellt" would read like theirs: name the task (PWA, card 330C57F8 B3).
                    let ofTask = model.context?.namesTaskTimes == true
                    AuditTimeText(date: model.context?.task.createdAt ?? model.task.createdAt, label: ofTask ? "time.taskCreated" : "time.created", identifier: "audit.created")
                    AuditTimeText(date: model.context?.task.updatedAt ?? model.task.updatedAt, label: ofTask ? "time.taskUpdated" : "time.updated", identifier: "audit.updated")
                }
                .font(.caption).foregroundStyle(Color.textSecondary)
            }
        }
    }

    // MARK: properties

    private var propertiesCard: some View {
        VStack(spacing: 0) {
            if app.directory.supported {
                assigneeRow
                divider
            }
            dueRow
            if pickingDate { datePickerRow }
            divider
            repeatRow
            if let rule = model.planning.recurrence { recurrenceDetails(rule) }
            divider
            reminderRow
            divider
            priorityRow
            divider
            labelsRow
            divider
            statusRow
        }
        .padding(.horizontal, Space.m)
        .cardSurface()
    }

    private var divider: some View { Divider().padding(.leading, iconSide + Space.m) }

    private func propertyRow<Value: View>(_ icon: String, _ tint: Color, _ label: LocalizedStringKey, @ViewBuilder value: () -> Value) -> some View {
        // From the accessibility sizes the value moves below the label, but only when label and value do not fit on one
        // line (wide iPad inspector / Mac keep them side by side instead of a tall stack).
        let stacked = typeSize.isAccessibilitySize
        let head = HStack(spacing: Space.m) {
            IconTile(symbol: icon, tint: tint, size: 26)
            Text(label).foregroundStyle(Color.primary)
        }
        let valueView = value().foregroundStyle(Color.textSecondary).tapTarget()
        return Group {
            if stacked {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.m) { head; Spacer(minLength: Space.s); valueView.multilineTextAlignment(.trailing) }
                    VStack(alignment: .leading, spacing: Space.xs) {
                        head
                        valueView.multilineTextAlignment(.leading).padding(.leading, iconSide + Space.m)
                    }
                }
            } else {
                HStack(spacing: Space.m) { head; Spacer(minLength: Space.s); valueView.multilineTextAlignment(.trailing) }
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, stacked ? Space.s : 0)
        .contentShape(Rectangle())
    }

    /// "Zuständig": the person or "Niemand"; a choice for whoever may edit the project, text for everybody else.
    private var assigneeRow: some View {
        let current = model.responsible(in: app)
        let projectID = model.task.projectID
        let name = current.id.map { app.directory.label($0, serverName: current.name, projectID: projectID, me: app.user) }
            ?? String(localized: "assign.nobody")
        return propertyRow("person.fill", .tileTeal, "assign.field") {
            if app.directory.mayAssign(projectID) {
                Menu {
                    Button { assign(nil) } label: { checked("assign.nobody", current.id == nil) }
                    ForEach(app.directory.people(projectID).candidates(for: .task)) { person in
                        Button { assign(person.userID) } label: {
                            if person.userID == current.id { Label { Text(verbatim: person.displayName) } icon: { Image(systemName: "checkmark") } }
                            else { Text(verbatim: person.displayName) }
                        }
                    }
                } label: { Text(verbatim: name).fontWeight(current.id == nil ? .regular : .medium) }
                .accessibilityIdentifier("assign.field")
            } else {
                Text(verbatim: name).accessibilityIdentifier("assign.field")
            }
        }
        .task(id: projectID) { await app.directory.load(projectID, app) }
    }

    @ViewBuilder private func checked(_ key: LocalizedStringKey, _ on: Bool) -> some View {
        if on { Label(key, systemImage: "checkmark") } else { Text(key) }
    }

    private func assign(_ person: UUID?) {
        Task { await model.assign(to: person, title: title, description: text, app) }
    }

    private var dueRow: some View {
        let due = model.planning.dueAt
        return propertyRow("calendar", .tileGreen, "task.due") {
            Menu {
                ForEach(DuePreset.allCases) { preset in
                    Button { setDue(preset.date) } label: { Label(preset.title, systemImage: preset.icon) }
                }
                Button { if model.planning.dueAt == nil { setDue(DueFormat.tomorrow()) }; withAnimation { pickingDate.toggle() } } label: { Label("due.pick", systemImage: "calendar") }
                if due != nil { Button(role: .destructive) { pickingDate = false; setDue(nil) } label: { Label("due.none", systemImage: "xmark") } }
            } label: {
                if let due {
                    Text(verbatim: DueFormat.text(due)).fontWeight(.medium).foregroundStyle(DueFormat.style(due).color)
                } else {
                    Text("due.none")
                }
            }
        }
    }

    private var datePickerRow: some View {
        DatePicker("", selection: Binding(get: { model.planning.dueAt ?? DueFormat.tomorrow() }, set: { setDue($0) }),
                   displayedComponents: [.date, .hourAndMinute])
            .datePickerStyle(.graphical).labelsHidden()
    }

    private var repeatRow: some View {
        let rule = model.planning.recurrence
        return propertyRow("arrow.triangle.2.circlepath", .tileTeal, "task.repeat") {
            Menu {
                Button { setRecurrence(nil) } label: { Label("repeat.none", systemImage: rule == nil ? "checkmark" : "xmark") }
                ForEach(RecurrenceRule.Frequency.allCases, id: \.self) { f in
                    Button { setRecurrence(f) } label: { Label(Self.repeatKey(f), systemImage: rule?.frequency == f ? "checkmark" : "repeat") }
                }
            } label: {
                if let rule { Text(verbatim: RepeatText.text(rule)).fontWeight(.medium) } else { Text("repeat.none") }
            }
            .accessibilityIdentifier("task.repeat.menu")
        }
    }

    /// The parts of a rule that depend on it: weekdays (weekly), day of the month (monthly) and what it counts from.
    @ViewBuilder private func recurrenceDetails(_ rule: RecurrenceRule) -> some View {
        if rule.frequency == .weekly {
            WeekdayPicker(selected: Set(rule.weekdays ?? [])) { day in editRule { $0.toggle(weekday: day) } }
                .padding(.bottom, Space.s)
        }
        if rule.frequency == .monthly {
            divider
            monthDayRow(rule)
        }
        divider
        basisRow(rule)
    }

    private func monthDayRow(_ rule: RecurrenceRule) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            propertyRow("calendar.circle", .tileTeal, "task.repeat.monthDay") {
                Menu {
                    Picker("task.repeat.monthDay", selection: Binding(get: { rule.monthDay }, set: { day in editRule { $0.set(monthDay: day) } })) {
                        Text("repeat.monthDay.due").tag(Int?.none)
                        ForEach(1...31, id: \.self) { day in Text(verbatim: "\(day).").tag(Int?.some(day)) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } label: {
                    if let day = rule.monthDay { Text(verbatim: "\(day).").fontWeight(.medium) } else { Text("repeat.monthDay.due") }
                }
                .accessibilityIdentifier("task.repeat.monthDay")
            }
            // Not every month has these days.
            if let day = rule.monthDay, day > 28 {
                Text("repeat.monthDay.hint").font(.caption).foregroundStyle(Color.textSecondary)
                    .padding(.leading, iconSide + Space.m).padding(.bottom, Space.s)
                    .accessibilityIdentifier("task.repeat.monthEnd")
            }
        }
    }

    private func basisRow(_ rule: RecurrenceRule) -> some View {
        let basis = rule.basis ?? .due
        return propertyRow("arrow.turn.down.right", .tileTeal, "task.repeat.basis") {
            Menu {
                ForEach([RecurrenceRule.Basis.due, .completion], id: \.self) { b in
                    Button { editRule { $0.set(basis: b) } } label: { Label(Self.basisKey(b), systemImage: basis == b ? "checkmark" : "calendar") }
                }
            } label: {
                // A value from a newer server is shown as it is (and kept until another one is picked).
                if basis == .due || basis == .completion { Text(Self.basisKey(basis)).fontWeight(.medium) } else { Text(verbatim: basis.rawValue) }
            }
            .accessibilityIdentifier("task.repeat.basis")
        }
    }

    private static func basisKey(_ basis: RecurrenceRule.Basis) -> LocalizedStringKey {
        basis == .completion ? "repeat.basis.completion" : "repeat.basis.due"
    }

    private static func repeatKey(_ f: RecurrenceRule.Frequency) -> LocalizedStringKey {
        switch f { case .daily: "repeat.daily"; case .weekly: "repeat.weekly"; case .monthly: "repeat.monthly" }
    }

    private var reminderRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            propertyRow("bell.fill", .tilePurple, "task.reminders") {
                Menu {
                    if let due = model.planning.dueAt {
                        Button { addReminder(due) } label: { Label("reminder.atDue", systemImage: "bell") }
                        Button { addReminder(due.addingTimeInterval(-1800)) } label: { Label("reminder.30min", systemImage: "bell") }
                        Button { addReminder(due.addingTimeInterval(-3600)) } label: { Label("reminder.1h", systemImage: "bell") }
                        Button { addReminder(due.addingTimeInterval(-86400)) } label: { Label("reminder.1d", systemImage: "bell") }
                    } else {
                        Button { addReminder(Date().addingTimeInterval(3600)) } label: { Label("reminder.inOneHour", systemImage: "bell") }
                        Button { addReminder(DueFormat.tomorrow()) } label: { Label("reminder.tomorrowMorning", systemImage: "bell") }
                    }
                } label: { Text(model.planning.reminders.isEmpty ? LocalizedStringKey("reminder.add") : "reminder.addMore") }
            }
            if !model.planning.reminders.isEmpty {
                AdaptiveStack(spacing: Space.s) {
                    // The server accepts the same time twice (web, MCP); numbered keys keep both chips.
                    ForEach(model.planning.reminders.uniquelyKeyed { "\($0.timeIntervalSince1970)" }) { keyed in
                        let r = keyed.item
                        Button { removeReminder(r) } label: {
                            HStack(spacing: Space.xs) {
                                Image(systemName: "bell.fill").font(.caption2)
                                Text(verbatim: DueFormat.text(r))
                                Image(systemName: "xmark").font(.caption2.weight(.bold))
                            }
                            .font(.caption.weight(.medium)).foregroundStyle(Color.chipPurple)
                            .padding(.horizontal, Space.m).padding(.vertical, Space.s).background(Color.chipPurple.opacity(0.10), in: Capsule())
                            // Chip is padded to ~34 pt; tapTarget only tops up the last few points, so no tall empty band below it.
                            .tapTarget()
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, iconSide + Space.m)
            }
        }
    }

    private var priorityRow: some View {
        let p = model.planning.priority
        return propertyRow("flag.fill", Color.priority(p == 0 ? 3 : p), "task.priority") {
            Menu {
                ForEach([3, 2, 1, 0], id: \.self) { v in
                    Button { setPriority(v) } label: { Label { priorityLabel(v) } icon: { Image(systemName: v == p ? "checkmark" : "flag.fill") } }
                }
            } label: {
                HStack(spacing: Space.xs) {
                    Circle().fill(Color.priority(p)).scaledSquare(9, relativeTo: .subheadline)
                    priorityLabel(p).fontWeight(.medium)
                }
            }
            .tint(.primary)
            .accessibilityIdentifier("task.priority.menu")
        }
    }

    private var labelsRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            propertyRow("tag.fill", .tileOrange, "task.labels") {
                Menu {
                    ForEach(model.allLabels) { l in
                        Button { Task { await model.toggleLabel(l, app); await meta.refresh(app) } } label: {
                            Label(l.name, systemImage: model.labels.contains(where: { $0.id == l.id }) ? "checkmark" : "tag")
                        }
                    }
                } label: {
                    if model.labels.isEmpty { Text("label.add") } else {
                        AdaptiveStack(spacing: Space.xs) { ForEach(model.labels) { LabelChip(name: $0.name) } }
                    }
                }
            }
            TextField(accessible: "label.new", text: $newLabel).font(.footnote).accessibilityIdentifier("label.new").onSubmit {
                let name = newLabel; newLabel = ""
                Task { await model.createLabel(name, app); await meta.refresh(app) }
            }
            .padding(.leading, iconSide + Space.m).padding(.bottom, Space.s)
        }
    }

    private var statusRow: some View {
        propertyRow("circle.dotted.circle", .tileBlue, "task.status") {
            Picker("task.status", selection: statusBinding) {
                ForEach(TaskStatus.allCases, id: \.self) { statusLabel($0).tag($0) }
            }
            .labelsHidden().tint(.primary)
        }
    }

    // MARK: subtasks

    private var subtasksCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("task.subtasks").font(.sectionTitle)
                if !model.subtasks.isEmpty {
                    Text(verbatim: "\(model.subtasks.filter(\.isDone).count)/\(model.subtasks.count)").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                }
                Spacer()
            }
            .padding(.bottom, Space.xs)
            if !model.subtasks.isEmpty {
                ProgressView(value: Double(model.subtasks.filter(\.isDone).count), total: Double(model.subtasks.count))
                    .tint(Color.tileGreen).padding(.bottom, Space.xs)
            }
            ForEach(model.subtasks) { sub in
                HStack(spacing: Space.xs) {
                    TaskCheckbox(checked: sub.isDone, priority: 0, size: 20) { Haptics.check(); Task { await model.toggleSubtask(sub, app) } }
                        .accessibilityIdentifier("subtask.check")
                    Text(verbatim: sub.title).font(.subheadline).strikethrough(sub.isDone)
                        .foregroundStyle(sub.isDone ? Color.textSecondary : Color.primary)
                    Spacer()
                }
            }
            HStack(spacing: Space.s) {
                Image(systemName: "plus").font(.footnote.weight(.semibold)).foregroundStyle(Color.brandText).scaledSquare(24, relativeTo: .footnote)
                TextField(accessible: "subtask.add", text: $newSubtask).font(.subheadline).submitLabel(.done).accessibilityIdentifier("subtask.add").onSubmit {
                    let t = newSubtask; newSubtask = ""
                    Task {
                        if await !model.addSubtask(t, app) { newSubtask = newSubtask.isEmpty ? t : t + " " + newSubtask }
                        await meta.refresh(app)
                    }
                }
            }
            .padding(.vertical, Space.xs)
        }
        .padding(Space.m)
        .cardSurface()
    }

    // MARK: comments / activity

    private var commentComposer: some View {
        ChatComposer(model: model.chat)
            .padding(.vertical, Space.s)
            .pageMargins()
            .readableWidth()
            .frame(maxWidth: .infinity)
            .background(.bar)
    }

    @ViewBuilder private var activityCard: some View {
        if !model.activity.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                Button { withAnimation { showActivity.toggle() } } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).rotationEffect(.degrees(showActivity ? 90 : 0))
                        Text("task.activity").font(.sectionTitle)
                        Text(verbatim: String(model.activity.count)).font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                        Spacer()
                    }
                    .tapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityValue(Text(showActivity ? "now.block.expanded" : "now.block.collapsed"))
                if showActivity {
                    ForEach(model.activity) { a in
                        HStack(alignment: .top, spacing: Space.s) {
                            Circle().fill(Color.hairline).scaledSquare(7, relativeTo: .footnote).padding(.top, Space.xs)
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                activityText(a.kind).font(.footnote)
                                HStack {
                                    if let name = a.actorName { Text(verbatim: name) }
                                    if let at = a.createdAt { Text(at, format: .dateTime.day().month().hour().minute()) }
                                }.font(.caption2).foregroundStyle(Color.textSecondary)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: actions

    private func setDue(_ date: Date?) {
        Haptics.select()
        model.planning.dueAt = date
        if date == nil { model.planning.recurrence = nil; model.planning.reminders = [] }
        Task { await model.savePlanning(app); await meta.refresh(app) }
    }

    private func setPriority(_ p: Int) {
        Haptics.select()
        model.planning.priority = p
        Task { await model.savePlanning(app); await meta.refresh(app) }
    }

    private func setRecurrence(_ f: RecurrenceRule.Frequency?) {
        // An existing rule keeps what still fits the new frequency (end, basis, fields of newer servers).
        let rule = f.map { model.planning.recurrence?.changing(frequency: $0) ?? RecurrenceRule(frequency: $0) }
        guard rule != model.planning.recurrence else { return }
        Haptics.select()
        model.planning.recurrence = rule
        if f != nil, model.planning.dueAt == nil { model.planning.dueAt = DueFormat.today() }
        Task { await model.savePlanning(app); await meta.refresh(app) }
    }

    private func editRule(_ change: (inout RecurrenceRule) -> Void) {
        guard var rule = model.planning.recurrence else { return }
        change(&rule)
        guard rule != model.planning.recurrence else { return }
        Haptics.select()
        model.planning.recurrence = rule
        Task { await model.savePlanning(app); await meta.refresh(app) }
    }

    private func addReminder(_ date: Date) {
        Haptics.select()
        if !model.planning.reminders.contains(date) { model.planning.reminders.append(date) }
        model.planning.reminders.sort()
        Task { await model.savePlanning(app) }
    }

    private func removeReminder(_ date: Date) {
        model.planning.reminders.removeAll { $0 == date }
        Task { await model.savePlanning(app) }
    }

    private func moveTask(to projectID: UUID) {
        guard projectID != model.task.projectID, let client = app.client else { return }
        Task {
            do {
                model.task = try await client.updateTask(model.task.id, version: model.task.version, TaskUpdate(projectID: projectID))
                app.apply(model.task)
            } catch { await app.handle(error) }
        }
    }

    private func saveText() { Task { await model.saveText(title: title, description: text, app) } }
}

/// Literal keys so the string catalog resolves them; unknown kinds from newer servers show the raw kind.
@ViewBuilder func activityText(_ kind: String) -> some View {
    switch kind {
    case "task.created": Text("activity.task_created")
    case "task.updated": Text("activity.task_updated")
    case "task.status_changed": Text("activity.task_status_changed")
    case "task.moved": Text("activity.task_moved")
    case "task.planning_updated": Text("activity.task_planning_updated")
    case "comment.created": Text("activity.comment_created")
    case "comment.updated": Text("activity.comment_updated")
    case "comment.deleted": Text("activity.comment_deleted")
    case "agent.claimed": Text("activity.agent_claimed")
    case "agent.answered": Text("activity.agent_answered")
    case "agent.released": Text("activity.agent_released")
    case "criterion.created": Text("activity.criterion_created")
    case "criterion.updated": Text("activity.criterion_updated")
    case "criterion.deleted": Text("activity.criterion_deleted")
    case "plan.written": Text("activity.plan_written")
    case "plan.approved": Text("activity.plan_approved")
    case "plan.changes_requested": Text("activity.plan_changes_requested")
    case "pipeline.step": Text("activity.pipeline_step")
    case "pipeline.execution": Text("activity.pipeline_execution")
    default: Text(verbatim: kind)
    }
}

#if DEBUG
@MainActor private func detailPreview() -> some View {
    NavigationStack {
        TaskDetailView(task: TodoTask(id: UUID(), projectID: UUID(), title: "Quartalsbericht fertigstellen", description: "Zahlen aus dem Controlling einarbeiten."))
    }
    .environment(AppModel()).environment(TaskMeta())
}
#Preview("Task detail light") { detailPreview().preferredColorScheme(.light) }
#Preview("Task detail dark") { detailPreview().preferredColorScheme(.dark) }
#Preview("Task detail accessibility5") { detailPreview().dynamicTypeSize(.accessibility5) }
#endif
