import Foundation
import Observation
import os
import SwiftUI
import TodoCore

enum SidebarItem: Hashable {
    case feed, inbox, today, upcoming, search, teams, labels, account, runner, activity, commandCenter
    /// "Aufgaben" (Schritt 1 des Umbaus, Karte 1B8D2CE0): root of the tasks area; Heute, Anstehend, Eingang and the
    /// calendar are its views (`AppModel.planSection`, `planMode`), not destinations of their own.
    case tasks
    /// Channel #brain: voice and text messages to the brain (ADR 0030).
    case brain
    /// "Jetzt": what runs, waits and reports in all projects right now.
    case now
    /// Calendar (card 8CECAD24): planned start, duration and all-day of cards; entry under "Planen".
    case calendar
    /// Project overview (root of the iPhone "Projekte" tab).
    case projects
    case project(UUID)
    case projectCommandCenter(UUID)
    case label(UUID)
}

/// The current session generation, readable from the network code off the main actor.
private final class SessionFence: @unchecked Sendable {
    private let lock = NSLock()
    private var value = UUID()
    var current: UUID {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

/// One chat conversation of a project: `key` as the server names it (`project`, `task:<id>`).
struct ChatConversationRequest: Equatable {
    let projectID: UUID
    let key: String
}

/// The window a sign-out was asked for in; the question appears there.
enum LogoutSurface { case main, settings }

struct LogoutPrompt: Equatable {
    let unsent: Int
    let surface: LogoutSurface
}

@MainActor @Observable
final class AppModel {
    enum Phase { case launching, signedOut, signedIn }

    var phase: Phase = .launching
    /// How long the steps to the first screen take (`log show --predicate 'category == "start"'`).
    @ObservationIgnored private let startedAt = ContinuousClock.now
    func logStart(_ step: String) {
        let elapsed = (ContinuousClock.now - startedAt).components
        let ms = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
        Logger(subsystem: "de.linolaske.todo", category: "start").notice("\(step, privacy: .public) after \(ms) ms")
    }
#if os(iOS)
    /// The entry "Mit dem Brain sprechen" (card 18ADA170): state, consent and call for every place that offers it.
    let phone = PhoneEntry()
#endif
    var user: User?
    var capabilities: Capabilities?
    var errorKey: String? { didSet { errorDetail = nil } }
    /// Raw cause line shown small below the error (for example the `ASAuthorizationError` code).
    var errorDetail: String?
    /// Restricted bearer from a redeemed recovery code (memory only; valid for minutes).
    var recoveryToken: RecoveryToken?
    /// Set while the person has to decide whether to sign out although changes are still unsent.
    var logoutPrompt: LogoutPrompt?
    /// Host of the configured server, used in error texts.
    var serverHost: String { URL(string: serverURL)?.host ?? serverURL }
    var busy = false
    /// Remembered server answers of the signed-in account (`AppModel+Instant`).
    @ObservationIgnored var cache: ResponseCache?
    @ObservationIgnored var coldStart = ColdStart()
    /// Questions, reviews and requests the person has dealt with, hidden in every list.
    var settled: Set<String> = []
    /// When an item was dealt with in this run (see `reconcile`).
    @ObservationIgnored var settledAt: [String: Date] = [:]
    var countCaps: [CountedKind: CountCap] = [:]
    @ObservationIgnored var prefetched: Set<UUID> = []
    @ObservationIgnored let prefetchSlots = Slots(1)
    @ObservationIgnored let thumbnailSlots = Slots(6, oldestFirst: true)
    /// Started picture downloads by attachment: rows asking again join them.
    @ObservationIgnored var thumbnailDownloads: [UUID: Task<Data?, Never>] = [:]
    /// The command-center screens of this session, already decoded.
    @ObservationIgnored var commandSnapshots: [CommandCenterOptions: CommandSnapshot] = [:]
    /// What the cards opened in this session showed last: a card opened again stands in its first frame.
    // ponytail: never trimmed before sign-out; cap it if a long session with huge cards shows up in memory.
    @ObservationIgnored var cardSnapshots: [UUID: TaskDetailModel.Snapshot] = [:]
    /// Text of an answer given in this session, by question: shown as answered at once, and back in the field if the send failed.
    var sentAnswers: [UUID: String] = [:]
    var sentDecisions: [UUID: ReviewDecision] = [:]
    /// Changes whenever a session starts or ends (sign-in, sign-out, other server). Work that belongs to the previous
    /// value is thrown away; `client` hands out clients that are bound to it.
    var sessionGeneration = UUID() { didSet { fence.current = sessionGeneration } }
    @ObservationIgnored private let fence = SessionFence()
    @ObservationIgnored private var signOutsRunning = 0
    var serverURL = AppConfig.savedBaseURL {
        didSet {
            if serverURL != oldValue {
                sessionGeneration = UUID()
                recoveryToken = nil
                reviewUndo = nil; reviewUndoClosed = []; callLog.reset()
                capabilities = nil
                phase = .signedOut
            }
        }
    }

    // Data
    var projects: [Project] = []
    var tasks: [TodoTask] = []
    /// Board columns of all projects (from the sync store; empty with the REST fallback, where boards are fetched).
    var columns: [ProjectColumn] = []
    /// Per-account display settings per project (server state, ADR 0012), with local edits not yet sent on top.
    var displayPrefs: [UUID: ProjectDisplayPrefs] = [:]
    var pendingPrefs: [UUID: ProjectPrefsPatch] = [:]
    var prefsFlushing = false
    var selection: SidebarItem? = nil { didSet { adoptPlan(selection) } }
    /// Which view of "Aufgaben" is open: list (Heute, Anstehend, Als Nächstes, Eingang) or calendar. Selecting one of the old
    /// destinations (`.today`, `.calendar`, from a push or a link) switches the view here.
    var planSection: PlanSection = .today
    var planMode: PlanMode = .list
    private func adoptPlan(_ item: SidebarItem?) {
        switch item {
        case .today: planSection = .today; planMode = .list
        case .upcoming: planSection = .upcoming; planMode = .list
        case .inbox: planSection = .inbox; planMode = .list
        case .calendar: planMode = .calendar
        default: return
        }
        selection = .tasks  // the sidebar and the tab know one entry: "Aufgaben"
    }
    /// Menu-bar / keyboard command requests; the main view observes the counters and opens the matching sheet.
    var quickAddRequests = 0
    var newProjectRequests = 0
    /// Detail navigation path (task details pushed on the detail stack).
    var path: [TodoTask] = []
    /// Cards behind a `#` reference that this account may not read ("Karte ohne Zugriff"); asked once per card and session.
    private(set) var deniedCards: Set<UUID> = []
    @ObservationIgnored private var checkedCards: Set<UUID> = []
    /// VoiceOver announcement of new chat messages; tests replace it to read what was said.
    @ObservationIgnored var announce: @MainActor (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    /// Assistant of this session (`AssistantModel`).
    var assistant = AssistantModel()
    /// Project whose chat should show ("Zum Projekt-Chat"); the project page takes it and clears it.
    var projectChatRequest: UUID?
    /// The conversation itself (not the list) that should open: a tapped chat notification or "Gespräch öffnen" on "Für dich".
    /// `ProjectChatView` takes it and clears it.
    var chatConversationRequest: ChatConversationRequest?
    /// Calls from the brain and the card after a call without a conversation (card 20B90D05, iPhone).
    let callLog = CallLog()
    /// True while the open task is shown as a sheet (compact width, iPad accessibility text sizes), false for the inspector.
    /// Written by `MainView`. The presentation bindings read it here, live: SwiftUI reports a dismissal only after the
    /// animation, to a closure that still sees the text size of an older body.
    @ObservationIgnored var detailAsSheet = false
    /// Unsent input of an open task detail (new subtask, new label, message), by task id. A text size change swaps inspector
    /// and sheet and rebuilds the detail, which would drop what is typed but not sent. Removed when the task is closed.
    struct DetailDraft: Equatable {
        var subtask = "", label = "", message = ""
        var isEmpty: Bool { subtask.isEmpty && label.isEmpty && message.isEmpty }
    }
    @ObservationIgnored var detailDrafts: [UUID: DetailDraft] = [:]
    /// Confirmation request a tapped push notification wants to bring up in "Für dich"; the feed scrolls to its card and
    /// clears this once the request was found, or after a refresh without it (`FeedView.resolveConfirmationFocus`).
    var confirmationFocus: UUID?
    /// A tapped role request notification (card 7BB1167B), until "Für dich" has found the request.
    var roleAskFocus: RoleAskFocus?
    /// The question or review a tapped push wants to see on its card; cleared when that card is closed.
    struct CardFocusRequest: Equatable { let taskID: UUID; let focus: CardFocus }
    var cardFocus: CardFocusRequest?
    /// A tapped deploy notification: the project page of `projectID` opens its deploy sheet on that plan.
    struct DeployPlanRequest: Equatable { let planID: UUID; let projectID: UUID }
    var deployPlanRequest: DeployPlanRequest?
    /// Roles and assignable people per project; a new one per session.
    var directory = AssigneeDirectory()
    /// Filter of each project overview; kept while the app runs, dropped with the session.
    var overviewFilters: [UUID: OverviewFilter] = [:]
    /// True once this session has loaded its lists (sync or REST, even if that failed offline); a pending push link whose
    /// project is not known yet waits for it.
    var initialDataLoaded = false
    #if DEBUG
    @ObservationIgnored var debugLinks = 0 // links handed over by the system, for scripts/mac-link-handover.sh
    @ObservationIgnored var debugOpenedConversation: UUID? // project whose chat a tap opened, for scripts/mac-push-e2e.sh
    #endif
    @ObservationIgnored var pushLinkRefreshing = false
    var today: [PlanningTask] = []
    var upcoming: [PlanningTask] = []
    /// "Als Nächstes": open and not blocked, by priority and due date (server order).
    var upNext: [PlanningTask] = []
    var teams: [Team] = []
    var teamInvitations: [TeamMembership] = []
    /// Localization key of a transient notice (for example after a version conflict).
    var noticeKey: String? { didSet { noticeSubject = nil } }
    /// The entry a refused change belongs to, shown under the reason.
    var noticeSubject: String?
    /// Counts refused queued changes so an open card reads its entry again.
    var rejectionCount = 0
    /// Assignments on their way: every list shows the person from the tap on.
    var pendingAssignees: [UUID: UUID?] = [:]
    /// Handovers on their way: what the line shows until the server answered.
    var handedOver: [UUID: UUID?] = [:]
    /// Account appearance (`/v1/me/preferences`, shared with the PWA); cached on the device so the app starts in it.
    var colorScheme: ColorSchemeChoice = ColorSchemeChoice(rawValue: UserDefaults.standard.string(forKey: "appearance.colorScheme") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(colorScheme.rawValue, forKey: "appearance.colorScheme")
            Tone.shared.cream = colorScheme == .cream
        }
    }

    // Sync (local store + background sync; REST fallback if the server has no usable sync feed)
    enum SyncStatus { case idle, syncing, offline }
    var syncStatus: SyncStatus = .idle
    /// Changes waiting to be sent.
    var pendingChanges = 0
    /// Everything not yet confirmed by the server: queued sync mutations plus outbox edits.
    var unsentChanges: Int { pendingChanges + legacyOutboxSnapshot.pending }
    /// First unresolved `version_conflict` (the user decides: keep mine / use server).
    var conflict: QueuedMutation?
    var engine: SyncEngine?
    /// Offline outbox for planning and label edits (REST-only on the server; see `PlanningOutbox`).
    var outbox: PlanningOutbox?
    /// What the REST outbox still has to send (older servers, and entries from before the update until they moved).
    private(set) var legacyOutboxSnapshot = OutboxSnapshot()
    /// Queued planning/label mutations of the sync engine (contract 1.4.0).
    private(set) var syncMetaOverlay = OutboxSnapshot()
    /// Planning and labels as confirmed by the sync feed; only meaningful while `metaFromFeed`.
    private(set) var feedPlanning: [UUID: PlanningData] = [:]
    private(set) var feedLabels: [SyncLabel] = []
    /// The server delivers planning and labels in the feed (contract 1.4.0): `TaskMeta` needs no REST fetches for them.
    private(set) var metaFromFeed = false
    /// What is still to be sent, laid over the confirmed planning and labels by `TaskMeta` (outbox plus sync queue).
    var outboxSnapshot: OutboxSnapshot {
        var o = legacyOutboxSnapshot
        let m = syncMetaOverlay
        for (t, d) in m.planning { o.planning[t] = d }
        for (t, ids) in m.labelAdds { o.labelAdds[t, default: []].formUnion(ids); o.labelRemoves[t]?.subtract(ids) }
        for (t, ids) in m.labelRemoves { o.labelRemoves[t, default: []].formUnion(ids); o.labelAdds[t]?.subtract(ids) }
        o.newLabels = m.newLabels
        let edits = LabelEditing.merged(legacy: o, engine: m)
        o.renamedLabels = edits.renamedLabels; o.deletedLabels = edits.deletedLabels
        return o
    }
    /// Bumped when confirmed planning/labels may have changed (lists refresh their metadata).
    var metaRevision = 0
    /// Cache file of `TaskMeta` (planning and labels as last confirmed), next to the sync store.
    var metaCacheURL: URL?
    var hasEngine: Bool { engine != nil && !usesREST }
    var syncLoop: Task<Void, Never>?
    /// True when the sync feed is unavailable and everything goes through REST like before the sync engine.
    private(set) var usesREST = false
    private static let syncInterval: Duration = .seconds(30)

    @ObservationIgnored private let tokenStoreForServer: (URL) -> any TokenStore
    @ObservationIgnored private let networkSession: URLSession

    init(session: URLSession? = nil, tokenStoreForServer: ((URL) -> any TokenStore)? = nil) {
        networkSession = session ?? Self.session
        #if DEBUG
        // A debug server given by the environment counts from the first launch (no warm-up launch to save it to UserDefaults first).
        let initialURL = URL(string: ProcessInfo.processInfo.environment["TODO_DEBUG_SERVER"] ?? AppConfig.savedBaseURL)
        #else
        let initialURL = URL(string: AppConfig.savedBaseURL)
        #endif
        let debugStore = InMemoryTokenStore(token: ProcessInfo.processInfo.environment["TODO_DEBUG_TOKEN"])
        self.tokenStoreForServer = tokenStoreForServer ?? { url in
            #if DEBUG
            if ProcessInfo.processInfo.environment["TODO_DEBUG_TOKEN"] != nil,
               initialURL.map({ ServerIdentity.origin($0) }) == ServerIdentity.origin(url) { return debugStore }
            #endif
            return SessionStores.forServer(ServerIdentity.origin(url))
        }
        fence.current = sessionGeneration
    }

    /// Retries once after ~3 s on 1004 notAssociated (swcd has not confirmed the AASA right after install).
    private let passkey = RetryingPasskey(PlatformPasskey())

    /// The client of the current session: it stops working (nothing sent, late answers become `CancellationError`) as soon
    /// as the session ends. nil while a sign-out runs, so the old screens cannot start anything new.
    var client: APIClient? {
        guard signOutsRunning == 0, let client = unboundClient else { return nil }
        let generation = sessionGeneration, fence = fence
        var bound = client.bound { fence.current == generation }
        if phase == .signedIn { bound.cache = cache }
        return bound
    }

    private var unboundClient: APIClient? {
        guard let url = URL(string: serverURL), url.scheme != nil, url.host != nil else { return nil }
        return APIClient(baseURL: url, session: networkSession, tokenStore: tokenStoreForServer(url))
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        // Room for the tapped screen next to what is fetched ahead of it and the live long poll: with the default of 6
        // (HTTP/1.1) a tapped card queued behind the prefetch for seconds.
        config.httpMaximumConnectionsPerHost = 16
        return URLSession(configuration: config)
    }()

    /// Last signed-in account, so a launch without network can still open the local store.
    /// Also read by an answered call before the session is open (card 6135A4BD).
    private(set) var cachedUser: User? {
        get { UserDefaults.standard.data(forKey: "cachedUser." + serverURL).flatMap { try? JSONDecoder().decode(User.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "cachedUser." + serverURL) }
    }

    var selectedProjectID: UUID? {
        get { if case .project(let id) = selection { id } else { nil } }
        set { selection = newValue.map(SidebarItem.project) }
    }

    var tree: [ProjectNode] { ProjectTree.build(projects) }

    func start() async {
        logStart("start")
        PushCoordinator.shared.model = self
        #if DEBUG
        DebugLaunch.seedSession(model: self)
        Task { await DebugLaunch.scheduleLocalPushIfRequested() }
        DebugLaunch.deliverResponseIfRequested()
        #if os(iOS)
        DebugLaunch.deliverVoIPPushIfRequested()
        #endif
        #if os(macOS)
        DebugLaunch.snapshotIfRequested()
        if DebugLaunch.renderRequested { Task { await DebugLaunch.renderIfRequested(model: self) } }
        #endif
        defer { Task { await DebugLaunch.navigate(model: self) } }
        #endif
        guard let client, client.hasStoredSession() else { phase = .signedOut; await refreshCapabilities(); return }
        let generation = sessionGeneration
        // A known account opens from the local store at once; the server confirms the session meanwhile.
        if let cached = cachedUser {
            async let check: Void = confirmSession(client, cached: cached, generation: generation)
            await openSession(cached, signingIn: false)
            await check
            return
        }
        do {
            let result = try await client.me()
            guard generation == sessionGeneration else { return }
            await openSession(result, signingIn: false)
        } catch APIError.unauthorized {
            guard generation == sessionGeneration else { return }
            try? await client.logout()
            guard generation == sessionGeneration else { return }
            await PushCoordinator.shared.accountWillSignOut(client: nil, userID: nil, keepNotifications: true)
            phase = .signedOut
            await refreshCapabilities()
        } catch {
            guard generation == sessionGeneration else { return }
            phase = .signedOut
            errorKey = error is CancellationError ? nil : "error.network"
        }
    }

    /// Checks a session that was opened from the local store. Offline: keep working, sync when the server is back.
    private func confirmSession(_ client: APIClient, cached: User, generation: UUID) async {
        do {
            let result = try await client.me()
            guard generation == sessionGeneration else { return }
            if result.id == cached.id { user = result; cachedUser = result } else { await openSession(result) }
        } catch APIError.unauthorized {
            guard generation == sessionGeneration else { return }
            await logout(preservingLocalData: true); errorKey = "error.sessionExpired"
        } catch {}
    }

    func refreshCapabilities() async {
        errorKey = nil
        // No session involved (and the login screen asks while a second sign-out may still run).
        guard let client = unboundClient else { errorKey = "error.invalidServer"; return }
        AppConfig.savedBaseURL = serverURL
        let generation = sessionGeneration
        do {
            let result = try await client.capabilities()
            guard generation == sessionGeneration else { return }
            capabilities = result
        } catch is CancellationError {
            // The login screen went away while asking.
        } catch {
            guard generation == sessionGeneration else { return }
            capabilities = nil; errorKey = "error.network"
        }
    }

    private func run(_ work: (APIClient) async throws -> User) async {
        guard let url = URL(string: serverURL), url.scheme != nil, url.host != nil, !busy else { return }
        let loginTokens = InMemoryTokenStore()
        let client = APIClient(baseURL: url, session: networkSession, tokenStore: loginTokens)
        let generation = sessionGeneration
        busy = true; errorKey = nil; errorDetail = nil
        defer { busy = false }
        do {
            let result = try await work(client)
            guard generation == sessionGeneration else { return }
            if let token = try loginTokens.load() { try tokenStoreForServer(url).save(token) }
            await openSession(result)
        } catch is CancellationError {
        } catch {
            guard generation == sessionGeneration else { return }
            errorKey = Self.key(for: error); errorDetail = Self.detail(for: error)
        }
    }

    private static let lastAccountKey = "session.lastAccount"

    /// Every way into the app. Signing in with a different account (or server) than the last one starts without the
    /// previous account's appearance, notifications and tapped link, also after an expired session that kept them. A launch
    /// with a stored session (`signingIn: false`) is no switch.
    private func openSession(_ account: User, signingIn: Bool = true) async {
        // A sign-in ends whatever the signed-out screens still have on the way. A launch changes no session: `start()` also
        // runs again for a reopened window, and the running session's clients (live refresh) must stay valid.
        if signingIn { sessionGeneration = UUID() }
        let origin = URL(string: serverURL).map(ServerIdentity.origin) ?? serverURL
        let identity = origin + "|" + account.id.uuidString
        if signingIn, let last = UserDefaults.standard.string(forKey: Self.lastAccountKey), last != identity {
            colorScheme = .system
            PushCoordinator.shared.forgetNotifications()
        }
        UserDefaults.standard.set(identity, forKey: Self.lastAccountKey)
        user = account
        cachedUser = account
        openCache(for: account)
        logStart("session opening")
        await beginSync()  // shows the first screen once the last state is there
    }

    /// Recovery with a one-time code issued by an admin: redeem, create a new passkey for the existing account
    /// (iCloud Keychain on this device), then sign in with it. If creating the passkey fails after the code was
    /// redeemed, the restricted bearer is kept so the user can retry without a new code (it expires after minutes).
    func recover(code: String, passkeyName: String) async {
        guard let url = URL(string: serverURL), url.scheme != nil, url.host != nil, !busy else { return }
        let loginTokens = InMemoryTokenStore()
        let client = APIClient(baseURL: url, session: networkSession, tokenStore: loginTokens)
        busy = true; errorKey = nil; errorDetail = nil
        defer { busy = false }
        let generation = sessionGeneration
        if let t = recoveryToken, t.expiresAt <= Date() { recoveryToken = nil }
        do {
            if recoveryToken == nil {
                do {
                    let redeemed = try await client.redeemRecovery(code: code)
                    guard generation == sessionGeneration else { return }
                    recoveryToken = redeemed
                }
                catch is CancellationError { throw CancellationError() }
                catch { throw RecoveryStepError.redeem(error) }
            }
            guard let bearer = recoveryToken?.token else { return }
            do {
                let name = passkeyName.trimmingCharacters(in: .whitespacesAndNewlines)
                try await client.registerRecoveryPasskey(
                    bearer: bearer, passkeyName: name.isEmpty ? nil : name, authenticator: passkey)
            } catch APIError.unauthorized {
                guard generation == sessionGeneration else { return }
                recoveryToken = nil
                throw RecoveryStepError.expired
            }
            guard generation == sessionGeneration else { return }
            recoveryToken = nil
            let result = try await client.loginWithPasskey(authenticator: passkey)
            guard generation == sessionGeneration else { return }
            if let token = try loginTokens.load() { try tokenStoreForServer(url).save(token) }
            await openSession(result)
        } catch RecoveryStepError.redeem(let e) {
            guard generation == sessionGeneration else { return }
            errorKey = Self.recoveryRedeemKey(for: e); errorDetail = Self.detail(for: e)
        } catch RecoveryStepError.expired {
            guard generation == sessionGeneration else { return }
            errorKey = "error.recovery.expired"
        } catch is CancellationError {
        } catch {
            guard generation == sessionGeneration else { return }
            errorKey = Self.key(for: error); errorDetail = Self.detail(for: error)
        }
    }

    private enum RecoveryStepError: Error { case redeem(any Error), expired }

    func resetRecovery() { recoveryToken = nil; errorKey = nil; errorDetail = nil }

    static func recoveryRedeemKey(for error: Error) -> String {
        switch error as? APIError {
        case .unauthorized, .forbidden, .notFound, .invalidInput, .conflict: "error.recovery.invalidCode"
        default: key(for: error)
        }
    }

    /// Small raw-cause line for support/diagnosis; nil when the localized text says everything.
    static func detail(for error: Error) -> String? {
        switch error as? APIError {
        case .passkey(let f): "ASAuthorizationError \(f.code) \u{00B7} \(f.detail)"
        case .passkeyFailed(let text): String(text.prefix(200))
        case .server(let status, let reason): "HTTP \(status)" + (reason.map { " \u{00B7} \($0)" } ?? "")
        case .transport(let text): String(text.prefix(200))
        default: nil
        }
    }

    func loginWithPasskey() async { await run { try await $0.loginWithPasskey(authenticator: passkey) } }

    func register(token: String, displayName: String) async {
        await run { try await $0.registerWithPasskey(token: token, displayName: displayName, authenticator: passkey) }
    }

    func loginWithPassword(username: String, password: String) async {
        await run { try await $0.passwordLogin(username: username, password: password) }
    }

    /// Sign-out asked for by the person (every "Abmelden"); session expiry goes to `logout(preservingLocalData:)`.
    func requestLogout(from surface: LogoutSurface = .main) async {
        if unsentChanges > 0 { logoutPrompt = LogoutPrompt(unsent: unsentChanges, surface: surface) } else { await logout() }
    }

    /// `preservingLocalData`: the session expired; queue, cache and notifications stay for the same account signing in again.
    func logout(preservingLocalData: Bool = false) async {
        signOutsRunning += 1
        let completed = await endSession(preservingLocalData: preservingLocalData)
        signOutsRunning -= 1
        if completed { await refreshCapabilities() }
    }

    /// False if something else (another sign-out, a server change) took over meanwhile.
    private func endSession(preservingLocalData: Bool) async -> Bool {
        sessionGeneration = UUID()
        logoutPrompt = nil
        let generation = sessionGeneration
        let logoutClient = unboundClient, logoutUserID = user?.id
        let oldMetaCacheURL = metaCacheURL
        let oldEngine = engine, oldOutbox = outbox
        engine = nil; outbox = nil
        let oldCache = cache
        cache = nil; settled = []; sentAnswers = [:]; sentDecisions = [:]; settledAt = [:]; commandSnapshots = [:]; cardSnapshots = [:]; countCaps = [:]; prefetched = []; thumbnailDownloads = [:]
        // First thing: nothing of the account stays on disk, even if a later step of the sign-out hangs.
        if !preservingLocalData { oldCache?.remove() }
        await oldEngine?.invalidate()
        await oldOutbox?.invalidate()
        initialDataLoaded = false
        await PushCoordinator.shared.accountWillSignOut(client: logoutClient, userID: logoutUserID, keepNotifications: preservingLocalData)
        syncLoop?.cancel(); syncLoop = nil
        if !preservingLocalData {
            try? await oldEngine?.reset()
            try? await oldOutbox?.reset()
            if let url = oldMetaCacheURL { try? FileManager.default.removeItem(at: url) }
        }
        guard generation == sessionGeneration else { return false }
        metaCacheURL = nil
        outbox = nil; legacyOutboxSnapshot = OutboxSnapshot(); syncMetaOverlay = OutboxSnapshot(); feedPlanning = [:]; feedLabels = []; metaFromFeed = false
        engine = nil; usesREST = false; syncStatus = .idle; pendingChanges = 0; conflict = nil
        try? await logoutClient?.logout()
        guard generation == sessionGeneration else { return false }
        VoicePlayer.clearCache()
        AttachmentsModel.clearPreviewCache()
        cachedUser = nil
        user = nil; projects = []; tasks = []; columns = []; displayPrefs = [:]; pendingPrefs = [:]; today = []; upcoming = []; upNext = []; upNextFailed = false; teams = []; teamInvitations = []; commandSummary = nil; chatUnread = nil; deniedCards = []; checkedCards = []; attentionStale = false; runningCards = []; selection = nil
        reviewUndo = nil; reviewUndoClosed = []; callLog.reset()
        assistant = AssistantModel(); projectChatRequest = nil; chatConversationRequest = nil
        path = []; detailDrafts = [:]; confirmationFocus = nil; roleAskFocus = nil; cardFocus = nil; deployPlanRequest = nil; directory = AssigneeDirectory(); overviewFilters = [:]; noticeKey = nil; pendingAssignees = [:]; handedOver = [:]; agendaLoaded = false
        systemStatus.reset()
        if !preservingLocalData { colorScheme = .system }
        phase = .signedOut
        return true
    }

    // MARK: Data

    // MARK: Sync

    private func storePath(for user: User) -> String? {
        guard let dir = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Todo", isDirectory: true)
        else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // One database per server and account; a different account never sees another one's cache.
        return dir.appendingPathComponent("sync-\(Self.fileSafe(serverURL))-\(user.id.uuidString).sqlite").path
    }

    /// Opens the local store, shows what is cached right away, then syncs and keeps syncing in the background.
    /// Falls back to REST if the store cannot be opened.
    private func beginSync() async {
        syncLoop?.cancel()
        initialDataLoaded = false
        Task { await pushSync() }
        let generation = sessionGeneration
        guard let client, let user, let path = storePath(for: user),
            let store = try? SQLiteSyncStore(path: path), let engine = try? SyncEngine(client: client, store: store)
        else {
            usesREST = true; loadPrefsCache(); await showRemembered()
            guard generation == sessionGeneration else { return }
            phase = .signedIn
            await reloadREST()
            initialDataLoaded = true; openPendingPushLink()
            await refreshServerState(); return
        }
        self.engine = engine
        metaCacheURL = URL(fileURLWithPath: path + ".meta.json")
        outbox = PlanningOutbox(store: FileOutboxStore(url: URL(fileURLWithPath: path + ".outbox.json")))
        let outboxCached = await outbox?.snapshot() ?? OutboxSnapshot()
        guard generation == sessionGeneration, self.engine === engine else { return }
        legacyOutboxSnapshot = outboxCached
        usesREST = false
        loadPrefsCache()
        let cached = await engine.snapshot()
        guard generation == sessionGeneration, self.engine === engine else { return }
        logStart("local store read, \(cached.tasks.count) cards")
        // A cache that already holds feed planning (contract 1.4.0) serves chips and due dates offline right away.
        metaFromFeed = !cached.planning.isEmpty
        publish(cached)
        await showRemembered()
        guard generation == sessionGeneration, self.engine === engine else { return }
        // Only now: the first screen opens with the last state (tasks, due dates, "Für dich"), so nothing moves afterwards.
        phase = .signedIn
        logStart("first screen")
        // A cached project is enough to open a tapped notification right away, also without network.
        openPendingPushLink()
        await syncNow()
        guard generation == sessionGeneration, self.engine === engine else { return }
        selectDefaultIfNeeded()
        initialDataLoaded = true
        openPendingPushLink()
        Task { await preload() }
        syncLoop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.syncInterval)
                if Task.isCancelled { return }
                await self?.syncNow()
            }
        }
    }

