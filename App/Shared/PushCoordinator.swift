import Foundation
import SwiftUI
import TodoCore
import UserNotifications
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// What push needs from the system (notification centre and APNs registration); a seam so tests can watch it.
@MainActor protocol PushSystem {
    func authorizationStatus() async -> UNAuthorizationStatus
    func setBadge(_ count: Int) async
    func register()
    func unregister()
    /// Delivered and still scheduled local notifications ("Später").
    func removeAllNotifications()
    /// Whether iOS currently lets this app sound critical alerts.
    func criticalAlertsGranted() async -> Bool
    /// Shows the system prompt for critical alerts (and notifications, if not decided yet).
    func requestCriticalAlerts() async
}

struct SystemPush: PushSystem {
    func authorizationStatus() async -> UNAuthorizationStatus {
        #if DEBUG
        if DebugLaunch.criticalAlertsAnswer != nil { return .authorized }
        #endif
        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
    func setBadge(_ count: Int) async { try? await UNUserNotificationCenter.current().setBadgeCount(count) }
    func register() {
        #if canImport(UIKit)
        UIApplication.shared.registerForRemoteNotifications()
        #elseif canImport(AppKit)
        NSApplication.shared.registerForRemoteNotifications()
        #endif
    }
    func unregister() {
        #if canImport(UIKit)
        UIApplication.shared.unregisterForRemoteNotifications()
        #elseif canImport(AppKit)
        NSApplication.shared.unregisterForRemoteNotifications()
        #endif
    }
    func removeAllNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        center.removeAllPendingNotificationRequests()
    }
    func criticalAlertsGranted() async -> Bool {
        #if DEBUG
        if let answer = DebugLaunch.criticalAlertsAnswer { return answer }
        #endif
        return await UNUserNotificationCenter.current().notificationSettings().criticalAlertSetting == .enabled
    }
    func requestCriticalAlerts() async {
        #if DEBUG
        // Simulator pictures: an unsigned build has no entitlement, only Apple's prompt is replaced.
        if DebugLaunch.criticalAlertsAnswer != nil { return }
        #endif
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge, .criticalAlert])
    }
}

/// APNs registration, notification permission and push preferences (ADR 0021, docs/PUSH.md).
/// The permission prompt is never shown automatically: only an explicit user action (settings, explainer card) asks.
@MainActor @Observable
final class PushCoordinator {
    static let shared = PushCoordinator()
    @ObservationIgnored var system: any PushSystem = SystemPush()

    enum Authorization { case unknown, notDetermined, denied, authorized }
    enum ServerSupport { case unknown, supported, unavailable }

    private(set) var authorization: Authorization = .unknown
    private(set) var serverSupport: ServerSupport = .unknown
    /// `false` if the server answers `/health/ready` with `push.enabled == false`.
    private(set) var serverPushEnabled: Bool?
    private(set) var prefs: PushPrefs?
    /// Token, what reached the server and the last problem (TodoCore, card 9B691C3A).
    private(set) var registration = PushRegistrationState()
    /// Whether the settings say "could not be loaded" with "Erneut versuchen".
    private(set) var prefsLoad = PushPrefsLoadState()
    var tokenHex: String? { registration.tokenHex }
    /// Localization key of the last registration problem (shown quietly in the settings).
    var registrationErrorKey: String? { registration.problem?.localizationKey }
    var prefsErrorKey: String?
    /// Link from a tapped notification that was not opened yet (cold start or signed out).
    var pendingLink: PushLink?
    /// Set by `AppModel.start()`; nil in a background launch without UI.
    weak var model: AppModel?

    /// This build carries Apple's critical alert entitlement (Base.xcconfig, `TODO_CRITICAL_ALERTS`). Never true on macOS,
    /// whose Info.plist has no such key. Variable for tests.
    @ObservationIgnored var criticalAlertsApproved = Bundle.main.object(forInfoDictionaryKey: "TodoCriticalAlerts") as? String == "YES"
    private static let criticalKey = "push.criticalAlerts"
    /// The person's choice for this device.
    private(set) var criticalAlertsOn = UserDefaults.standard.bool(forKey: criticalKey) {
        didSet { UserDefaults.standard.set(criticalAlertsOn, forKey: Self.criticalKey) }
    }
    /// iOS said no (or took the permission back): the settings explain it and link to the system settings.
    private(set) var criticalAlertsRefused = false

    /// What the device registration reports.
    private var reportsCriticalAlerts = false

    private static let primerKey = "push.primerDismissed"
    var primerDismissed: Bool {
        get { UserDefaults.standard.bool(forKey: Self.primerKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.primerKey) }
    }

