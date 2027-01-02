import SwiftUI
import TodoCore

struct CommandSnapshot {
    let center: CommandCenter
    let questions: [Question]
}

/// State of one command-center screen: the whole account (`projectID == nil`) or one project including sub-projects.
/// The aggregate is computed by the server at request time (no sync feed), so the screen refetches on appear,
/// when the app returns to the foreground and on pull-to-refresh.
@MainActor @Observable
final class CommandCenterModel {
    enum Mode: String { case kanban, list }
    enum Section: String, CaseIterable { case overview, updates, questions, reviews }

    let projectID: UUID?
    private(set) var data: CommandCenter?
    private(set) var questions: [Question] = []
    /// What the overview filter needs besides the cards (project scope only): nil until the milestones arrived.
    private(set) var milestones: [MilestoneWithTasks]?
    private(set) var milestonesFailed = false
    /// nil until the list arrived once: then the menu says "loading" or "failed", never "no saved filters".
    private(set) var savedFilters: [SavedFilter]?
    private(set) var savedFiltersFailed = false
    private(set) var loading = false
    /// True when the server has no command-center endpoint (404): old backend.
    private(set) var unsupported = false
    private(set) var loadFailed = false
    /// Localization key of a transient problem, shown as an alert by the screen.
    var errorKey: String?
    /// Questions / tasks with a request in flight (disables their buttons).
    private(set) var busy: Set<UUID> = []

