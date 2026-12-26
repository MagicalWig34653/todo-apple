import SwiftUI
import TodoCore

/// State of the "Für dich" feed (backend ADR 0023): items that need the user on top, chronological posts below.
/// Page 1 is refetched on appear, on pull-to-refresh and on live-refresh hints; later pages append.
@MainActor @Observable
final class FeedModel {
    private(set) var state = FeedState()
    private(set) var loading = false
    private(set) var loadingMore = false
    private(set) var unsupported = false
    private(set) var failed = false
    /// Why the last load failed, in the person's words.
    private(set) var failureKey: String?
    /// The iPhone page says it on its own card, once, like the web app; iPad and Mac raise an alert.
    @ObservationIgnored var failureShownOnPage = false
    /// Only the latest request is applied: an older answer never brings a handled entry back.
    @ObservationIgnored private var sequence = 0
    private(set) var busy: Set<String> = []
    var errorKey: String?
    /// Pending reviews that wait for a variant choice: their feed items must lead to the card instead of offering "Annehmen".
    private(set) var choiceReviewIDs: Set<UUID> = []
    private(set) var deciding: Set<UUID> = []
    /// Pending reviews with something to look at: the number of their files, and which cards are hatched.
    private(set) var reviewFiles: [UUID: Int] = [:]
    private(set) var hatchedReviewIDs: Set<UUID> = []
    private(set) var decidingAccess: Set<UUID> = []
    /// Card brought up by a push notification (outline); stays until the person decides or leaves the screen. Here and not
    /// as view `@State`: only the lazy rows read it, and a value set before the first row was drawn never reached them.
    var highlightedConfirmation: UUID?
    /// Per bundle key: unticked items, open lists, running decisions and the last send error. Here and not as view
    /// `@State`, so a card keeps them when the lazy list drops its row.
    var deselected: [String: Set<UUID>] = [:]
    var expandedBundles: Set<String> = []
    private(set) var decidingBundles: Set<String> = []
    private(set) var bundleErrors: [String: BundleText] = [:]

    /// Pending requests and bundles from the server plus the ones decided in this view (outcome line), in feed order.
    var decisionCards: [FeedDecisionCard] { state.decisionCards }

    /// The card that shows this request, alone or inside a pending bundle (push focus).
    func pendingCardID(containing id: UUID) -> String? {
        decisionCards.first { card in
            switch card {
            case .single(let c): c.item.id == id && c.result == nil
            case .bundle(let c): c.outcome == nil && c.bundle.items.contains { $0.id == id }
            }
        }?.id
    }

    /// One tap decides everything ticked (card E0BAE513); the unticked items stay open.
    func decide(_ bundle: ConfirmationBundle, _ decision: BundleDecision, _ app: AppModel) async {
        let key = bundle.key
        let selection = BundleSelection(bundle: bundle, deselected: deselected[key] ?? [])
        guard let client = app.client, selection.canDecide, !decidingBundles.contains(key) else { return }
        decidingBundles.insert(key)
        bundleErrors[key] = nil
        let above = state.cardsAbove(cardID: key)
        do {
            let results = try await client.decideActionRequests(selection.ids, decision)
            state.decide(bundle, decision, results: results, below: above)
            deselected[key] = nil
            expandedBundles.remove(key)
            if results.contains(where: { $0.state == .executed }) { Haptics.success() }
        } catch APIError.unauthorized {
            await app.handle(APIError.unauthorized(reason: nil))
        } catch is CancellationError {
        } catch {
            bundleErrors[key] = BundleRules.serverFailure(error)
                ?? BundleRules.sendError(String(localized: String.LocalizationValue(AppModel.key(for: error))))
        }
        decidingBundles.remove(key)
        if decision == .confirm { await app.reload() }
        await load(app)
    }

    /// Confirms (executes) or rejects a request of an agent (ADR 0026).
    func decide(_ item: FeedConfirmation, confirm: Bool, _ app: AppModel) async {
        guard let client = app.client, !deciding.contains(item.id) else { return }
        deciding.insert(item.id)
        defer { deciding.remove(item.id) }
        let above = state.cardsAbove(confirmationID: item.id)
        do {
            let result = confirm ? try await client.confirmActionRequest(item.id) : try await client.rejectActionRequest(item.id)
            state.decide(item, result: result, below: above)
            if result.state == .executed { Haptics.success() }
        } catch APIError.conflict { errorKey = "feed.error.alreadyHandled"
        } catch APIError.server(410, _) { errorKey = "confirm.done.expired"
        } catch is CancellationError {
        } catch { errorKey = AppModel.key(for: error) }
        if confirm { await app.reload() }
    }

