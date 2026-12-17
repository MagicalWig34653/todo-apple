#if os(iOS)
import AVFoundation
import CallKit
import Foundation
import Intents
import PushKit
import TodoCore

/// Seam between CallKit and the conversation (`PhoneCallConversation`). If it throws, the call is reported as missed
/// (so the brain writes its matter as text), ended and shown with its reason on top of the brain thread.
@MainActor protocol CallConversationStarting: AnyObject {
    /// Starts the conversation with the brain. `callID` is the server call that rang (nil: callback from the recents);
    /// the conversation hands it to the server (Frage 686E9F8C). Throws if it cannot start.
    func startConversation(call: UUID, callID: UUID?) async throws
    /// The person hung up (or CallKit reset).
    func endConversation(call: UUID) async
    /// CallKit activated (deactivated) the call's audio session: only while active may the conversation start its audio engine.
    func audioSession(active: Bool)
}

/// The conversation of an answered call or a callback (card 6135A4BD): the same `PhoneCall` and screen as the button
/// "Mit dem Brain sprechen". An answered call hands its `callID` to the server, so the brain knows why it called.
@MainActor final class PhoneCallConversation: CallConversationStarting {
    private var current: UUID?
    private var running: PhoneCall?
    private var audioActive = false

    func startConversation(call: UUID, callID: UUID?) async throws {
        current = call
        // A push may have launched the app without a window: the stored session is enough, no need to wait for one.
        guard let app = CallCoordinator.shared.model, app.client != nil else { throw CancellationError() }
        await app.phone.call?.end()   // one conversation at a time
        guard await app.phone.ready(app) else { throw CancellationError() }
        for _ in 0..<100 where !audioActive { try await Task.sleep(for: .milliseconds(100)) }
        // Hung up meanwhile: nothing opens.
        guard audioActive, current == call else { throw CancellationError() }
        app.phone.begin(app, systemAudio: true, callID: callID)
        guard let phone = app.phone.call else { throw CancellationError() }
        running = phone
        phone.onEnd = { [weak phone] in CallCoordinator.shared.conversationEnded(call: call, failed: phone?.failure != nil) }
        // Started here, not only by the screen: on a locked iPhone no screen appears.
        await phone.start()
        // "answered" counts only once the server talks.
        for _ in 0..<300 where phone.state.phase == .connecting { try await Task.sleep(for: .milliseconds(100)) }
        guard phone.state.phase != .connecting, phone.state.phase != .ended else {
            if phone.failure == nil { await phone.end() }
            throw CancellationError()
        }
    }

    func endConversation(call: UUID) async {
        guard current == call else { return }
        current = nil
        guard let phone = running else { return }
        running = nil
        await phone.end()
        if let entry = CallCoordinator.shared.model?.phone, entry.call === phone { entry.call = nil }
    }

    func audioSession(active: Bool) { audioActive = active }
}

/// PushKit and CallKit around the pure `CallKitLedger` (TodoCore, card 20B90D05): registers the VoIP token with the
/// server, rings on a VoIP push, reports the outcome and calls back from the Phone app's recents. iPhone only.
@MainActor
final class CallCoordinator: NSObject {
    static let shared = CallCoordinator()

    /// Set by `TodoApp` before any VoIP push can arrive (a VoIP push may launch the app in the background).
    weak var model: AppModel?
    let conversation: any CallConversationStarting = PhoneCallConversation()

    private(set) var ledger = CallKitLedger()
    private var registration = PushRegistrationState()
    private var serverUnavailable = false
    private var registry: PKPushRegistry?
    private let provider: CXProvider
    private let controller = CXCallController()
    private var timeouts: [UUID: Task<Void, Never>] = [:]
    private let settings = CallProviderSettings.standard
    #if DEBUG
    /// Simulator UI tests: CallKit shows no incoming call in the simulator (the system ends it at once), so the debug
    /// ring skips the provider and drives the ledger like the system's answer and end actions would (`debugRing`).
    private var simulatesCallKit = false
    #endif