    /// True while push should be offered in the UI at all (an older server without endpoints hides everything).
    var available: Bool { serverSupport != .unavailable }

    static var environment: PushEnvironment {
        #if DEBUG
        .sandbox
        #else
        .production
        #endif
    }

    static var platform: PushPlatform {
        #if os(macOS)
        .macos
        #else
        .ios
        #endif
    }

    /// Remembers the link and opens it right away if the app is ready (otherwise `AppModel.openPendingPushLink` does later).
    func open(_ link: PushLink) {
        pendingLink = link
        model?.openPendingPushLink()
    }

    // MARK: Authorization

    func refreshAuthorization() async {
        switch await system.authorizationStatus() {
        case .notDetermined: authorization = .notDetermined
        case .denied: authorization = .denied
        case .authorized, .provisional, .ephemeral: authorization = .authorized
        @unknown default: authorization = .unknown
        }
        await refreshCriticalAlerts()
    }

    // MARK: Critical alerts (security alarms despite mute and Focus)

    private func refreshCriticalAlerts() async {
        var granted = false
        if criticalAlertsApproved, criticalAlertsOn {
            granted = await system.criticalAlertsGranted()
            if !granted { criticalAlertsOn = false; criticalAlertsRefused = true }
        }
        reportsCriticalAlerts = CriticalAlerts.registrationValue(
            approvedBuild: criticalAlertsApproved, switchedOn: criticalAlertsOn, systemGranted: granted)
    }

    /// The switch in the settings. Switching on asks iOS; a refusal switches it off again.
    func setCriticalAlerts(_ on: Bool, client: APIClient?, userID: UUID?) async {
        guard criticalAlertsApproved else { return }
        criticalAlertsRefused = false
        if on { await system.requestCriticalAlerts() }
        criticalAlertsOn = on
        await refreshAuthorization()
        if authorization == .authorized { registerWithSystem() }
        await register(client: client, userID: userID)
    }