    /// The last run's page, right away (before the first frame).
    func seed(_ app: AppModel) {
        guard !state.loaded, let page = app.coldStart.feed else { return }
        state.replace(with: page)
        choiceReviewIDs = app.coldStart.choiceReviewIDs
    }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in
            if let self, self.busy.isEmpty { await self.load(app) }
        }
        sequence += 1
        let mine = sequence
        loading = true; defer { if mine == sequence { loading = false } }
        if !state.loaded, let old = app.rememberedClient {
            if let page = try? await old.feed(limit: 30), !state.loaded { state.replace(with: page) }
            if let pending = try? await old.reviews(state: .pending, limit: 200) { note(pending) }
        }
        let requestedAt = Date()
        do {
            let page = try await client.feed(limit: 30)
            guard mine == sequence else { return }
            app.reconcile(open: page.needsYou.flatMap { [$0.questionID, $0.reviewID] }, requestedAt: requestedAt)
            var next = state
            next.replace(with: page)
            if next != state { state = next }
            unsupported = false; failed = false
            // The feed items carry no variants; one light list call tells which reviews need a choice (failure = none known).
            if let pending = try? await client.reviews(state: .pending, limit: 200) {
                note(pending)
            }
        } catch APIError.notFound {
            unsupported = true
        } catch APIError.unauthorized {
            await app.handle(APIError.unauthorized(reason: nil))
        } catch is CancellationError {
            // The screen went away (tab switch); it loads again when it appears.
        } catch {
            guard mine == sequence else { return }
            failed = true
            failureKey = AppModel.key(for: error)
            if !state.loaded, !failureShownOnPage { errorKey = failureKey }
        }
    }

    private func note(_ pending: [Review]) {
        let choice = pending.choiceReviewIDs
        if choice != choiceReviewIDs { choiceReviewIDs = choice }
        let files = Dictionary(pending.filter { !$0.attachmentIDs.isEmpty }.map { ($0.id, $0.attachmentIDs.count) }, uniquingKeysWith: { a, _ in a })
        if files != reviewFiles { reviewFiles = files }
        let hatched = Set(files.keys).union(pending.filter { !$0.variants.isEmpty }.map(\.id))
        if hatched != hatchedReviewIDs { hatchedReviewIDs = hatched }
    }

    /// Allows or ignores a connection's wish for a project; the person's own tap is the confirmation.
    func decide(_ request: FeedAccessRequest, allow: Bool, _ app: AppModel) async {
        guard let client = app.client, !decidingAccess.contains(request.id) else { return }
        decidingAccess.insert(request.id)
        defer { decidingAccess.remove(request.id) }
        do {
            try await client.decideAccessRequest(request.id, allow: allow)
            state.remove(accessRequestID: request.id)
            Haptics.success()
        } catch APIError.conflict { errorKey = "feed.error.alreadyHandled"
        } catch is CancellationError {
        } catch { errorKey = AppModel.key(for: error) }
    }

    func loadMore(_ app: AppModel) async {
        guard let client = app.client, let cursor = state.nextCursor, !loadingMore, !loading else { return }
        loadingMore = true; defer { loadingMore = false }
        do { state.append(try await client.feed(cursor: cursor, limit: 30)) }
        catch is CancellationError {}
        catch { failed = true }
    }

    /// Runs a server-described action; the item disappears at once and the feed is refetched afterwards.
    func perform(_ item: FeedNeedsYou, _ action: FeedAction, input: String? = nil, _ app: AppModel) async {
        await run(item, input: input, app) { try await $0.perform(action, input: input) }
    }

    /// An own answer to a question that offers options.
    func answer(_ item: FeedNeedsYou, with text: String, _ app: AppModel) async {
        guard let id = item.questionID else { return }
        await run(item, input: text, app) { _ = try await $0.answerQuestion(id, answer: text, freeText: true) }
    }

    private func run(_ item: FeedNeedsYou, input: String?, _ app: AppModel, _ send: (APIClient) async throws -> Void) async {
        guard let client = app.client, !busy.contains(item.id) else { return }
        busy.insert(item.id)
        // An answer or decision leaves every list at the tap; only a real failure brings it back.
        let settling = item.questionID ?? item.reviewID
        if let id = item.questionID, let input { app.sentAnswers[id] = input }
        if let settling { app.settle(settling, as: item.questionID != nil ? .question : .review) }
        var failed = false
        do {
            try await send(client)
            state.remove(needsYouID: item.id)
            Haptics.success()
        } catch APIError.conflict { errorKey = "feed.error.alreadyHandled"
        } catch let error where ReviewVariantError(error) == .variantRequired { failed = true; errorKey = "review.variants.error.required"
        } catch APIError.forbidden { failed = true; errorKey = "error.forbidden"
        } catch is CancellationError { failed = true
        } catch { failed = true; errorKey = AppModel.key(for: error) }
        if failed, let settling { app.unsettle(settling) }
        busy.remove(item.id)
        await load(app)
        await app.reload()
    }
}
