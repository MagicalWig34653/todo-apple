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

    func setNotify(_ on: Bool, _ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            let saved = try await client.setChatPrefs(projectID: projectID, ChatPrefs(notifyProjectChat: on))
            if let t = threads {
                threads = ChatThreads(projectID: t.projectID, role: t.role, canWriteProjectChat: t.canWriteProjectChat, canWriteCards: t.canWriteCards,
                                      unreadTotal: t.unreadTotal, notifyProjectChat: saved.notifyProjectChat, threads: t.threads)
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
    var outbox: [ChatOutgoing] = []
    /// When the last message of this person arrived at the server (shows "Gesendet 19:42 · …").
    var lastSent: Date?
    var loaded = false
    var loadFailed = false

    init(projectID: UUID, key: String) { self.projectID = projectID; self.key = key }

    private var taskID: UUID? { key.hasPrefix("task:") ? UUID(uuidString: String(key.dropFirst(5))) : nil }

    private func fetch(_ client: APIClient) async throws -> [ChatMessage] {
        if let taskID { return try await client.comments(taskID: taskID).filter { !$0.isAttachment }.map(ChatMessage.init) }
        return try await client.projectComments(projectID).map(ChatMessage.init)
    }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        LiveHub.shared.subscribe(self) { [weak self] in await self?.load(app) }
        do {
            let new = try await fetch(client)
            if new != messages { messages = new }
            loadFailed = false
            if let taskID {
                let open = (try? await client.questions(projectID: projectID, taskID: taskID, state: .open)) ?? questions
                if open != questions { questions = open }
            }
        } catch is CancellationError { return
        } catch { loadFailed = messages.isEmpty }
        loaded = true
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
            await load(app)
        } catch APIError.transport {
            update(item.id) { $0.state = .failed }
        } catch {
            update(item.id) { $0.state = .rejected(Self.reason(error)) }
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