    override private init() {
        let configuration = CXProviderConfiguration()
        configuration.includesCallsInRecents = settings.includesCallsInRecents
        configuration.supportsVideo = settings.supportsVideo
        configuration.maximumCallGroups = settings.maximumCallGroups
        configuration.maximumCallsPerCallGroup = settings.maximumCallsPerCallGroup
        configuration.supportedHandleTypes = [.generic]
        provider = CXProvider(configuration: configuration)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    /// From `application(_:didFinishLaunchingWithOptions:)`: PushKit delivers a pending VoIP push only once a registry
    /// with a delegate exists, so this has to happen at every launch.
    func start() {
        guard registry == nil else { return }
        let registry = PKPushRegistry(queue: .main)
        registry.delegate = self
        registry.desiredPushTypes = [.voIP]
        self.registry = registry
    }

    // MARK: Token registration (same client state as the alert token, own endpoints)

    /// On sign-in, launch and foreground (`AppModel.pushSync`) and when PushKit hands over a new token.
    func register() async {
        guard !serverUnavailable, let model, model.phase == .signedIn, let client = model.client, let userID = model.user?.id,
              let key = registration.pending(userID: userID), let token = registration.tokenHex else { return }
        let request = VoIPRegistration(
            token: token, bundleId: Bundle.main.bundleIdentifier ?? "de.linolaske.todo", environment: PushCoordinator.environment,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
        do {
            let device = try await client.registerVoIPDevice(request)
            let stale = registration.registered(key: key, device: device.id, previous: Self.deviceID(for: userID))
            Self.storeDeviceID(device.id, for: userID)
            if let stale { try? await client.revokeVoIPDevice(stale) }
        } catch {
            if registration.failed(error) == .unavailable { serverUnavailable = true }
        }
    }

    /// Sign-out: this installation stops ringing for the account; the next sign-in registers again.
    func accountWillSignOut(client: APIClient?, userID: UUID?) async {
        registration.reset()
        serverUnavailable = false
        guard let client, let userID, let id = Self.deviceID(for: userID) else { return }
        try? await client.revokeVoIPDevice(id)
        Self.storeDeviceID(nil, for: userID)
    }

    private static func deviceID(for user: UUID) -> UUID? {
        UserDefaults.standard.string(forKey: VoIPRegistration.deviceIDKey(for: user)).flatMap(UUID.init(uuidString:))
    }

    private static func storeDeviceID(_ id: UUID?, for user: UUID) {
        UserDefaults.standard.set(id?.uuidString, forKey: VoIPRegistration.deviceIDKey(for: user))
    }

    // MARK: Incoming VoIP push

    /// PushKit ends the app unless every VoIP push is reported to CallKit right away; the ledger always reports one.
    /// Also the entry of the debug build's `TODO_DEBUG_VOIP_PUSH` (simulators get no VoIP pushes).
    func receiveVoIPPush(_ dictionary: [AnyHashable: Any], completion: @escaping () -> Void) {
        perform(ledger.voipPush(VoIPCallPayload(dictionary: dictionary), call: UUID())[...], pushCompletion: completion)
    }

    #if DEBUG
    /// `TODO_DEBUG_VOIP_ACTION` (simulator UI tests): rings without CallKit, then answers or declines through the same
    /// ledger transitions as `CXAnswerCallAction` / `CXEndCallAction`; anything else leaves it ringing until the timeout.
    func debugCallBack(handle: String?) {
        simulatesCallKit = true
        conversation.audioSession(active: true)
        callBack(handle: handle)
    }

    func debugRing(_ dictionary: [AnyHashable: Any], action: String) {
        simulatesCallKit = true
        let call = UUID()
        perform(ledger.voipPush(VoIPCallPayload(dictionary: dictionary), call: call)[...])
        switch action {
        case "answer":
            conversation.audioSession(active: true)  // no CallKit, so nobody else activates it
            perform((ledger.answer(call) ?? [])[...])
        case "decline": perform((ledger.end(call) ?? [])[...])
        default: break
        }
    }
    #endif

    // MARK: Callback from the Phone app's recents

    /// `INStartCallIntent` from a recents entry, or from Siri once `BrainCallIntentHandler` resolved "Brain mit
    /// Todolino anrufen" (`.continueInApp`): calls the brain back if the handle is ours.
    func callBack(_ activity: NSUserActivity) {
        callBack(handle: (activity.interaction?.intent as? INStartCallIntent)?.contacts?.first?.personHandle?.value)
    }

    func callBack(handle: String?) {
        guard let effects = ledger.callback(handle: handle, call: UUID()) else { return }
        perform(effects[...])
    }

    // MARK: Effects

    /// Runs the ledger's effects in order. Reporting an incoming call is asynchronous; whatever follows it (ending an
    /// unusable call, the ring timer) waits for CallKit's answer, and `pushCompletion` runs once the call is reported.
    private func perform(_ effects: ArraySlice<CallKitEffect>, pushCompletion: (() -> Void)? = nil) {
        guard let effect = effects.first else { pushCompletion?(); return }
        let rest = effects.dropFirst()
        switch effect {
        case .reportIncoming(let call, let callerName):
            #if DEBUG
            if simulatesCallKit { break }
            #endif
            provider.reportNewIncomingCall(with: call, update: update(callerName: callerName)) { error in
                Task { @MainActor in
                    if error != nil {
                        // Do not disturb, blocked or another call: it never rang, which the server counts as missed.
                        self.perform(self.ledger.ringTimedOut(call)[...], pushCompletion: pushCompletion)
                    } else {
                        self.perform(rest, pushCompletion: pushCompletion)
                    }
                }
            }
            return
        case .reportEnded(let call, let reason):
            cancelTimeout(call)
            #if DEBUG
            if simulatesCallKit { break }
            #endif
            provider.reportCall(with: call, endedAt: nil, reason: Self.endedReason(reason))
        case .scheduleRingTimeout(let call, let seconds):
            timeouts[call] = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let self else { return }
                self.perform(self.ledger.ringTimedOut(call)[...])
            }
        case .reportOutcome(let callID, let outcome):
            // A late or repeated outcome answers 409; the server keeps what it decided, nothing to correct here.
            if let client = model?.client { Task { _ = try? await client.reportCallOutcome(callID, outcome) } }
        case .startConversation(let call, let callID):
            cancelTimeout(call)
            Task { await startConversation(call: call, callID: callID) }
        case .endConversation(let call):
            cancelTimeout(call)
            Task { await conversation.endConversation(call: call) }
        case .requestStart(let call, let handle):
            #if DEBUG
            if simulatesCallKit { perform((ledger.startOutgoing(call) ?? [])[...]); break }
            #endif
            let action = CXStartCallAction(call: call, handle: CXHandle(type: .generic, value: handle))
            controller.request(CXTransaction(action: action)) { error in
                guard error != nil else { return }
                Task { @MainActor in self.perform((self.ledger.end(call) ?? [])[...]) }
            }
        case .reportOutgoing(let call, let callerName):
            #if DEBUG
            if simulatesCallKit { break }
            #endif
            provider.reportCall(with: call, updated: update(callerName: callerName))
            provider.reportOutgoingCall(with: call, startedConnectingAt: nil)
        case .reportConnected(let call):
            #if DEBUG
            if simulatesCallKit { break }
            #endif
            provider.reportOutgoingCall(with: call, connectedAt: nil)
        case .showCall(let callID):
            guard let model else { break }
            model.phone.showWhenFailed {
                model.path = []
                model.selection = .brain
                model.callLog.show(callID: callID, app: model)
            }
        }
        perform(rest, pushCompletion: pushCompletion)
    }

    private func startConversation(call: UUID, callID: UUID?) async {
        do {
            try await conversation.startConversation(call: call, callID: callID)
            perform(ledger.conversationStarted(call)[...])
        } catch {
            perform(ledger.conversationEnded(call, failed: true)[...])
        }
    }

    /// For the conversation: it ended by itself (brain finished, connection lost).
    func conversationEnded(call: UUID, failed: Bool) {
        perform(ledger.conversationEnded(call, failed: failed)[...])
    }

    private func cancelTimeout(_ call: UUID) { timeouts.removeValue(forKey: call)?.cancel() }

    private func update(callerName: String) -> CXCallUpdate {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: settings.handle)
        update.localizedCallerName = callerName
        update.hasVideo = false
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false
        return update
    }