    func publish(_ snap: SyncSnapshot) {
        projects = snap.projects
        tasks = snap.tasks.map { pendingAssignees[$0.id].map($0.with(assignee:)) ?? $0 }
        overlayAgenda()
        columns = snap.columns
        pendingChanges = snap.pending
        conflict = snap.conflicts.first
        syncMetaOverlay = snap.metaOverlay
        if metaFromFeed {
            if feedPlanning != snap.planning { feedPlanning = snap.planning }
            if feedLabels != snap.labels { feedLabels = snap.labels }
        }
    }

    private func selectDefaultIfNeeded() {
        if selection == nil || (selectedProjectID != nil && !projects.contains(where: { $0.id == selectedProjectID })) {
            selection = .feed
        }
    }

    /// Sends queued changes, pulls the feed and refreshes the lists. Offline is not an error: cached data stays.
    func syncNow() async {
        guard let engine, !usesREST else { return }
        let generation = sessionGeneration
        func isCurrent() -> Bool { generation == sessionGeneration && self.engine === engine }
        let previous = syncStatus
        syncStatus = .syncing
        do {
            await migrateOutboxToEngine()
            guard isCurrent() else { return }
            let report = try await engine.sync()
            guard isCurrent() else { return }
            await handOverUnsupported(engine)
            guard isCurrent() else { return }
            let support = await engine.planningSyncSupport
            guard isCurrent() else { return }
            if (support == .supported) != metaFromFeed {
                metaFromFeed = support == .supported
                if !metaFromFeed { feedPlanning = [:]; feedLabels = [] }
                metaRevision += 1
            }
            var snap = await engine.snapshot()
            guard isCurrent() else { return }
            let rejected = snap.rejected
            var entries: [String] = []
            for q in rejected {
                // The title the person saw; a refused new card only exists in the queued change.
                entries.append(q.mutation.title ?? q.mutation.name ?? snap.tasks.first { $0.id == q.mutation.id }?.title ?? "")
                snap = (try? await engine.dismiss(q.id)) ?? snap
            }
            guard isCurrent() else { return }
            publish(snap)
            if let first = rejected.first {
                noticeKey = Self.key(rejection: first.reason)
                noticeSubject = entries.filter { !$0.isEmpty }.joined(separator: ", ")
                rejectionCount += 1
            }
            syncStatus = report.offline ? .offline : .idle
            selectDefaultIfNeeded()
            if !report.offline {
                await flushOutbox()
                guard isCurrent() else { return }
                await reloadAgenda()
                guard isCurrent() else { return }
                await refreshServerState()
            }
        } catch APIError.unauthorized {
            guard isCurrent() else { return }
            await logout(preservingLocalData: true); errorKey = "error.sessionExpired"
        } catch is CancellationError {
            // The screen that asked went away (pull to refresh, then another tab): neither offline nor still busy.
            if isCurrent() { syncStatus = previous == .syncing ? .idle : previous }
        } catch {
            guard isCurrent() else { return }
            // No usable feed (older server, decoding or store problem): use REST for everything.
            syncLoop?.cancel(); syncLoop = nil
            usesREST = true; syncStatus = .idle; pendingChanges = 0; conflict = nil
            await reloadREST()
        }
    }

