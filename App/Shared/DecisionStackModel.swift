import SwiftUI
import TodoCore
#if os(iOS)
import UIKit
#endif

extension EnvironmentValues {
    /// Changes when the person leaves the tab: the next look at a stack is "opened again" (newest first).
    @Entry var decisionStackVisit: Int = 0
}

/// State of the decision stack on "Für dich" (card 8D7100AF).
/// A decision is held for `holdTime` before it is sent, so "Rückgängig" costs no request. "Später" never leaves the view.
@MainActor @Observable
final class DecisionStackModel {
    /// Same as the web app (`HOLD_MS`).
    static let holdTime: Duration = .seconds(8)

    private(set) var items: [DecisionItem] = []
    private(set) var total = 0
    private(set) var loaded = false
    private(set) var failed = false
    /// The server has no stack yet: the page keeps its lists.
    private(set) var unsupported = false
    /// Stack or the former list (card 2D66CC0A): the account's choice, remembered on the device for offline starts.
    private(set) var asStack = true
    private(set) var state = DecisionStackState()
    /// The card in front once the person works on it: a newer one must not slide under a finger or a half written answer.
    private(set) var pinned: String?
    /// What just happened, shown and spoken above the pile.
    private(set) var note: String?
    private(set) var sending = false
    var drafts: [String: String] = [:]
    var modes: [String: DecisionReply] = [:]

    private struct Hold {
        let timer: Task<Void, Never>
        let settled: UUID?
        let run: @MainActor () async -> Void
    }
    @ObservationIgnored private var holds: [String: Hold] = [:]
    @ObservationIgnored private var sequence = 0
    @ObservationIgnored var onChanged: @MainActor () async -> Void = {}

    /// The items minus what was dealt with elsewhere in the app.
    func open(_ app: AppModel) -> [DecisionItem] {
        items.filter { !app.isSettled($0.questionID) && !app.isSettled($0.reviewID) }
    }

    private static func choiceKey(_ app: AppModel) -> String { "decisionStack.\(app.serverURL)|\(app.user?.id.uuidString ?? "-")" }

    /// The switch on "Für dich". What still waits is sent: the list has no "Rückgängig" for it.
    func show(asStack on: Bool, _ app: AppModel) async {
        asStack = on
        pinned = nil
        note = nil
        if !on { flush() }
        let key = Self.choiceKey(app)
        UserDefaults.standard.set(on, forKey: key)
        UserDefaults.standard.set(true, forKey: key + ".unsent")
        await sendChoice(app)
    }

    private func sendChoice(_ app: AppModel) async {
        let key = Self.choiceKey(app), on = asStack
        // Offline or failed: kept as unsent and tried again with the next load.
        guard let client = app.client, (try? await client.saveDecisionStack(on)) != nil, asStack == on else { return }
        UserDefaults.standard.removeObject(forKey: key + ".unsent")
    }

