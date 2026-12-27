import Foundation
import SwiftUI
import TodoCore
import UserNotifications
#if canImport(UIKit)
import UIKit
#if os(iOS)
import Intents
#endif
#elseif canImport(AppKit)
import AppKit
#endif

/// Notification categories with actions (identifiers match `aps.category` of the server, ADR 0021).
enum NotificationCategorySetup {
    static func register() {
        func action(_ id: String, _ key: String.LocalizationValue, foreground: Bool, destructive: Bool = false) -> UNNotificationAction {
            UNNotificationAction(identifier: id, title: String(localized: key), options: foreground ? [.foreground] : [])
        }
        let reminder = UNNotificationCategory(
            identifier: PushIdentifiers.reminder,
            actions: [action(PushIdentifiers.actionDone, "push.action.done", foreground: false),
                      action(PushIdentifiers.actionSnooze, "push.action.snooze", foreground: false)],
            intentIdentifiers: [], options: [])
        let question = UNNotificationCategory(
            identifier: PushIdentifiers.question,
            actions: [action(PushIdentifiers.actionAnswer, "push.action.answer", foreground: true)],
            intentIdentifiers: [], options: [])
        let review = UNNotificationCategory(
            identifier: PushIdentifiers.review,
            actions: [action(PushIdentifiers.actionOpen, "push.action.open", foreground: true)],
            intentIdentifiers: [], options: [])
        let comment = UNNotificationCategory(identifier: PushIdentifiers.comment, actions: [], intentIdentifiers: [], options: [])
        // Confirmation requests and the daily brief have no actions: a tap opens the command center.
        let confirmation = UNNotificationCategory(identifier: PushIdentifiers.confirmation, actions: [], intentIdentifiers: [], options: [])
        let dailyBrief = UNNotificationCategory(identifier: PushIdentifiers.dailyBrief, actions: [], intentIdentifiers: [], options: [])
        let assignment = UNNotificationCategory(
            identifier: PushIdentifiers.assignment,
            actions: [action(PushIdentifiers.actionOpen, "push.action.open", foreground: true)],
            intentIdentifiers: [], options: [])
        let assistant = UNNotificationCategory(identifier: PushIdentifiers.assistant, actions: [], intentIdentifiers: [], options: [])
        let roleRequest = UNNotificationCategory(identifier: PushIdentifiers.roleRequest, actions: [], intentIdentifiers: [], options: [])
        // Notifications of one project stack as a group (`thread-id`); the summary line says what the hidden ones are.
        let categories = [reminder, question, review, comment, confirmation, dailyBrief, assignment, assistant, roleRequest].map(withSummary)
        UNUserNotificationCenter.current().setNotificationCategories(Set(categories))
    }

    /// The same category with a localized summary format ("%u weitere Rückfragen").
    private static func withSummary(_ category: UNNotificationCategory) -> UNNotificationCategory {
        guard let key = PushGrouping.summaryFormatKey(category: category.identifier) else { return category }
        return UNNotificationCategory(
            identifier: category.identifier, actions: category.actions, intentIdentifiers: category.intentIdentifiers,
            hiddenPreviewsBodyPlaceholder: nil, categorySummaryFormat: String(localized: String.LocalizationValue(key)),
            options: category.options)
    }
}