    // MARK: Planning and label edits (outbox)

    /// Queues a full replacement of the task's planning (optimistic; sent as soon as the server is reachable).
    /// Without a sync engine (REST fallback) it is sent directly. Returns false if that fails.
    @discardableResult
    func savePlanning(taskID: UUID, _ data: PlanningData) async -> Bool {
        if await queueMeta({ try await $0.setPlanning(taskID, data) }) { return true }
        if let outbox, !usesREST {
            do {
                try await outbox.setPlanning(taskID: taskID, data)
                await outboxChanged()
                return true
            } catch is CancellationError { return false }
            catch { noticeKey = "error.localSave"; return false }
        }
        guard let client else { return false }
        do { apply(try await client.setPlanning(taskID: taskID, data).task); await reloadAgenda(); metaRevision += 1; return true }
        catch { await handle(error); return false }
    }

    /// Calendar write while the server cannot be reached (card 8CECAD24): goes into the sync queue as `task.planning` with
    /// duration and all-day (contract 1.5.0) and is sent on reconnect; a conflict on replay shows the usual sync dialog.
    /// False if it cannot be queued (REST fallback, server before 1.4.0, unknown card, `null` duration).
    func queueSchedule(taskID: UUID, _ patch: SchedulePatch) async -> Bool {
        await queueMeta { try await $0.setSchedule(taskID, patch) }
    }

