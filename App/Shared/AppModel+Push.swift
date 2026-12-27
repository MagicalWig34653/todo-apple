import SwiftUI
import TodoCore

/// Title and text of a tapped notification: what its card shows until the server's question or review is there.
struct PushNotice: Equatable, Sendable {
    let title: String, text: String
}

// Push integration of the app model (ADR 0021): registration, deep links from notifications, actions.
extension AppModel {
    /// Detects server support, loads preferences, registers the device when the system permission already exists.
    func pushSync() async {
        guard phase == .signedIn else { return }
        await PushCoordinator.shared.sync(client: client, userID: user?.id)
        #if os(iOS)
        // VoIP calls need no notification permission: the PushKit token is registered for every signed-in account.
        await CallCoordinator.shared.register()
        #endif
    }

    func pushTokenChanged() async {
        guard phase == .signedIn else { return }
        await PushCoordinator.shared.register(client: client, userID: user?.id)
    }

    func enablePush() async {
        await PushCoordinator.shared.requestAuthorization(client: client, userID: user?.id)
    }

    /// Opens the destination of a tapped notification, if there is one waiting. The link stays pending while its project
    /// cannot be shown yet (`PushLink.readiness`): `beginSync` calls again once the lists are there.
    func openPendingPushLink() {
        guard phase == .signedIn, let link = PushCoordinator.shared.pendingLink else { return }
        switch link.readiness(knownProjects: Set(projects.map(\.id)), initialDataLoaded: initialDataLoaded) {
        case .wait: return
        case .refresh: refreshForPushLink()
        case .now:
            PushCoordinator.shared.pendingLink = nil
            open(link)
        }
    }

    /// The push is about a project that is not in the lists: fetch, then open the latest pending link whatever came of it
    /// (offline or no access any more: the fallback destination). A sync that is already running makes `reload` return
    /// at once, hence the few short retries.
    private func refreshForPushLink() {
        guard !pushLinkRefreshing else { return }
        pushLinkRefreshing = true
        let generation = sessionGeneration
        Task {
            defer { pushLinkRefreshing = false }
            for attempt in 0..<4 {
                if attempt > 0 { try? await Task.sleep(for: .milliseconds(700)) }
                await reload()
                guard generation == sessionGeneration else { return }
                if let id = PushCoordinator.shared.pendingLink?.requiredProjectID, projects.contains(where: { $0.id == id }) { break }
            }
            guard phase == .signedIn, let link = PushCoordinator.shared.pendingLink else { return }
            PushCoordinator.shared.pendingLink = nil
            open(link)
        }
    }

    /// The project list behind a card a notification opened on the iPhone.
    func showSelectionBehindCard() {
        guard let next = selectionAfterCard else { return }
        selectionAfterCard = nil
        // A project this account turns out not to see stays unselected.
        if case .project(let id) = next, !projects.contains(where: { $0.id == id }) { return }
        selection = next
    }

