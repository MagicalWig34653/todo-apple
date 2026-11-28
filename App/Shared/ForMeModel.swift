import SwiftUI
import TodoCore

/// State of "Für mich" at the top of "Für dich" (card E9300901, `GET /v1/for-me`): only what this account is
/// responsible for. A failed refresh keeps what is shown; a server without responsibility hides the section.
@MainActor @Observable
final class ForMeModel {
    enum Phase: Equatable { case hidden, loading, failed, empty, content }

    private(set) var data: ForMe?
    private(set) var loading = false
    private(set) var failed = false
    private(set) var unsupported = false
    /// Questions and reviews whose answer or decision is on the way.
    private(set) var busy: Set<UUID> = []
    /// Only the latest request is applied: an older answer never brings a handled entry back.
    @ObservationIgnored private var sequence = 0

    var phase: Phase {
        if unsupported { return .hidden }
        guard let data else { return failed ? .failed : .loading }
        return data.isEmpty ? .empty : .content
    }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in
            if let self, self.busy.isEmpty { await self.load(app) }
        }
        sequence += 1
        let mine = sequence
        loading = true
        defer { if mine == sequence { loading = false } }
        do {
            let fresh = try await client.forMe()
            guard mine == sequence else { return }
            if data.map({ !$0.sameContent(as: fresh) }) ?? true { data = fresh }
            failed = false; unsupported = false
        } catch APIError.notFound {
            guard mine == sequence else { return }
            unsupported = true; data = nil
            app.directory.markUnsupported()
        } catch APIError.unauthorized {
            await app.handle(APIError.unauthorized(reason: nil))
        } catch is CancellationError {
            // The screen went away (tab switch); it loads again when it appears.
        } catch {
            if mine == sequence { failed = true }
        }
    }

    /// The feed entries below that are not already listed here.
    func remaining(_ needs: [FeedNeedsYou]) -> [FeedNeedsYou] {
        guard let data else { return needs }
        let questions = Set(data.questions.map(\.id)), reviews = Set(data.reviews.map(\.id))
        return needs.filter { need in
            !(need.kind == "question" && need.questionID.map(questions.contains) == true)
                && !(need.kind == "review" && need.reviewID.map(reviews.contains) == true)
        }
    }

    func answer(_ question: Question, with text: String, _ app: AppModel) async {
        await act(question.id, app) { client in
            _ = try await client.answerQuestion(question.id, answer: text)
        }
    }

    func decide(_ review: Review, _ decision: ReviewDecision, note: String?, variantID: String? = nil, _ app: AppModel) async {
        await act(review.id, app) { client in
            let decided = try await client.decideReview(taskID: review.taskID, decision: decision, note: note, variantID: variantID)
            app.offerReviewUndo(for: decided, message: AppModel.decisionMessage(for: decided, decision: decision))
        }
    }

    private func act(_ id: UUID, _ app: AppModel, _ work: (APIClient) async throws -> Void) async {
        guard let client = app.client, !busy.contains(id) else { return }
        busy.insert(id)
        do { try await work(client); Haptics.success() }
        catch let error where ReviewVariantError(error) != nil { app.noticeKey = AppModel.key(for: ReviewVariantError(error)!) }
        catch { await app.handle(error) }
        busy.remove(id)
        await load(app)
        await app.reload()
        await app.refreshCommandSummary()
    }
}