    private static func endedReason(_ reason: CallEndReason) -> CXCallEndedReason {
        switch reason {
        case .failed: .failed
        case .remoteEnded: .remoteEnded
        case .unanswered: .unanswered
        }
    }
}

extension CallCoordinator: PKPushRegistryDelegate {
    nonisolated func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        let token = pushCredentials.token
        MainActor.assumeIsolated {
            guard registration.received(token: token) else { return }
            Task { await register() }
        }
    }

    nonisolated func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload, for type: PKPushType,
                                  completion: @escaping () -> Void) {
        nonisolated(unsafe) let dictionary = payload.dictionaryPayload
        nonisolated(unsafe) let completion = completion
        MainActor.assumeIsolated { receiveVoIPPush(dictionary, completion: completion) }
    }
}

extension CallCoordinator: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        MainActor.assumeIsolated {
            timeouts.values.forEach { $0.cancel() }
            timeouts = [:]
            perform(ledger.reset()[...])
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        MainActor.assumeIsolated { fulfil(action, ledger.answer(action.callUUID)) }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        MainActor.assumeIsolated { fulfil(action, ledger.end(action.callUUID)) }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        MainActor.assumeIsolated { fulfil(action, ledger.startOutgoing(action.callUUID)) }
    }

    nonisolated func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        MainActor.assumeIsolated { conversation.audioSession(active: true) }
    }

    nonisolated func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        MainActor.assumeIsolated { conversation.audioSession(active: false) }
    }

    private func fulfil(_ action: CXCallAction, _ effects: [CallKitEffect]?) {
        guard let effects else { action.fail(); return }
        action.fulfill()
        perform(effects[...])
    }
}
#endif