    var section: Section = .overview
    var mode: Mode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey) }
    }
    var sort: CommandCenterOptions.Sort = .attention
    private var loadedMode: Mode?
    /// Only the latest request is applied: an older answer never brings an answered question back.
    @ObservationIgnored private var sequence = 0

    static let modeKey = "pref.commandCenter.mode"

    init(projectID: UUID?) {
        self.projectID = projectID
        var initial = Self.storedMode
        #if DEBUG
        if let forced = ProcessInfo.processInfo.environment["TODO_DEBUG_CC_MODE"], let m = Mode(rawValue: forced) { initial = m }
        #endif
        mode = initial
        #if DEBUG
        if let forced = ProcessInfo.processInfo.environment["TODO_DEBUG_CC_SECTION"], let sec = Section(rawValue: forced) { section = sec }
        #endif
    }

    var summary: CommandSummary { data?.summary ?? CommandSummary() }
    var lanes: [CommandLaneColumn] { data?.lanes ?? [] }
    var items: [CommandCard] { data?.items ?? [] }
    var allCards: [CommandCard] { mode == .kanban ? lanes.flatMap(\.cards) : items }
    var updates: [CommandUpdate] { data?.updates ?? [] }
    var builds: [BuildGroup] { data?.builds ?? [] }
    var hasContent: Bool {
        guard let data else { return false }
        return !(data.lanes ?? []).allSatisfy { $0.cards.isEmpty } || !(data.items ?? []).isEmpty
    }

    static var storedMode: Mode { Mode(rawValue: UserDefaults.standard.string(forKey: modeKey) ?? "") ?? .kanban }

    private var options: CommandCenterOptions { Self.options(projectID: projectID, mode: mode, sort: sort) }

    static func options(projectID: UUID?, mode: Mode, sort: CommandCenterOptions.Sort) -> CommandCenterOptions {
        var o = CommandCenterOptions(projectID: projectID, view: mode == .kanban ? .kanban : .list)
        o.sort = sort
        if mode == .list { o.includeSubtasks = true; o.limit = 100 }
        // A project overview can be filtered on the device, so it asks for as many cards as the server hands out.
        if projectID != nil { o.laneLimit = 200; if mode == .list { o.limit = 200 } }
        o.updatesLimit = 30
        return o
    }

    // MARK: Loading

    /// Fills the screen before its first frame from what it showed last in this session: decoding the remembered answer
    /// takes a moment, long enough for a placeholder to flash on every visit.
    func seed(_ app: AppModel) {
        guard data == nil, let old = app.commandSnapshots[options] else { return }
        data = old.center; questions = old.questions; loadedMode = mode
    }

    func refresh(_ app: AppModel) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in
            // Not while a question is being answered; live refresh must not disturb input.
            if let self, self.busy.isEmpty { await self.refresh(app) }
        }
        sequence += 1
        let mine = sequence
        loading = true
        defer { if mine == sequence { loading = false } }
        if data == nil, let old = app.rememberedClient {
            if let c = try? await old.commandCenter(options), data == nil { data = c; loadedMode = mode }
            if questions.isEmpty, let q = try? await old.questions(projectID: projectID, state: .open, limit: 200) { questions = q }
            // The people list stays with the directory: it asks the server and must not hold the cards back.
            if let projectID, milestones == nil, let list = try? await old.milestones(projectID: projectID), milestones == nil { milestones = list }
            if projectID != nil, savedFilters == nil, let list = try? await old.savedFilters(), savedFilters == nil { savedFilters = list }
        }
        async let filterData: Void = refreshFilterData(app, client: client)
        let requestedAt = Date()
        do {
            async let center = client.commandCenter(options)
            async let open = client.questions(projectID: projectID, state: .open, limit: 200)
            let (c, q) = try await (center, open)
            guard mine == sequence else { return }
            app.reconcile(open: q.map(\.id), requestedAt: requestedAt)
            if data != c { data = c }
            if questions != q { questions = q }
            app.commandSnapshots[options] = .init(center: c, questions: q)
            if projectID == nil { app.commandSummary = c.summary; app.attentionStale = false }
            unsupported = false; loadFailed = false
            loadedMode = mode
        } catch APIError.notFound {
            // Either an old server or a project that is no longer visible.
            unsupported = true
        } catch APIError.unauthorized {
            await app.handle(APIError.unauthorized(reason: nil))
        } catch is CancellationError {
            // The screen went away (tab switch); it loads again when it appears.
        } catch {
            guard mine == sequence else { return }
            loadFailed = true
            if data == nil { errorKey = AppModel.key(for: error) }
        }
        await filterData
    }

    /// Milestones, saved filters and assignable people. A failure never hides the cards; the menus say what is missing.
    private func refreshFilterData(_ app: AppModel, client: APIClient) async {
        guard let projectID else { return }
        async let people: Void = app.directory.load(projectID, app)
        async let stored: Void = loadSavedFilters(client)
        do {
            let list = try await client.milestones(projectID: projectID)
            milestones = list; milestonesFailed = false
        } catch is CancellationError {
        } catch {
            if milestones == nil { milestonesFailed = true }
        }
        await stored
        await people
    }

    /// "Erneut versuchen" after the milestones could not be loaded: shows the loading state again.
    private func loadSavedFilters(_ client: APIClient) async {
        do {
            savedFilters = try await client.savedFilters(); savedFiltersFailed = false
        } catch is CancellationError {
        } catch {
            if savedFilters == nil { savedFiltersFailed = true }
        }
    }

    func retrySavedFilters(_ app: AppModel) async {
        guard let client = app.client else { return }
        savedFiltersFailed = false
        await loadSavedFilters(client)
    }

    func retryMilestones(_ app: AppModel) async {
        milestonesFailed = false
        await refresh(app)
    }

    // MARK: Saved filters

    func saveFilter(name: String, criteria: SavedFilterCriteria, _ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            let created = try await client.createFilter(name: name, criteria: criteria)
            Haptics.success()
            // Saved while the list had not arrived: fetch it, instead of showing the new one as the only one.
            if savedFilters == nil { await retrySavedFilters(app) } else { savedFilters?.append(created) }
        } catch is CancellationError {
        } catch {
            errorKey = AppModel.key(for: error)
        }
    }

    func deleteFilter(_ filter: SavedFilter, _ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            try await client.deleteFilter(filter.id)
            savedFilters?.removeAll { $0.id == filter.id }
        } catch APIError.notFound {
            savedFilters?.removeAll { $0.id == filter.id }
        } catch is CancellationError {
        } catch {
            errorKey = AppModel.key(for: error)
        }
    }

    /// Reloads when the layout (kanban/list) changed since the last fetch.
    func refreshIfModeChanged(_ app: AppModel) async {
        if loadedMode != nil, loadedMode != mode { await refresh(app) }
    }

    // MARK: Actions

    func answer(questionID: UUID, with text: String, _ app: AppModel) async {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client = app.client, !value.isEmpty, !busy.contains(questionID) else { return }
        busy.insert(questionID); defer { busy.remove(questionID) }
        app.sentAnswers[questionID] = value
        app.settle(questionID, as: .question)
        do {
            _ = try await client.answerQuestion(questionID, answer: value)
            Haptics.success()
        } catch APIError.conflict(let reason) where reason == "question_already_answered" {
            errorKey = "cc.error.alreadyAnswered"
        } catch APIError.invalidInput(let reason) where reason == "invalid_answer_option" {
            app.unsettle(questionID); errorKey = "cc.error.invalidOption"
        } catch APIError.forbidden {
            app.unsettle(questionID); errorKey = "cc.error.forbiddenAnswer"
        } catch is CancellationError { app.unsettle(questionID)
        } catch {
            app.unsettle(questionID); errorKey = AppModel.key(for: error)
        }
        await refresh(app)
    }

    /// `variantID`: the chosen variant when accepting a review with variants (one tap, no extra dialog; the undo bar is the safety net).
    func decide(taskID: UUID, reviewID: UUID, _ decision: ReviewDecision, note: String?, variantID: String? = nil, _ app: AppModel) async {
        guard let client = app.client, !busy.contains(taskID) else { return }
        busy.insert(taskID); defer { busy.remove(taskID) }
        app.sentDecisions[reviewID] = decision
        app.settle(reviewID, as: .review)
        do {
            let review = try await client.decideReview(taskID: taskID, decision: decision, note: note, variantID: variantID)
            app.offerReviewUndo(for: review, message: AppModel.decisionMessage(for: review, decision: decision))
            Haptics.success()
        } catch APIError.conflict(let reason) where reason == "no_pending_review" {
            errorKey = "cc.error.noPendingReview"
        } catch APIError.forbidden {
            app.unsettle(reviewID); errorKey = "cc.error.forbiddenReview"
        } catch let error where ReviewVariantError(error) != nil {
            app.unsettle(reviewID); errorKey = AppModel.key(for: ReviewVariantError(error)!)
        } catch is CancellationError { app.unsettle(reviewID)
        } catch {
            app.unsettle(reviewID); errorKey = AppModel.key(for: error)
        }
        await refresh(app)
        await app.reload()
    }

    /// Creates the default agent columns; returns true on success.
    func applyAgentColumns(_ app: AppModel) async -> Bool {
        guard let client = app.client, let projectID else { return false }
        do {
            _ = try await client.applyAgentWorkflowColumns(projectID: projectID)
            await refresh(app)
            return true
        } catch APIError.conflict(let reason) where reason == "columns_exist" {
            errorKey = "cc.error.columnsExist"
        } catch APIError.forbidden {
            errorKey = "error.forbidden"
        } catch is CancellationError {
        } catch {
            errorKey = AppModel.key(for: error)
        }
        return false
    }
}