    func open(_ link: PushLink) {
        let notice = PushCoordinator.shared.pendingNotice
        PushCoordinator.shared.pendingNotice = nil
        selectionAfterCard = nil
        func placeholder(_ id: UUID, _ projectID: UUID?) -> TodoTask? {
            if let known = tasks.first(where: { $0.id == id }) { return known }
            guard let projectID = projectID ?? projects.first?.id else { return nil }
            return TodoTask(id: id, projectID: projectID, title: String(localized: "push.task.fallbackTitle"))
        }
        switch link {
        case .task(let taskID, let projectID):
            if let projectID, projects.contains(where: { $0.id == projectID }) { selection = .project(projectID) }
            path = placeholder(taskID, projectID).map { [$0] } ?? []
        case .commandCenter(let taskID, let projectID):
            if let projectID, projects.contains(where: { $0.id == projectID }) { selection = .projectCommandCenter(projectID) }
            else { selection = .commandCenter }
            path = taskID.flatMap { placeholder($0, projectID) }.map { [$0] } ?? []
        case .project(let id):
            if projects.contains(where: { $0.id == id }) { selection = .project(id) }
        case .card(let taskID, let projectID, let focus):
            let task = placeholder(taskID, projectID)
            cardFocus = task == nil ? nil : CardFocusRequest(taskID: taskID, focus: focus, notice: notice)
            // The card stands with the tap, without the sheet sliding in.
            var atOnce = Transaction()
            atOnce.disablesAnimations = true
            withTransaction(atOnce) { path = task.map { [$0] } ?? [] }
            guard let projectID else { break }
            // Under the iPhone's sheet nobody sees the list, and building a long one delays the card.
            let later = task != nil && Self.cardsAreSheets
            if later { selectionAfterCard = .project(projectID) }
            if projects.contains(where: { $0.id == projectID }) {
                if !later { selection = .project(projectID) }
            } else if initialDataLoaded {
                Task {
                    await reload()
                    if !later, path.last?.id == taskID, projects.contains(where: { $0.id == projectID }) { selection = .project(projectID) }
                }
            }
        case .forYou(let requestID):
            // "Für dich" is the entry whatever happens next; the feed looks for the request after its refresh.
            path = []
            confirmationFocus = requestID
            selection = .feed
        case .roleAsk(let requestID, let projectID):
            path = []
            roleAskFocus = RoleAskFocus(requestID: requestID, projectID: projectID)
            selection = .feed
        case .assistant(let conversationID, let subjectID):
            openAssistantPush(conversationID: conversationID, subjectID: subjectID)
        case .question(let id):
            openQuestionLink(id)
        case .projectChat(let id):
            openConversation(projectID: id, key: ChatThread.projectKey)
        case .deployPlan(let planID, let projectID):
            path = []
            if projects.contains(where: { $0.id == projectID }) {
                deployPlanRequest = DeployPlanRequest(planID: planID, projectID: projectID)
                selection = .project(projectID)
            } else {
                noticeKey = "notice.deployPushMissing"
                selection = .projects
            }
        }
    }

    private static var cardsAreSheets: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    /// `todolino://frage/<id>`: look the question up, then open its card like a tapped question push. One answered
    /// meanwhile opens its card, which says "nicht mehr offen" (`push.card.closed`); one that is gone gets a notice.
    private func openQuestionLink(_ id: UUID) {
        guard let client else { return }
        let generation = sessionGeneration
        Task {
            let found: [Question]
            do { found = try await client.questions(state: .all) }
            catch {
                guard generation == sessionGeneration else { return }
                noticeKey = "notice.questionLinkOffline"; return
            }
            guard generation == sessionGeneration else { return }
            switch QuestionLink.resolve(id, in: found) {
            case .missing:
                noticeKey = "notice.questionLinkMissing"
            case .card(let taskID, let projectID, let questionID):
                open(.card(taskID: taskID, projectID: projectID, focus: .question(questionID)))
            }
        }
    }

    /// An external `todolino://` URL. Anything but a question link is ignored.
    func openExternal(_ url: URL) {
        guard let id = QuestionLink.parse(url) else { return }
        #if DEBUG
        debugLinks += 1
        #endif
        PushCoordinator.shared.open(.question(id: id))
    }

    /// "Erledigen" from a reminder notification: through the sync queue when the task is known, REST otherwise.
    func markDoneFromPush(taskID: UUID, projectID: UUID?) async -> Bool {
        if let task = tasks.first(where: { $0.id == taskID }) {
            if task.isDone { return true }
            await toggle(task)
            return true
        }
        guard let client, let projectID else { return false }
        let generation = sessionGeneration
        do {
            guard let task = try await client.tasks(projectID: projectID).first(where: { $0.id == taskID }) else { return false }
            if task.isDone { return true }
            let updated = try await client.updateTask(taskID, version: task.version, TaskUpdate(status: .done))
            apply(updated)
            return true
        } catch {
            // false brings the task up; not for a session that has ended meanwhile (it would open in another account).
            return generation != sessionGeneration
        }
    }
}
