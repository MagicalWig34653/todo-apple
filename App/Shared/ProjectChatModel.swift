import Foundation
import SwiftUI
import TodoCore

// MARK: Tab "Chat" in a project (card 10a). List with read state; messages of one conversation with a small outbox.

@MainActor @Observable
final class ProjectChatModel {
    let projectID: UUID
    var threads: ChatThreads?
    var loaded = false
    var loadFailed = false
    var filter: ChatThreadFilter = .all
    /// Key of the open conversation (`project`, `task:<id>`); nil = the list.
    var selectedKey: String?
    var prefsFailed = false
    /// Role asked for in this session (the server also reports an open request in `threads.roleRequest`).
    var roleAsked: ShareRole?
    var roleAskFailed = false
    /// 409 `role_already_granted`: not a failure; shown until the reloaded list makes the thread writable.
    var roleAlreadyThere = false
    var roleAsking = false

    init(projectID: UUID) { self.projectID = projectID }

    var visible: [ChatThread] { filter.apply(threads?.threads ?? []) }
    var projectThread: ChatThread? { threads?.threads.first { $0.kind == .project } }
    var cardThreads: [ChatThread] { visible.filter { $0.kind == .card } }
    var unreadTotal: Int { threads?.unreadTotal ?? 0 }
    var selected: ChatThread? { selectedKey.flatMap { key in threads?.threads.first { $0.key == key } } }
    var role: ShareRole { threads?.role ?? .read }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in await self?.load(app) }
        if threads == nil, let old = try? await app.rememberedClient?.chatThreads(projectID: projectID), threads == nil { threads = old; loaded = true }
        do {
            let new = try await client.chatThreads(projectID: projectID)
            if new != threads { threads = new }
            loadFailed = false
        } catch is CancellationError { return
        } catch APIError.transport { loadFailed = threads == nil
        } catch { loadFailed = threads == nil; if threads != nil { await app.handle(error) } }
        loaded = true
    }

    /// Sets the read state to now, then refreshes the numbers (list, tab, sidebar).
    func markRead(_ key: String, _ app: AppModel) async {
        guard let client = app.client else { return }
        do { try await client.markChatRead(projectID: projectID, key: key) } catch { return }
        await load(app)
        await app.refreshChatUnread()
    }

    /// The open request of the account, from this session or from the server.
    var openRoleRequest: ShareRole? { [roleAsked, threads?.roleRequest].compactMap { $0 }.max() }

    /// "Rolle ‚Bearbeiten‘ anfragen" (as in the web app): one open request per person; asking again replaces it.
    func requestRole(_ role: ShareRole, _ app: AppModel) async {
        guard let client = app.client, !roleAsking else { return }
        roleAsking = true; roleAskFailed = false; roleAlreadyThere = false
        defer { roleAsking = false }
        do {
            roleAsked = try await client.requestChatRole(projectID: projectID, role: role).role ?? role
        } catch is CancellationError { return
        } catch APIError.conflict(let reason) where reason == "role_already_granted" {
            roleAlreadyThere = true
            await load(app)   // the list now shows the thread writable
        } catch {
            roleAskFailed = true
            await load(app)
        }
    }

    func setNotify(_ on: Bool, _ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            let saved = try await client.setChatPrefs(projectID: projectID, ChatPrefs(notifyProjectChat: on))
            if let t = threads {
                threads = ChatThreads(projectID: t.projectID, role: t.role, canWriteProjectChat: t.canWriteProjectChat, canWriteCards: t.canWriteCards,
                                      unreadTotal: t.unreadTotal, notifyProjectChat: saved.notifyProjectChat, roleRequest: t.roleRequest, threads: t.threads)
            }
            prefsFailed = false
        } catch { prefsFailed = true }
    }
}

/// One message on its way (written by the person, not yet confirmed by the server).
struct ChatOutgoing: Identifiable, Equatable {
    enum State: Equatable { case sending, failed, rejected(String) }
    let id: UUID
    let text: String
    var state: State
}

@MainActor @Observable
final class ChatConversationModel {
    let projectID: UUID
    let key: String
    var messages: [ChatMessage] = []
    var questions: [Question] = []
    /// Project chat only: review, question and done lines of the project (card 35024EC5), from `GET /v1/activity`.
    var events: [ActivityItem] = []
    var doneTasks: Set<UUID> = []
    var outbox: [ChatOutgoing] = []
    /// When the last message of this person arrived at the server (shows "Gesendet 19:42 · …").
    var lastSent: Date?
    var loaded = false
    var loadFailed = false
    /// True after the first successful read: only what arrives after that is announced.
    @ObservationIgnored private var read = false
    /// No connection: the last read or send did not reach the server. Messages already on the screen stay.
    var offline = false
    /// Waits between the automatic tries to send what is waiting; the last one repeats.
    private let retryDelays: [Duration]
    private var retryTask: Task<Void, Never>?

    init(projectID: UUID, key: String, retryDelays: [Duration] = [.seconds(5), .seconds(10), .seconds(20), .seconds(60)]) {
        self.projectID = projectID; self.key = key; self.retryDelays = retryDelays.isEmpty ? [.seconds(5)] : retryDelays
    }