    /// Shows the system prompt. Only call from an explicit user action.
    func requestAuthorization(client: APIClient?, userID: UUID?) async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refreshAuthorization()
        if authorization == .authorized { registerWithSystem(); await register(client: client, userID: userID) }
    }

    private func registerWithSystem() {
        #if DEBUG && canImport(UIKit)
        // UI tests: only Apple's part is replaced; the token arrives through the real application delegate callback.
        if let token = DebugLaunch.apnsToken {
            UIApplication.shared.delegate?.application?(UIApplication.shared, didRegisterForRemoteNotificationsWithDeviceToken: token)
            return
        }
        #endif
        system.register()
    }

    // MARK: Token callbacks (from the application delegate)

    func didRegister(deviceToken: Data) {
        guard registration.received(token: deviceToken) else { return }
        Task { await model?.pushTokenChanged() }
    }

    func didFail(error: Error) {
        // Typical causes: no network, missing push capability in the provisioning profile, simulator without token.
        registration.systemFailed()
    }

    // MARK: Server

    /// On sign-in, launch and foreground: detects server support, loads preferences and (re-)registers the device.
    func sync(client: APIClient?, userID: UUID?) async {
        await refreshAuthorization()
        guard let client else { return }
        await loadServerState(client)
        // Without the notification permission only a device the server still holds as critical has to be corrected.
        guard serverSupport == .supported, authorization == .authorized || Self.sentCritical(userID) else { return }
        registerWithSystem()
        await register(client: client, userID: userID)
    }

    private func loadServerState(_ client: APIClient) async {
        if let health = try? await client.ready() { serverPushEnabled = health.push?.enabled }
        do {
            prefs = try await client.pushPrefs()
            serverSupport = .supported
            prefsLoad.loaded()
        } catch {
            if APIClient.isPushUnavailable(error) { serverSupport = .unavailable; prefs = nil }
            // Transport errors keep the previous values; without any the settings offer a retry. Push never blocks the app.
            prefsLoad.failed(error, hasPrefs: prefs != nil)
        }
    }

    func register(client: APIClient?, userID: UUID?) async {
        guard let client, let userID, authorization == .authorized || Self.sentCritical(userID), serverSupport != .unavailable,
              let key = registration.pending(userID: userID, criticalAlerts: reportsCriticalAlerts),
              let tokenHex = registration.tokenHex else { return }
        let info = Bundle.main.infoDictionary
        let request = PushRegistration(
            token: tokenHex, platform: Self.platform, environment: Self.environment,
            bundleId: Bundle.main.bundleIdentifier ?? "de.linolaske.todo",
            appVersion: info?["CFBundleShortVersionString"] as? String,
            locale: Locale.current.identifier(.bcp47),
            criticalAlerts: reportsCriticalAlerts)
        do {
            let device = try await client.registerPushDevice(request)
            serverSupport = .supported
            let stale = registration.registered(key: key, device: device.id, previous: Self.deviceID(for: userID))
            Self.storeDeviceID(device.id, for: userID)
            Self.storeSentCritical(request.criticalAlerts, for: userID)
            // A new token of this installation: the old device would get pushes until APNs answers 410 for it.
            if let stale { try? await client.revokePushDevice(stale) }
        } catch {
            if registration.failed(error) == .unavailable { serverSupport = .unavailable }
        }
    }

    /// Ends push for this session: the system stops delivering (the next sign-in registers again), the device is revoked
    /// server-side if the session still works, badge and local push state are cleared. `keepNotifications` (expired
    /// session): shown notifications and a tapped link wait for the same account to sign in again.
    func accountWillSignOut(client: APIClient?, userID: UUID?, keepNotifications: Bool) async {
        system.unregister()
        if !keepNotifications { forgetNotifications() }
        registration.reset(); prefsLoad.reset(); prefs = nil; prefsErrorKey = nil; serverPushEnabled = nil
        serverSupport = .unknown; criticalAlertsRefused = false
        if let client, let userID, let id = Self.deviceID(for: userID) {
            try? await client.revokePushDevice(id)
            Self.storeDeviceID(nil, for: userID)
            Self.storeSentCritical(false, for: userID)
        }
        #if os(iOS)
        await CallCoordinator.shared.accountWillSignOut(client: client, userID: userID)
        #endif
        await system.setBadge(0)
    }

    /// Notifications and a tapped link of the account that is gone.
    func forgetNotifications() {
        pendingLink = nil
        system.removeAllNotifications()
    }

    // MARK: Preferences

    func setCategory(_ category: PushCategory, enabled: Bool, client: APIClient?) async {
        await update(PushPrefsUpdate(categories: [category: enabled]), client: client)
    }

    /// `utcHour` is what the server stores; the UI converts from the picked local time (`DailyBriefHour`).
    func setDailyBriefHour(_ utcHour: Int, client: APIClient?) async {
        await update(PushPrefsUpdate(dailyBriefHour: utcHour), client: client)
    }

    func setShowContent(_ on: Bool, client: APIClient?) async { await update(PushPrefsUpdate(showContent: on), client: client) }
    func setBadge(_ on: Bool, client: APIClient?) async {
        await update(PushPrefsUpdate(badge: on), client: client)
        if !on { await system.setBadge(0) }
    }

    private func update(_ change: PushPrefsUpdate, client: APIClient?) async {
        guard let client else { return }
        let before = prefs
        // Optimistic: the toggle follows the finger, a failure restores the previous state.
        if var p = prefs {
            for (key, value) in change.categories ?? [:] { if let c = PushCategory(rawValue: key) { p.categories[c] = value } }
            if let v = change.showContent { p.showContent = v }
            if let v = change.badge { p.badge = v }
            if let v = change.dailyBriefHour { p.dailyBriefHour = v }
            prefs = p
        }
        do { prefs = try await client.updatePushPrefs(change); prefsErrorKey = nil }
        catch is CancellationError {}
        catch {
            prefs = before
            if APIClient.isPushUnavailable(error) { serverSupport = .unavailable } else { prefsErrorKey = "push.error.prefs" }
        }
    }

    // MARK: Badge

    /// Mirrors the number of open questions and pending reviews while the app runs (the server sets it for pushes).
    func updateBadge(_ count: Int) {
        guard authorization == .authorized else { return }
        let value = (prefs?.badge ?? true) ? count : 0
        let system = system
        Task { await system.setBadge(value) }
    }

    // MARK: Device id per account

    private static func deviceID(for user: UUID) -> UUID? {
        UserDefaults.standard.string(forKey: "push.deviceID.\(user.uuidString)").flatMap(UUID.init(uuidString:))
    }

    private static func storeDeviceID(_ id: UUID?, for user: UUID) {
        UserDefaults.standard.set(id?.uuidString, forKey: "push.deviceID.\(user.uuidString)")
    }

    /// The server last got `criticalAlerts: true` from this device for that account.
    private static func sentCritical(_ user: UUID?) -> Bool {
        user.map { UserDefaults.standard.bool(forKey: "push.criticalSent.\($0.uuidString)") } ?? false
    }

    private static func storeSentCritical(_ value: Bool, for user: UUID) {
        UserDefaults.standard.set(value, forKey: "push.criticalSent.\(user.uuidString)")
    }

    // MARK: System settings link

    func openSystemSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
        #elseif canImport(AppKit)
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
        #endif
    }
}