    func setLabel(_ label: TaskLabel, on taskID: UUID, enabled: Bool) async {
        if await queueMeta({ e in try await e.setLabel(await e.resolvedLabelID(label), on: taskID, enabled: enabled) }) { return }
        if let outbox, !usesREST {
            do {
                if enabled { try await outbox.addLabel(label.id, toTask: taskID) } else { try await outbox.removeLabel(label.id, fromTask: taskID) }
                await outboxChanged()
            } catch is CancellationError {} catch { noticeKey = "error.localSave" }
            return
        }
        guard let client else { return }
        do {
            if enabled { try await client.addLabel(label.id, toTask: taskID) } else { try await client.removeLabel(label.id, fromTask: taskID) }
            metaRevision += 1
        } catch { await handle(error) }
    }

    /// Renames a label (card 9E4572D1). Returns why the name is refused (nothing is queued then); nil when it was queued, sent
    /// or needed nothing (same name). Shows at once through the overlay, the server follows with the sync.
    func renameLabel(_ label: TaskLabel, to input: String) async -> LabelNameError? {
        switch LabelEditing.checkRename(input, of: label) {
        case .invalid(let reason): return reason
        case .unchanged: return nil
        case .valid(let name):
            if await queueMeta({ try await $0.renameLabel(label.id, name: name) }) { return nil }
            guard let client else { return nil }
            do { _ = try await client.renameLabel(label.id, version: label.version, name: name); metaRevision += 1 }
            catch { await handle(error) }
            return nil
        }
    }