    /// Messages with the event lines between them, in time order.
    var entries: [ChatTimelineEntry] { ChatEvents.timeline(messages: messages, events: events, doneTasks: doneTasks) }

    private var taskID: UUID? { key.hasPrefix("task:") ? UUID(uuidString: String(key.dropFirst(5))) : nil }

    private func fetch(_ client: APIClient) async throws -> [ChatMessage] {
        if let taskID { return try await client.comments(taskID: taskID).map(ChatMessage.init) }
        return try await client.projectComments(projectID).map(ChatMessage.init)
    }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in await self?.load(app) }
        if messages.isEmpty, let old = app.rememberedClient, let previous = try? await fetch(old), messages.isEmpty, !previous.isEmpty {
            messages = previous; loaded = true
            if taskID == nil { await loadEvents(old) }
        }
        do {
            let new = try await fetch(client)
            if new != messages {
                if read, let said = ChatWording.announceNew(known: messages, next: new, me: app.user?.id) { app.announce(said) }
                messages = new
            }
            read = true
            loadFailed = false
            offline = false
            if taskID == nil { await loadEvents(client) }
            if let taskID {
                let open = (try? await client.questions(projectID: projectID, taskID: taskID, state: .open)) ?? questions
                if open != questions { questions = open }
            }
        } catch is CancellationError { return
        } catch APIError.transport { offline = true; loadFailed = messages.isEmpty
        } catch { loadFailed = messages.isEmpty }
        loaded = true
    }

    /// Silent: the lines are a bonus, so a failed read keeps what is shown and never turns the chat into an error.
    private func loadEvents(_ client: APIClient) async {
        guard let feed = try? await client.activityFeed(projectID: projectID, limit: 50) else { return }
        let items = feed.items.filter { ChatEvents.kinds.contains($0.kind) }
        if items.contains(where: { $0.kind == "task.status_changed" }), let tasks = try? await client.tasks(projectID: projectID) {
            let done = Set(tasks.filter(\.isDone).map(\.id))
            if done != doneTasks { doneTasks = done }
        }
        if items != events { events = items }
    }

    func send(_ text: String, _ app: AppModel) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let item = ChatOutgoing(id: UUID(), text: text, state: .sending)
        outbox.append(item)
        await deliver(item, app)
    }

    func resend(_ item: ChatOutgoing, _ app: AppModel) async {
        update(item.id) { $0.state = .sending }
        await deliver(item, app)
    }

    func discard(_ item: ChatOutgoing) { outbox.removeAll { $0.id == item.id } }

    private func update(_ id: UUID, _ change: (inout ChatOutgoing) -> Void) {
        if let i = outbox.firstIndex(where: { $0.id == id }) { change(&outbox[i]) }
    }

    /// The outbox id doubles as idempotency key: a resend after a lost answer never stores the message twice.
    private func deliver(_ item: ChatOutgoing, _ app: AppModel) async {
        guard let client = app.client else { update(item.id) { $0.state = .failed }; return }
        do {
            if let taskID { _ = try await client.addComment(taskID: taskID, body: item.text, idempotencyKey: item.id) }
            else { _ = try await client.addProjectComment(projectID, body: item.text, idempotencyKey: item.id) }
            outbox.removeAll { $0.id == item.id }
            lastSent = Date()
            offline = false
            await load(app)
        } catch is CancellationError {
            update(item.id) { $0.state = .failed }
        } catch APIError.transport {
            update(item.id) { $0.state = .failed }
            offline = true
            retryLater(app)
        } catch {
            update(item.id) { $0.state = .rejected(Self.reason(error)) }
        }
    }

    /// "wird von selbst gesendet": what waits for the network is tried again, with growing pauses, until it is stored. The outbox id
    /// is the idempotency key, so a try after a lost answer never stores the message twice. Rejected messages are not tried again.
    private func retryLater(_ app: AppModel) {
        guard retryTask == nil else { return }
        retryTask = Task { [weak self] in
            var step = 0
            while !Task.isCancelled {
                guard let self, self.outbox.contains(where: { $0.state == .failed }), app.client != nil else { break }
                try? await Task.sleep(for: self.retryDelays[min(step, self.retryDelays.count - 1)])
                step += 1
                for item in self.outbox where item.state == .failed { await self.resend(item, app) }
            }
            self?.retryTask = nil
        }
    }

    private static func reason(_ error: Error) -> String {
        switch error as? APIError {
        case .forbidden: String(localized: "chat.rejected.forbidden")
        case .notFound: String(localized: "chat.rejected.gone")
        default: String(localized: "chat.rejected.other")
        }
    }

    func delete(_ m: ChatMessage, _ app: AppModel) async {
        guard let client = app.client, taskID == nil else { return }
        do {
            let all = try await client.projectComments(projectID)
            guard let c = all.first(where: { $0.id == m.id }) else { return }
            try await client.deleteProjectComment(projectID, id: c.id, version: c.version)
            await load(app)
        } catch { await app.handle(error) }
    }
}