    /// Another device, the web app or an agent may have changed it.
    private func loadChoice(_ app: AppModel) async {
        let key = Self.choiceKey(app)
        asStack = UserDefaults.standard.object(forKey: key) as? Bool ?? true
        if UserDefaults.standard.bool(forKey: key + ".unsent") { return await sendChoice(app) }
        guard let prefs = try? await app.client?.preferences(), !UserDefaults.standard.bool(forKey: key + ".unsent") else { return }
        asStack = prefs.showsDecisionStack
        UserDefaults.standard.set(asStack, forKey: key)
    }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        // What was shown last, right away; the fresh answer then replaces only what changed.
        if !loaded, let old = try? await app.rememberedClient?.decisionStack(), !loaded { apply(old) }
        LiveHub.shared.subscribe(self) { [weak self] in
            await self?.load(app)
        }
        await loadChoice(app)
        sequence += 1
        let mine = sequence
        do {
            let page = try await client.decisionStack()
            guard mine == sequence else { return }
            apply(page)
            failed = false; unsupported = false
        } catch APIError.notFound {
            guard mine == sequence else { return }
            unsupported = true
        } catch APIError.unauthorized {
            await app.handle(APIError.unauthorized(reason: nil))
        } catch is CancellationError {
        } catch {
            if mine == sequence { failed = true }
        }
    }

    #if DEBUG
    /// Previews have no server.
    func preview(_ page: DecisionStackPage) { apply(page) }
    #endif

    private func apply(_ page: DecisionStackPage) {
        if items != page.items { items = page.items }
        total = page.total
        loaded = true
    }

    /// The card a tapped notification asked for. Kept aside: the tap also switches to the tab, and that resets the pile.
    private var focused: String?

    func pin(_ id: String?) { pinned = id }

    func focus(_ id: String) { focused = id; pinned = id }

    func showNewest() { pinned = nil; state.showNewest() }

    /// "Opened again": newest first once more.
    func reopen() {
        pinned = focused
        focused = nil
        state.reopen()
        note = nil
    }

    func postpone(_ id: String) {
        pinned = nil
        state.postpone(id)
        say(String(localized: "stack.postponed"))
    }

    /// A decision: the card leaves at once, the request follows after `holdTime`.
    func decide(_ item: DecisionItem, label: String, _ app: AppModel, send: @escaping @Sendable (APIClient) async throws -> Void) {
        guard let client = app.client else { return }
        let id = item.id
        let settled = item.questionID ?? item.reviewID
        if let settled { app.settle(settled, as: item.kind == .question ? .question : .review) }
        state.hold(id, review: item.kind == .review ? item.taskID : nil)
        pinned = nil
        say(String(localized: "stack.held \(label)"))
        Haptics.tap()
        let run: @MainActor () async -> Void = { [weak self] in
            guard let self else { return }
            self.state.beginSend(id)
            do {
                try await send(client)
                self.state.didSend(id)
                self.drafts[id] = nil
                self.modes[id] = nil
            } catch {
                self.state.didFail(id)
                self.note = nil
                if let settled { app.unsettle(settled) }
                if let variant = ReviewVariantError(error) { app.noticeKey = AppModel.key(for: variant) }
                else { await app.handle(error) }
            }
            await self.refresh(app)
        }
        let timer = Task { [weak self] in
            try? await Task.sleep(for: Self.holdTime)
            guard !Task.isCancelled else { return }
            await self?.fire(id)
        }
        holds[id] = Hold(timer: timer, settled: settled, run: run)
    }

    private func fire(_ id: String) async {
        guard let hold = holds.removeValue(forKey: id) else { return }
        hold.timer.cancel()
        // Its own task: when the timer fires, this runs inside the task just cancelled, which would cancel the request.
        await Task { await hold.run() }.value
    }

    /// Sends everything that still waits (the app goes to the background, or the page is left).
    func flush() {
        guard !holds.isEmpty else { return }
        #if os(iOS)
        let background = UIApplication.shared.beginBackgroundTask()
        #endif
        let ids = Array(holds.keys)
        Task {
            for id in ids { await fire(id) }
            #if os(iOS)
            UIApplication.shared.endBackgroundTask(background)
            #endif
        }
    }

    /// The last step, back: the key, or a shake.
    func takeBack(_ app: AppModel) async {
        guard let step = state.takeBack() else { return }
        pinned = nil
        switch step {
        case .later:
            break
        case .held(let id):
            if let hold = holds.removeValue(forKey: id) {
                hold.timer.cancel()
                if let settled = hold.settled { app.unsettle(settled) }
            }
        case .sent(let id, let task):
            guard let client = app.client else { return }
            do {
                app.unsettle(try await client.undoReviewDecision(taskID: task).id)
                state.revive(id)
                await refresh(app)
            } catch APIError.conflict(let reason) {
                app.noticeKey = switch reason {
                case "undo_window_expired": "review.undo.error.expired"
                case "already_acted_on": "review.undo.error.actedOn"
                default: "review.undo.error.notUndoable"
                }
                return
            } catch {
                state.restore(step)
                await app.handle(error)
                return
            }
        }
        say(String(localized: "stack.undone"))
        Haptics.tap()
    }

    /// "Antworten" with a comment: to the card of this very entry, nothing is decided.
    func comment(_ item: DecisionItem, _ text: String, _ app: AppModel) async {
        guard let client = app.client, !sending else { return }
        sending = true
        defer { sending = false }
        do {
            _ = try await client.addComment(taskID: item.taskID, body: text, thread: item.reviewID.map(CommentThread.review) ?? .task)
            drafts[item.id] = nil
            modes[item.id] = nil
            say(String(localized: "stack.commented"))
            Haptics.success()
        } catch {
            await app.handle(error)
        }
    }

    private func refresh(_ app: AppModel) async {
        await load(app)
        await onChanged()
        await app.reload()
        await app.refreshCommandSummary()
    }

    private func say(_ text: String) {
        note = text
        AccessibilityNotification.Announcement(text).post()
    }
}

/// What the text field of a card is for.
enum DecisionReply: Equatable { case answer, comment, changes }

/// A request with controls of its own (deletion, connection, access) as an entry of the pile: decided only by tapping
/// its own buttons.
struct DecisionStackExtra: Identifiable {
    let id: String
    let createdAt: Date?
    let view: AnyView
}