    /// Deletes a label everywhere (the tasks keep existing, they only lose the label). The caller has asked for confirmation.
    func deleteLabel(_ label: TaskLabel) async {
        if await queueMeta({ try await $0.deleteLabel(label.id) }) { return }
        guard let client else { return }
        do { try await client.deleteLabel(label.id); metaRevision += 1 }
        catch { await handle(error) }
    }

    /// Adds a label by name: reuses a known one, otherwise it is created on the server during the replay.
    func addLabel(named name: String, to taskID: UUID, known: [TaskLabel]) async {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if let match = known.first(where: { $0.name.lowercased() == name.lowercased() }) { await setLabel(match, on: taskID, enabled: true); return }
        if await queueMeta({ try await $0.addLabel(named: name, to: taskID) }) { return }
        if let outbox, !usesREST {
            do {
                try await outbox.addLabel(named: name, toTask: taskID)
                await outboxChanged()
            } catch is CancellationError {} catch { noticeKey = "error.localSave" }
            return
        }
        guard let client else { return }
        do { let l = try await client.createLabel(name: name); try await client.addLabel(l.id, toTask: taskID); metaRevision += 1 }
        catch { await handle(error) }
    }

    /// Planning/label edits go into the sync queue while the server speaks contract 1.4.0 (or is not known yet to
    /// predate it). Returns false when the REST outbox has to take the edit.
    private func queueMeta(_ edit: (SyncEngine) async throws -> SyncSnapshot) async -> Bool {
        guard let engine, !usesREST, await engine.planningSyncSupport != .unsupported else { return false }
        let generation = sessionGeneration
        guard let snap = try? await edit(engine) else { return false }
        guard generation == sessionGeneration, self.engine === engine else { return true }
        publish(snap)
        metaRevision += 1
        Task { await syncNow() }
        return true
    }