#if os(iOS)
/// Siri: "Brain mit Todolino anrufen" (Lino's wording, card 20B90D05). Resolves only the brain; the call itself starts in
/// the app (`.continueInApp` hands the intent to `CallCoordinator.callBack` like a recents entry).
final class BrainCallIntentHandler: NSObject, INStartCallIntentHandling {
    private static var brain: INPerson {
        INPerson(personHandle: INPersonHandle(value: BrainCallContact.handle, type: .unknown), nameComponents: nil,
                 displayName: BrainCallContact.displayName, image: nil, contactIdentifier: nil, customIdentifier: BrainCallContact.handle)
    }

    /// The brain for what Siri heard (`BrainCallContact.matches`), nil for anybody else.
    static func resolve(_ contacts: [INPerson]?) -> INPerson? {
        let spoken = (contacts ?? []).map { $0.personHandle?.value == BrainCallContact.handle ? BrainCallContact.displayName : $0.displayName }
        return BrainCallContact.matches(spoken) ? brain : nil
    }

    func resolveContacts(for intent: INStartCallIntent) async -> [INStartCallContactResolutionResult] {
        Self.resolve(intent.contacts).map { [.success(with: $0)] } ?? [.unsupported()]
    }

    func resolveCallCapability(for intent: INStartCallIntent) async -> INStartCallCallCapabilityResolutionResult {
        .success(with: .audioCall)
    }

    func handle(intent: INStartCallIntent) async -> INStartCallIntentResponse {
        let activity = NSUserActivity(activityType: String(describing: INStartCallIntent.self))
        return INStartCallIntentResponse(code: .continueInApp, userActivity: activity)
    }
}
#endif