/// Foreground presentation and taps. Created once by the platform application delegate.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func install() {
        UNUserNotificationCenter.current().delegate = self
        NotificationCategorySetup.register()
    }

    // Completion-handler variants on purpose, not the `async` ones: the compiler thunk of an `async` delegate method
    // calls UIKit's completion handler from a cooperative thread, and UIKit asserts the main thread there
    // (`_performBlockAfterCATransactionCommitSynchronizes`), which crashed every launch from a notification tap
    // (TestFlight 2611121259). Here the handler is always called on the main actor.

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let payload = PushPayload(userInfo: notification.request.content.userInfo)
        Task { @MainActor in
            // Foreground push: show it and refresh what it is about; the badge follows the payload.
            if let badge = payload.badge, PushCoordinator.shared.prefs?.badge ?? true {
                Task { try? await UNUserNotificationCenter.current().setBadgeCount(badge) }
            }
            if let model = PushCoordinator.shared.model, model.phase == .signedIn {
                // The card of a question or review is on the device before the banner is tapped.
                if case .card(let taskID, _, _)? = payload.link, let client = model.client {
                    Task { await model.fetchAhead(taskID, client) }
                }
                Task { await model.syncNow(); await model.refreshCommandSummary() }
            }
            completionHandler([.banner, .list, .sound, .badge])
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let payload = PushPayload(userInfo: content.userInfo)
        let action = PushResponseAction.resolve(actionIdentifier: response.actionIdentifier, payload: payload)
        Task { @MainActor in
            #if DEBUG
            PushTiming.tapped()
            #endif
            await Self.handle(action, payload: payload, content: content)
            completionHandler()
        }
    }

    @MainActor private static func handle(_ action: PushResponseAction, payload: PushPayload, content: UNNotificationContent) async {
        switch action {
        case .none: break
        case .open(let link):
            PushCoordinator.shared.pendingNotice = PushNotice(title: content.title, text: content.body)
            PushCoordinator.shared.open(link)
        case .snooze(let taskID): await snooze(content, taskID: taskID)
        case .markDone(let taskID, let projectID):
            let done = await PushActions.markDone(taskID: taskID, projectID: projectID)
            // If it could not be done (offline, signed out), bring the task up instead of losing the tap.
            if !done, let link = payload.link { PushCoordinator.shared.open(link) }
        }
    }

    /// "Später": a local copy of the reminder in one hour (nothing is sent to the server).
    private static func snooze(_ content: UNNotificationContent, taskID: UUID) async {
        guard let request = snoozeRequest(from: content, taskID: taskID) else { return }
        #if DEBUG
        // The system keeps no pending request without notification permission (the simulator cannot grant it), so the
        // probe reports the request the app built, before `add` (which can wait on the permission state).
        await DebugProbe.reportGrouping(snoozeThread: request.content.threadIdentifier)
        #endif
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// The copy stays in the project's stack even if the original came without a thread id.
    static func snoozeRequest(from content: UNNotificationContent, taskID: UUID) -> UNNotificationRequest? {
        guard let copy = content.mutableCopy() as? UNMutableNotificationContent else { return nil }
        if copy.threadIdentifier.isEmpty, let thread = PushGrouping.threadIdentifier(for: PushPayload(userInfo: content.userInfo)) {
            copy.threadIdentifier = thread
        }
        return UNNotificationRequest(
            identifier: "snooze-\(taskID.uuidString)", content: copy,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))
    }
}

/// "Erledigen" from a notification. With a running, signed-in model it goes through the sync queue; in a background
/// launch (no UI yet) it uses REST with the stored session.
enum PushActions {
    @MainActor static func markDone(taskID: UUID, projectID: UUID?) async -> Bool {
        if let model = PushCoordinator.shared.model, model.phase == .signedIn {
            return await model.markDoneFromPush(taskID: taskID, projectID: projectID)
        }
        guard let projectID, let url = URL(string: AppConfig.savedBaseURL) else { return false }
        let client = APIClient(baseURL: url, tokenStore: SessionStores.forServer(ServerIdentity.origin(url)))
        guard client.hasStoredSession() else { return false }
        do {
            guard let task = try await client.tasks(projectID: projectID).first(where: { $0.id == taskID }) else { return false }
            if task.isDone { return true }
            _ = try await client.updateTask(taskID, version: task.version, TaskUpdate(status: .done))
            return true
        } catch { return false }
    }
}

#if canImport(UIKit)
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        NotificationDelegate.shared.install()
        #if os(iOS)
        DisplayFont.applyNavigationTitles()
        for change in [UIContentSizeCategory.didChangeNotification, UIAccessibility.boldTextStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: change, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { DisplayFont.applyNavigationTitles() }
            }
        }
        CallCoordinator.shared.start()
        #endif
        return true
    }

    #if os(iOS)
    /// Siri's "Brain mit Todolino anrufen" is handled in the app (no Intents extension).
    func application(_ application: UIApplication, handlerFor intent: INIntent) -> Any? {
        intent is INStartCallIntent ? BrainCallIntentHandler() : nil
    }
    #endif

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushCoordinator.shared.didRegister(deviceToken: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in PushCoordinator.shared.didFail(error: error) }
    }
}
#elseif canImport(AppKit)
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // Offscreen rendering run (TODO_DEBUG_RENDER): no window, no activation, no Dock icon.
        let env = ProcessInfo.processInfo.environment
        // The unit-test host (XCTest) runs the same way: the tests draw into their own windows off screen.
        if env["TODO_DEBUG_RENDER"] != nil || env["TODO_DEBUG_WINDOW_SHOTS"] != nil || env["XCTestConfigurationFilePath"] != nil { NSApp.setActivationPolicy(.prohibited) }
        #endif
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationDelegate.shared.install()
        #if DEBUG
        DebugLaunch.deliverLaunchPushIfRequested()
        #endif
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushCoordinator.shared.didRegister(deviceToken: deviceToken) }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in PushCoordinator.shared.didFail(error: error) }
    }
}
#endif