    /// Moves outbox entries written by earlier builds (or while the server was old) into the sync queue, so planning
    /// edits keep their order and merge with newer ones. An entry leaves the outbox only after the queue has it.
    private func migrateOutboxToEngine() async {
        guard let engine, let outbox, await engine.planningSyncSupport != .unsupported else { return }
        let generation = sessionGeneration
        for op in await outbox.pendingOps() {
            guard generation == sessionGeneration, self.engine === engine else { return }
            let queued: SyncSnapshot?
            switch op.kind {
            case .setPlanning:
                guard let data = op.planning else { continue }
                queued = try? await engine.setPlanning(op.taskID, data)
            case .addLabel:
                guard let l = op.labelID else { continue }
                queued = try? await engine.setLabel(l, on: op.taskID, enabled: true)
            case .removeLabel:
                guard let l = op.labelID else { continue }
                queued = try? await engine.setLabel(l, on: op.taskID, enabled: false)
            case .addLabelNamed:
                guard let n = op.labelName else { continue }
                queued = try? await engine.addLabel(named: n, to: op.taskID)
            }
            if queued != nil {
                do { try await outbox.dismiss(op.id) }
                catch is CancellationError { return }
                catch { noticeKey = "error.localSave"; return }
            }  // an unknown task stays in the outbox
        }
        let snap = await outbox.snapshot()
        guard generation == sessionGeneration, self.engine === engine else { return }
        legacyOutboxSnapshot = snap
    }

    /// The server predates contract 1.4.0: planning/label entries parked by the engine move to the REST outbox.
    private func handOverUnsupported(_ engine: SyncEngine) async {
        let generation = sessionGeneration
        let parked = await engine.unsupportedMutations()
        guard generation == sessionGeneration, self.engine === engine, !parked.isEmpty, let outbox else { return }
        do { try await outbox.adopt(parked.map(\.mutation)) }
        catch is CancellationError { return }
        catch { noticeKey = "error.localSave"; return }
        for q in parked { _ = try? await engine.dismiss(q.id) }
        let snap = await outbox.snapshot()
        guard generation == sessionGeneration, self.engine === engine else { return }
        legacyOutboxSnapshot = snap
        Task { await flushOutbox() }
    }

    private func outboxChanged() async {
        let generation = sessionGeneration
        let snap = await outbox?.snapshot() ?? OutboxSnapshot()
        guard generation == sessionGeneration else { return }
        legacyOutboxSnapshot = snap
        Task { await flushOutbox() }
    }

    /// Replays the outbox after the sync queue (tasks created offline have to exist on the server first).
    func flushOutbox() async {
        guard let outbox, let client, !usesREST else { return }
        let generation = sessionGeneration
        let current = await outbox.snapshot()
        guard generation == sessionGeneration else { return }
        guard current.pending > 0 || !current.rejected.isEmpty else { return }
        let waiting = await engine?.queuedEntityIDs() ?? []
        do {
            let report = try await outbox.flush(client: client, skipping: waiting)
            guard generation == sessionGeneration else { return }
            for confirmed in report.confirmed where tasks.first(where: { $0.id == confirmed.task.id })?.version != confirmed.task.version {
                apply(confirmed.task)
            }
            let rejected = await outbox.snapshot().rejected
            guard generation == sessionGeneration else { return }
            for op in rejected { try await outbox.dismiss(op.id) }
            if let first = rejected.first {
                noticeKey = Self.key(rejection: first.reason)
                noticeSubject = rejected.compactMap { op in tasks.first { $0.id == op.taskID }?.title }.joined(separator: ", ")
                rejectionCount += 1
            }
            let snap = await outbox.snapshot()
            guard generation == sessionGeneration else { return }
            legacyOutboxSnapshot = snap
            if report.sent > 0 || !rejected.isEmpty { metaRevision += 1; await reloadAgenda() }
            if report.offline { syncStatus = .offline }
        } catch APIError.unauthorized {
            guard generation == sessionGeneration else { return }
            await logout(preservingLocalData: true); errorKey = "error.sessionExpired"
        } catch is CancellationError {
            // Cancelled on the way: the change stays queued.
        } catch {
            guard generation == sessionGeneration else { return }
            noticeKey = "error.localSave"
        }
    }

    func resolveConflict(keepMine: Bool) async {
        guard let engine, let c = conflict else { return }
        let generation = sessionGeneration
        if let snap = try? await engine.resolveConflict(c.id, keepMine: keepMine),
           generation == sessionGeneration, self.engine === engine { publish(snap) }
        guard generation == sessionGeneration else { return }
        await syncNow()
    }

    func queueChange(_ change: (SyncEngine) async throws -> SyncSnapshot) async -> Bool {
        guard let engine, !usesREST else { return false }
        let generation = sessionGeneration
        do {
            let snap = try await change(engine)
            guard generation == sessionGeneration, self.engine === engine else { return true }
            publish(snap)
        } catch is CancellationError { return true }
        catch { noticeKey = "error.generic"; return true }
        Task { await syncNow() }
        return true
    }

    func reload() async {
        if engine != nil, !usesREST { await syncNow() } else { await reloadREST() }
    }

    func reloadREST() async {
        guard let client else { return }
        let generation = sessionGeneration
        do {
            async let p = client.projects()
            async let t = client.tasks()
            let result = try await (p, t)
            guard generation == sessionGeneration else { return }
            (projects, tasks) = result
            if selection == nil || (selectedProjectID != nil && !projects.contains(where: { $0.id == selectedProjectID })) {
                selection = .feed
            }
            await reloadAgenda()
            await refreshServerState()
        } catch {
            guard generation == sessionGeneration else { return }
            await handle(error)
        }
    }

    /// Today/upcoming come from the server (calendar day in the device time zone). Failures only keep the old lists.
    func reloadAgenda() async {
        guard let client else { return }
        let generation = sessionGeneration
        async let t = client.today()
        async let u = client.upcoming()
        async let n = client.upNext()
        var nextOutcome = UpNextOutcome.loaded
        var next: [PlanningTask]?
        do { next = try await n } catch { nextOutcome = UpNextOutcome(error: error) }
        let result = await (try? t, try? u)
        guard generation == sessionGeneration else { return }
        // A cancelled load (view left, pull given up) is no answer: no error, no "loaded" either, the lists keep their state.
        if nextOutcome == .cancelled { return }
        if let t = result.0 { today = t }
        if let u = result.1 { upcoming = u }
        if let next { upNext = next }
        overlayAgenda()
        upNextFailed = nextOutcome.failed(previous: upNextFailed)
        agendaLoaded = true
    }

    /// The last "Als Nächstes" load did not answer (the view then says so and offers "Neu laden" instead of "Nichts offen").
    var upNextFailed = false

    /// False until the first agenda load finished (lists show skeleton rows instead of an empty state).
    var agendaLoaded = false

    /// Open questions, pending reviews, role requests and waiting deploys across the account (badge on the command-center entry).
    var commandSummary: CommandSummary?
    var attentionCount: Int { (commandSummary.map(shown)?.waitingForMe ?? 0) + waitingDeploys().count }

    /// The last review decision that can still be taken back (bar at the bottom while the server's undo window lasts).
    var reviewUndo: ReviewUndoOffer?
    /// Tasks whose offer ended by an undo or a refusal (409): a reload with a stale context must not offer them again while the server still reports `undoUntil`.
    var reviewUndoClosed: Set<UUID> = []
    /// Counts finished undos so open lists and card details reload.
    var reviewUndoGeneration = 0

    /// Lage-Ampel of the watcher (bar on "Für dich" and in the sidebar).
    let systemStatus = SystemStatusModel()

    /// Offline or a server error keeps the chip and asks again next time.
    func checkCardAccess(_ id: UUID) async {
        guard let client, checkedCards.insert(id).inserted else { return }
        let generation = sessionGeneration
        let answer = await client.mayReadCard(taskID: id)
        guard generation == sessionGeneration else { return }
        if answer == false { deniedCards.insert(id) } else if answer == nil { checkedCards.remove(id) }
    }

    /// "Für dich" as a whole: everything that waits, with the blocking questions among it, and the conversations with news.
    var attentionMark: AttentionMark {
        let blocking = commandSummary?.attentionByProject.values.reduce(0) { $0 + $1.blocking } ?? 0
        var attention = attentionCount
#if os(iOS)
        // The iPhone page is the phone view of the web app, so its mark counts the same things.
        if UIDevice.current.userInterfaceIdiom == .phone {
            attention = (commandSummary.map(shown)?.waitingForMeAsWeb ?? 0) + waitingDeploys().count
        }
#endif
        return .forYou(attention: attention, blocking: blocking, unread: chatUnread)
    }

    /// The last reload of `commandSummary` failed: the sidebar marks may be out of date.
    var attentionStale = false

    /// "n neu" of the project chats (card 10a): per project for the sidebar, `forYou` for the "Für dich" row.
    var chatUnread: ChatUnread?

    /// Light fetch of the chat numbers; a failure (offline, older server without chat) keeps the last value.
    func refreshChatUnread() async {
        guard let client else { return }
        let generation = sessionGeneration
        guard let new = try? await client.chatUnread(), generation == sessionGeneration, new != chatUnread else { return }
        chatUnread = new
    }

    /// Up to three cards of the "Läuft" lane for the agent overview on "Für dich".
    var runningCards: [CommandCard] = []

    /// Light fetch (summary plus the first running cards); failures keep the last value because this is a background refresh.
    func refreshCommandSummary() async {
        guard let client else { return }
        let generation = sessionGeneration
        do {
            let center = try await client.commandCenter(Self.summaryOptions)
            guard generation == sessionGeneration else { return }
            commandSummary = center.summary
            attentionStale = false
            let running = center.lanes?.first { $0.lane == .running }?.cards ?? []
            if running != runningCards { runningCards = running }
            PushCoordinator.shared.updateBadge(attentionCount)
            await refreshChatUnread()
        } catch is CancellationError {
        } catch APIError.notFound {
            // Older server without a command center: no marks, nothing to warn about.
        } catch {
            if generation == sessionGeneration { attentionStale = true }
        }
    }

    func reloadTeams() async {
        guard let client else { return }
        let generation = sessionGeneration
        do {
            async let t = client.teams()
            async let i = client.teamInvitations()
            let result = try await (t, i)
            guard generation == sessionGeneration else { return }
            (teams, teamInvitations) = result
        } catch APIError.transport {
            // Offline: keep the last lists, no alert for a background refresh.
        } catch { await handle(error) }
    }

    func addProject(name: String, parentID: UUID?, groupIDs: [UUID] = [], shareWith: [UUID] = [], remember: RememberedAccess? = nil) async {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard let client, !name.isEmpty else { return }
        let id = UUID()
        var created: UUID?
        if await queueChange({ try await $0.createProject(id: id, name: name, parentID: parentID) }) {
            selectedProjectID = id; created = id
        } else {
            do {
                let p = try await client.createProject(name: name, parentID: parentID)
                projects.append(p); selectedProjectID = p.id; created = p.id
            } catch { await handle(error); return }
        }
        // Card 80738AEA: the person's groups for the new project (PUT /v1/projects/{id}/groups).
        if let created, !groupIDs.isEmpty { await assignGroups(groupIDs, to: created, client: client) }
        // Card 752EA185: "Freigeben für" (Brain, Wächter …), the same as the PWA's new-project dialog. The choice is remembered
        // only once the project exists (as in the PWA), so a failed create leaves the last choice as it was.
        if created != nil, let remember { NewProjectAccess.remember(remember) }
        if let created, !shareWith.isEmpty { await share(created, with: shareWith, client: client) }
    }

    /// Fresh state of the connections and mandates, so a change made meanwhile elsewhere is not overwritten.
    private func share(_ projectID: UUID, with checked: [UUID], client: APIClient) async {
        for attempt in 1...10 {
            do {
                async let grants = client.connections(), mandates = client.brainMandates(), readable = client.projects()
                let plan = try await NewProjectAccess.plan(projectID: projectID, checked: checked, grants: grants, mandates: mandates,
                                                           readable: readable.map(\.id))
                try await NewProjectAccess.apply(plan, projectID: projectID, client: client)
                return
            }
            catch is CancellationError { return }
            catch APIError.notFound where attempt < 10 {
                await syncNow()
                try? await Task.sleep(for: .milliseconds(500))
            } catch { break }
        }
        noticeKey = "projectAccess.error.share"
    }

    /// The groups need the project on the server. Its create may still sit in the sync queue (a `sync()` that finds another
    /// one running returns at once), so an unknown project is retried after a sync; offline ends in the notice.
    private func assignGroups(_ groupIDs: [UUID], to projectID: UUID, client: APIClient) async {
        for attempt in 1...10 {
            do { _ = try await client.setGroupsOfProject(projectID, groupIDs: groupIDs); return }
            catch is CancellationError { return }
            catch APIError.notFound where attempt < 10 {
                await syncNow()
                try? await Task.sleep(for: .milliseconds(500))
            } catch { break }
        }
        noticeKey = "projectGroups.error.assign"
    }

    func renameProject(_ project: Project, to name: String) async {
        guard let client else { return }
        if await queueChange({ try await $0.updateProject(project.id, ProjectUpdate(name: name)) }) { return }
        do { replace(try await client.updateProject(project.id, version: project.version, ProjectUpdate(name: name))) }
        catch { await handle(error) }
    }

    func deleteProject(_ project: Project) async {
        guard let client else { return }
        if await queueChange({ try await $0.deleteProject(project.id) }) { return }
        do { try await client.deleteProject(project.id); await reload() } catch { await handle(error) }
    }

    func addTask(title: String) async {
        let title = title.trimmingCharacters(in: .whitespaces)
        guard let client, let pid = selectedProjectID, !title.isEmpty else { return }
        if await queueChange({ try await $0.createTask(projectID: pid, title: title) }) { return }
        do { tasks.append(try await client.createTask(projectID: pid, title: title)) } catch { await handle(error) }
    }

    /// Creates a task in `projectID` without changing the selection and returns its id (quick-add then sets
    /// planning and labels, which are REST-only). nil if the task could not be created.
    func createTask(projectID: UUID, title: String) async -> UUID? {
        let title = title.trimmingCharacters(in: .whitespaces)
        guard let client, !title.isEmpty else { return nil }
        let id = UUID()
        if await queueChange({ try await $0.createTask(id: id, projectID: projectID, title: title) }) {
            return tasks.contains { $0.id == id } ? id : nil
        }
        do { let t = try await client.createTask(projectID: projectID, title: title); tasks.append(t); return t.id }
        catch { await handle(error); return nil }
    }

    func toggle(_ task: TodoTask) async {
        guard let client else { return }
        if await queueChange({ try await $0.updateTask(task.id, TaskUpdate(status: task.isDone ? .open : .done)) }) { return }
        do {
            let updated = try await client.updateTask(task.id, version: task.version, TaskUpdate(status: task.isDone ? .open : .done))
            if let i = tasks.firstIndex(where: { $0.id == updated.id }) { tasks[i] = updated }
            await reloadAgenda()
        } catch { await handle(error) }
    }

    /// Sets the done state and registers it with the window/shake undo manager (Cmd+Z / shake to undo and redo).
    func setDone(_ id: UUID, _ done: Bool, undoManager: UndoManager?) {
        guard let task = tasks.first(where: { $0.id == id }), task.isDone != done else { return }
        Task { await toggle(task) }
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated { target.setDone(id, !done, undoManager: undoManager) }
        }
        undoManager.setActionName(String(localized: done ? "task.markDone" : "task.markOpen"))
    }

    /// Task detail edits (title, description, status). With the sync engine they are optimistic and queued (they
    /// also work offline); without it they go through REST. Returns the task as it should now be shown.
    func updateTask(_ task: TodoTask, _ update: TaskUpdate) async -> TodoTask? {
        guard let client else { return nil }
        if let engine, !usesREST {
            let generation = sessionGeneration
            do {
                let snap = try await engine.updateTask(task.id, update, expectedVersion: task.version)
                guard generation == sessionGeneration, self.engine === engine else { return nil }
                publish(snap)
                Task { await syncNow() }
                return tasks.first { $0.id == task.id }
            } catch {
                guard generation == sessionGeneration else { return nil }
                await handle(error); return nil
            }
        }
        do {
            let updated = try await client.updateTask(task.id, version: task.version, update)
            if let i = tasks.firstIndex(where: { $0.id == updated.id }) { tasks[i] = updated }
            await reloadAgenda()
            return updated
        } catch { await handle(error); return nil }
    }

    /// Applies a server-confirmed task (for example after a detail edit) to the local lists.
    func apply(_ updated: TodoTask) {
        if engine != nil, !usesREST { Task { await accept(updated) } }
        else if let i = tasks.firstIndex(where: { $0.id == updated.id }) { tasks[i] = updated }
    }

    /// Like `apply`, but returns once the local store holds the new version (the next edit is based on it).
    func accept(_ updated: TodoTask) async {
        if let engine, !usesREST {
            // Queued edits stay on top of the confirmed state, so republish from the engine instead of overwriting.
            let generation = sessionGeneration
            guard (try? await engine.acceptServer(task: updated)) != nil else { return }
            let snap = await engine.snapshot()
            guard generation == sessionGeneration, self.engine === engine else { return }
            publish(snap)
            Task { await syncNow() }
        } else if let i = tasks.firstIndex(where: { $0.id == updated.id }) { tasks[i] = updated }
    }

    func deleteTask(_ task: TodoTask) async {
        guard let client else { return }
        if await queueChange({ try await $0.deleteTask(task.id) }) { return }
        do { try await client.deleteTask(task.id); tasks.removeAll { $0.id == task.id } } catch { await handle(error) }
    }

    private func replace(_ p: Project) {
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p }
    }

    /// Simple conflict policy: the server state wins; reload and tell the user to repeat the change.
    func handle(_ error: Error) async {
        // An answer of a session that has ended meanwhile: nothing to tell the person.
        if error is CancellationError { return }
        switch error as? APIError {
        case .versionConflict:
            noticeKey = "notice.conflict"
            await reload()
        case .unauthorized:
            // A view that saves while it disappears gets a 401 after the sign-out; there is no session left to expire.
            guard phase != .signedOut else { return }
            await logout(preservingLocalData: true); errorKey = "error.sessionExpired"
        default:
            noticeKey = Self.key(for: error)
        }
    }

    /// Shows why a change was refused and which entry it took back.
    func refuse(_ error: Error, entry: String) async {
        noticeKey = nil
        await handle(error)
        if noticeKey != nil { noticeSubject = entry }
    }

    /// Reason of a change the server refused from the queue.
    static func key(rejection reason: String?) -> String {
        switch reason {
        case "forbidden": "error.forbidden"
        case "not_found": "error.notFound"
        default: "notice.syncRejected"
        }
    }

    /// Texts for the 422 codes of a decision with a variant.
    static func key(for error: ReviewVariantError) -> String {
        switch error {
        case .variantRequired: "review.variants.error.required"
        case .unknownVariant: "review.variants.error.unknown"
        case .unexpectedVariant: "review.variants.error.unexpected"
        }
    }

    /// Texts for a refused plan decision (contract pipeline 1.0.0).
    static func key(for error: PlanDecisionError) -> String {
        switch error {
        case .commentRequired: "plan.error.comment"
        case .invalidComment: "plan.error.invalidComment"
        case .planChanged: "plan.error.changed"
        case .planNotPending: "plan.error.decided"
        case .noPlan: "plan.error.none"
        case .ownPlan: "plan.error.own"
        case .notAllowed: "plan.error.notAllowed"
        }
    }

    static func key(for error: Error) -> String {
        switch error as? APIError {
        case .invalidInput(let reason) where reason == "invalid_assignee": "assign.error.invalid"
        case .forbidden(let reason) where reason == "not_the_reviewer": "assign.error.notReviewer"
        case .unauthorized: "error.loginFailed"
        case .forbidden: "error.forbidden"
        case .passwordLoginDisabled: "error.passwordDisabled"
        case .transport: "error.network"
        case .passkeyFailed: "error.passkey"
        case .passkey(let failure): "error.passkey." + failure.kind.rawValue
        case .server(429, _): "error.rateLimited"
        case .notFound: "error.notFound"
        case .invalidInput: "error.invalidInput"
        case .conflict: "error.conflict"
        default: "error.generic"
        }
    }
}

struct RoleAskFocus: Equatable {
    var requestID: UUID?
    var projectID: UUID?
}
