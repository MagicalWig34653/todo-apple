#if DEBUG
import Foundation
import TodoCore
import UserNotifications
#if os(macOS)
import AppKit
import SwiftUI
#endif
#if os(iOS)
import Intents
#endif

/// Debug builds only: lets a simulator run start signed in and on a given screen without passkey hardware
/// (`SIMCTL_CHILD_TODO_DEBUG_SERVER`, `..._TOKEN`, `..._SELECT`). Never compiled into release/TestFlight builds.
@MainActor
enum DebugLaunch {
    /// `TODO_DEBUG_QUICKADD=1` opens the quick-add sheet on launch (screenshots).
    static var openQuickAdd: Bool { ProcessInfo.processInfo.environment["TODO_DEBUG_QUICKADD"] == "1" }

    private static var env: [String: String] { ProcessInfo.processInfo.environment }

    static func seedSession(model: AppModel) {
        guard let server = env["TODO_DEBUG_SERVER"], let token = env["TODO_DEBUG_TOKEN"] else { return }
        model.serverURL = server
        AppConfig.savedBaseURL = server
        // A seeded token swaps the account without a sign-out. The user remembered from the last run would then count
        // as an account switch, which drops a tapped notification.
        if UserDefaults.standard.string(forKey: "debug.token") != token {
            UserDefaults.standard.removeObject(forKey: "cachedUser." + server)
            UserDefaults.standard.set(token, forKey: "debug.token")
        }
        #if os(iOS)
        // Seconds the share sheet stays in its reading state; zero without the variable, so nothing stays behind.
        if let group = Bundle.main.object(forInfoDictionaryKey: "TodoAppGroup") as? String {
            UserDefaults(suiteName: group)?.set(Double(env["TODO_DEBUG_SHARE_READ_DELAY"] ?? "") ?? 0, forKey: "debug.shareReadDelay")
        }
        // The share extension is its own process: it reads the session from the keychain.
        if let url = URL(string: server), let token = env["TODO_DEBUG_TOKEN"] {
            try? SessionStores.forServer(ServerIdentity.origin(url)).save(token)
        }
        #endif
    }

    /// `TODO_DEBUG_ACTIONS` (semicolon separated, run after the selection; they call the same model code the UI uses,
    /// there is no tap automation in the simulator): `title:<task>=><new title>`, `desc:<task>=><text>`,
    /// `status:<task>=><open|in_progress|in_review|done>`, `add:<project>=><title>`, `wait:<seconds>`.
    static func runActions(model: AppModel) async {
        guard let script = env["TODO_DEBUG_ACTIONS"] else { return }
        for step in script.split(separator: ";").map(String.init) {
            let kind = step.prefix { $0 != ":" }
            let rest = step.dropFirst(kind.count + 1)
            let parts = rest.components(separatedBy: "=>")
            let subject = parts[0], value = parts.count > 1 ? parts[1] : ""
            switch kind {
            case "wait": try? await Task.sleep(for: .seconds(Double(subject) ?? 1))
            case "add":
                if let p = model.projects.first(where: { $0.name == subject }) {
                    model.selectedProjectID = p.id
                    await model.addTask(title: value)
                }
            case "title", "desc", "status":
                guard let t = model.tasks.first(where: { $0.title == subject }) else { continue }
                let detail = TaskDetailModel(task: t)
                switch kind {
                case "title": await detail.saveText(title: value, description: t.description, model)
                case "desc": await detail.saveText(title: t.title, description: value, model)
                default: if let st = TaskStatus(rawValue: value) { await detail.setStatus(st, model) }
                }
            default: break
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    /// `TODO_DEBUG_LOCAL_PUSH=<userInfo JSON>` (server payload format, see PushDelivery in the backend): asks for
    /// notification permission and schedules a local notification with that payload after `TODO_DEBUG_LOCAL_PUSH_DELAY`
    /// seconds (default 6). Lets a UI test tap a notification like a server push (simctl cannot grant the permission).
    static func scheduleLocalPushIfRequested() async {
        guard let json = env["TODO_DEBUG_LOCAL_PUSH"], let data = json.data(using: .utf8),
              let userInfo = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return }
        let aps = userInfo["aps"] as? [String: Any]
        let alert = aps?["alert"] as? [String: Any]
        let content = UNMutableNotificationContent()
        content.title = alert?["title"] as? String ?? "Todolino"
        content.body = alert?["body"] as? String ?? ""
        content.categoryIdentifier = aps?["category"] as? String ?? ""
        content.userInfo = userInfo
        let delay = Double(env["TODO_DEBUG_LOCAL_PUSH_DELAY"] ?? "") ?? 6
        let request = UNNotificationRequest(identifier: "debug-local-push", content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
        try? await center.add(request)
    }

    /// `TODO_DEBUG_APNS_TOKEN=<hex>`: the token "APNs" hands to the app instead of a real registration.
    static var apnsToken: Data? {
        guard let hex = env["TODO_DEBUG_APNS_TOKEN"], hex.count.isMultiple(of: 2) else { return nil }
        let chars = Array(hex)
        let bytes = stride(from: 0, to: chars.count, by: 2).compactMap { UInt8(String(chars[$0...($0 + 1)]), radix: 16) }
        return bytes.count == chars.count / 2 ? Data(bytes) : nil
    }

    /// `TODO_DEBUG_DELIVER_RESPONSE=<userInfo JSON>` (or `@<host file>`, read at delivery time, waited for up to 2 minutes) (server payload format): calls the REAL `NotificationDelegate`
    /// (`didReceive` and `willPresent`, through the Objective-C protocol entry the system uses) with a notification response
    /// built from that payload, from a background queue as UserNotifications does, after `TODO_DEBUG_DELIVER_DELAY` seconds
    /// (default 0 = during launch, "cold"; larger = with the UI up, "warm"); `TODO_DEBUG_DELIVER_ONLY` limits it to one callback; `TODO_DEBUG_DELIVER_ACTION` picks the action button instead of the default tap. The completion handlers assert the main queue
    /// like UIKit's does (`dispatchPrecondition` traps otherwise), then `DebugProbe` shows the outcome. Needs no banner.
    static func deliverResponseIfRequested() {
        guard let spec = env["TODO_DEBUG_DELIVER_RESPONSE"] else { return }
        DebugProbe.shared.enabled = true
        let delay = Double(env["TODO_DEBUG_DELIVER_DELAY"] ?? "") ?? 0
        let only = env["TODO_DEBUG_DELIVER_ONLY"] // `didReceive` or `willPresent`; both when unset
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            await DebugProbe.reportSummaries()
        }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + delay) {
            var json: String? = spec
            if spec.hasPrefix("@") {
                // A file not there yet is waited for: the test writes it once the screen it starts from is up.
                let file = String(spec.dropFirst())
                for _ in 0..<600 where !FileManager.default.fileExists(atPath: file) { Thread.sleep(forTimeInterval: 0.2) }
                json = try? String(contentsOfFile: file, encoding: .utf8)
            }
            guard let data = json?.data(using: .utf8),
                  let userInfo = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
            deliver(userInfo, only: only)
        }
    }

    #if os(macOS)
    /// What `deliverLaunchPushIfRequested` saw when it handed the tap over.
    static var launchPushState: (delegateInstalled: Bool, phase: String)?

    /// `TODO_DEBUG_COLD_PUSH=<payload file>` (card 14B4D9C5): the app was not running and the tap on a notification
    /// started it. As launch finishes (the earliest the system hands a tap over) it goes to the delegate the notification
    /// center has by then; a delegate installed later would lose it. Handed over on the main thread, so the app handles it
    /// while sign-in is still waiting for the server: before sign-in in every run, however busy the machine is.
    static func deliverLaunchPushIfRequested() {
        guard let file = env["TODO_DEBUG_COLD_PUSH"], let data = FileManager.default.contents(atPath: file) else { return }
        launchPushState = (UNUserNotificationCenter.current().delegate === NotificationDelegate.shared,
                           PushCoordinator.shared.model.map { String(describing: $0.phase) } ?? "no model")
        guard let info = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        deliver(info, only: "didReceive")
    }
    #endif

    #if os(iOS)
    /// `TODO_DEBUG_VOIP_PUSH=<payload JSON>` (server format `{"callID":…,"callerName":…}`): after `TODO_DEBUG_VOIP_DELAY`
    /// seconds (default 3) hands it to the same entry the PushKit delegate uses (simulators get no VoIP pushes, card
    /// 20B90D05). The simulator's CallKit shows no incoming call and ends it at once; with `TODO_DEBUG_VOIP_ACTION`
    /// (`answer`, `decline`) the call skips CallKit and is answered or declined like the system's buttons would.
    /// `TODO_DEBUG_VOIP_ACTION=siri` needs no push: Siri's "Brain mit Todolino anrufen" with the spoken name
    /// `TODO_DEBUG_SIRI_NAME` (default "Brain") goes through `BrainCallIntentHandler` and then the recents callback.
    static func deliverVoIPPushIfRequested() {
        let action = env["TODO_DEBUG_VOIP_ACTION"]
        let delay = Double(env["TODO_DEBUG_VOIP_DELAY"] ?? "") ?? 3
        if action == "siri" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                await siriCallBack(spoken: env["TODO_DEBUG_SIRI_NAME"] ?? "Brain")
            }
            return
        }
        guard let spec = env["TODO_DEBUG_VOIP_PUSH"],
              let payload = (try? JSONSerialization.jsonObject(with: Data(spec.utf8))) as? [String: Any] else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            if let action {
                CallCoordinator.shared.debugRing(payload, action: action)
            } else {
                CallCoordinator.shared.receiveVoIPPush(payload) {}
            }
        }
    }

    /// What Siri does with the in-app handler: resolve the spoken contact, handle it (continue in the app), then call back
    /// with the resolved contact's handle, as the system's user activity would carry it.
    private static func siriCallBack(spoken: String) async {
        let said = INPerson(personHandle: INPersonHandle(value: nil, type: .unknown), nameComponents: nil, displayName: spoken,
                            image: nil, contactIdentifier: nil, customIdentifier: nil)
        guard let person = BrainCallIntentHandler.resolve([said]) else { return }  // not the brain: Siri says it cannot
        let intent = INStartCallIntent(callRecordFilter: nil, callRecordToCallBack: nil, audioRoute: .unknown,
                                       destinationType: .normal, contacts: [person], callCapability: .audioCall)
        guard await BrainCallIntentHandler().handle(intent: intent).code == .continueInApp else { return }
        CallCoordinator.shared.debugCallBack(handle: person.personHandle?.value)
    }
    #endif

    /// One delivery to the real delegate, from whatever queue the caller is on (UserNotifications uses a background one).
    nonisolated static func deliver(_ userInfo: [String: Any], only: String?) {
        let content = UNMutableNotificationContent()
        content.userInfo = userInfo
        content.categoryIdentifier = (userInfo["aps"] as? [String: Any])?["category"] as? String ?? ""
        // The system fills `threadIdentifier` from `aps.thread-id` for a remote push.
        content.threadIdentifier = (userInfo["aps"] as? [String: Any])?["thread-id"] as? String ?? ""
        let request = UNNotificationRequest(identifier: "debug-deliver", content: content, trigger: nil)
        let delegate: UNUserNotificationCenterDelegate = NotificationDelegate.shared
        let notification = DebugNotification(request: request)
        let response = DebugNotificationResponse(notification: notification)
        if only != "willPresent" {
            delegate.userNotificationCenter?(.current(), didReceive: response) {
                dispatchPrecondition(condition: .onQueue(.main))
                Task { @MainActor in DebugProbe.shared.mark("didReceive") }
            }
        }
        if only != "didReceive" {
            delegate.userNotificationCenter?(.current(), willPresent: notification) { _ in
                dispatchPrecondition(condition: .onQueue(.main))
                Task { @MainActor in DebugProbe.shared.mark("willPresent") }
            }
        }
    }

    #if os(macOS)
    /// `TODO_DEBUG_SNAPSHOT=<png path>[:<seconds>]` (macOS): writes the main window to a PNG and quits. Exists because
    /// `screencapture` needs a screen-recording permission that headless agent runs do not have.
    static func snapshotIfRequested() {
        guard let spec = env["TODO_DEBUG_SNAPSHOT"] else { return }
        let parts = spec.components(separatedBy: ":")
        let delay = parts.count > 1 ? Double(parts[1]) ?? 8 : 8
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let view = NSApp.windows.first(where: { $0.isVisible })?.contentView?.superview ?? NSApp.windows.first?.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(2) }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: parts[0]))
            exit(0)
        }
    }
    #endif

    #if os(macOS)
    /// `TODO_DEBUG_RENDER=<dir>[:<seconds>]` (macOS): renders the main view per screen and colour scheme to PNGs with
    /// `ImageRenderer` and quits. The app runs with activation policy `.prohibited` (see `AppDelegate`), so no window
    /// appears and nothing is activated. `TODO_DEBUG_RENDER_MODE=hosting` renders an `NSHostingView` in an off-screen
    /// window (never ordered front) instead, for views whose content loads in `.task`.
    static var renderRequested: Bool { env["TODO_DEBUG_WINDOW_SHOTS"] != nil || env["TODO_DEBUG_ACCESS_RENDER"] != nil || env["TODO_DEBUG_RENDER"] != nil || env["TODO_DEBUG_NOW_RENDER"] != nil || env["TODO_DEBUG_VARIANTS_RENDER"] != nil || env["TODO_DEBUG_CALENDAR_RENDER"] != nil || env["TODO_DEBUG_GROUPS_RENDER"] != nil }

    /// `TODO_DEBUG_NOW_RENDER=<dir>`: the "Jetzt" screen with sample data, light and dark, off-screen (no server needed).
    static func renderNowSamples(dir: String) async {
        let url = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let size = CGSize(width: 900, height: 1500)
        for dark in [false, true] {
            let host = NSHostingView(rootView: OverviewNowPreviewHost().environment(\.colorScheme, dark ? .dark : .light).preferredColorScheme(dark ? .dark : .light))
            host.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .seconds(2))
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(2) }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url.appendingPathComponent("mac-jetzt-\(dark ? "dark" : "light").png"))
            window.orderOut(nil); window.contentView = nil
        }
        exit(0)
    }

    /// `TODO_DEBUG_VARIANTS_RENDER=<dir>`: the review-with-variants screen with sample data (picture variants stay on the loading
    /// placeholder, there is no server), off-screen: Mac width light and dark, narrow phone width at accessibility5 (Dynamic Type
    /// set on the view, not a device), text-only variants. No window is shown, nothing is activated.
    static func renderVariantsSamples(dir: String) async {
        let url = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let shots: [(name: String, width: CGFloat, height: CGFloat, dark: Bool, ax: Bool, textOnly: Bool)] = [
            ("mac-varianten-bild-hell", 900, 1000, false, false, false),
            ("mac-varianten-bild-dunkel", 900, 1000, true, false, false),
            ("mac-varianten-text-hell", 900, 700, false, false, true),
            ("schmal-accessibility5-varianten-text-hell", 390, 2400, false, true, true),
            ("schmal-accessibility5-varianten-text-dunkel", 390, 2400, true, true, true),
        ]
        for shot in shots {
            let variants = shot.textOnly ? VariantPreviewData.textOnly : VariantPreviewData.withPictures
            var root = AnyView(ReviewWithVariantsPreview(variants: variants).environment(\.colorScheme, shot.dark ? .dark : .light)
                .preferredColorScheme(shot.dark ? .dark : .light))
            if shot.ax { root = AnyView(root.dynamicTypeSize(.accessibility5)) }
            let host = NSHostingView(rootView: root)
            host.frame = CGRect(origin: .zero, size: CGSize(width: shot.width, height: shot.height))
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: shot.dark ? .darkAqua : .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .seconds(2))
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(2) }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url.appendingPathComponent("\(shot.name).png"))
            window.orderOut(nil); window.contentView = nil
        }
        exit(0)
    }

    /// `TODO_DEBUG_CALENDAR_RENDER=<dir>`: the calendar with sample data in a Mac-sized window, light and dark, off-screen
    /// (never shown, nothing activated): week grid with side panel, detail sheet content, and the grid after a drag to another slot.
    static func renderCalendarSamples(dir: String) async {
        let url = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let shots: [(name: String, size: CGSize, dark: Bool, failure: String?)] = [
            ("mac-wochenraster-hell", CGSize(width: 1280, height: 820), false, nil),
            ("mac-wochenraster-dunkel", CGSize(width: 1280, height: 820), true, nil),
            ("mac-rollback-hinweis-hell", CGSize(width: 1280, height: 820), false, "conflict"),
        ]
        for shot in shots {
            let model = CalendarSeed.model(failure: shot.failure)
            if shot.failure != nil, let first = model.entries.first(where: { $0.canDrag && $0.plannedAt != nil && !$0.plannedAllDay }) {
                // The failed write: optimistic move, rollback, hint (the same path as a 409 from the server).
                await model.submit(first, SchedulePatch(plannedAt: .set((first.plannedAt ?? Date()).addingTimeInterval(7200))), app: AppModel())
            }
            let root = CalendarMacRenderRoot(model: model).environment(\.colorScheme, shot.dark ? .dark : .light).preferredColorScheme(shot.dark ? .dark : .light)
            let host = NSHostingView(rootView: root)
            host.frame = CGRect(origin: .zero, size: shot.size)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: shot.dark ? .darkAqua : .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .seconds(2))
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(2) }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url.appendingPathComponent("\(shot.name).png"))
            window.orderOut(nil); window.contentView = nil
        }
        exit(0)
    }

    /// `TODO_DEBUG_GROUPS_RENDER=<dir>` (card 80738AEA, needs `TODO_DEBUG_SERVER`/`TODO_DEBUG_TOKEN`): the settings sections
    /// "Projektgruppen" and "Brain-Vollmacht" and the mandate editor with the server's live preview, from the REAL account
    /// data, light and dark, in an off-screen window (never shown, nothing activated). Seed: `LiveProjectGroupsTests.testSeedGroupsTour`.
    static func renderGroups(model: AppModel, dir: String) async {
        let url = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for _ in 0..<100 where model.phase != .signedIn { try? await Task.sleep(for: .milliseconds(100)) }
        guard model.phase == .signedIn else { exit(3) }
        await model.reload()
        let hub = SettingsHubModel()
        await hub.load(model)
        guard let mandate = hub.listedMandates.first(where: { $0.grantName == "Brain" }) ?? hub.listedMandates.first else { exit(4) }
        let privat = hub.groups.first { $0.name == "Privat" }
        var allExcept = mandate.editableSelection
        allExcept.setMode(.allExcept)
        if let privat { allExcept.excludedGroupIDs = [privat.id] }
        let shots: [(String, CGSize, AnyView)] = [
            ("mac-einstellungen-gruppen", CGSize(width: 640, height: 900), AnyView(Form { ProjectGroupsSettingsSections(model: hub) }.formStyle(.grouped))),
            ("mac-vollmacht-auswahl", CGSize(width: 600, height: 1000), AnyView(SelectionEditor(title: "mandate.edit", subject: mandate.grantName ?? "", groups: hub.groups,
                projects: model.projects, initial: mandate.editableSelection, before: mandate.projectIDs) { _ in nil })),
            ("mac-vollmacht-alle-ausser", CGSize(width: 600, height: 1000), AnyView(SelectionEditor(title: "mandate.edit", subject: mandate.grantName ?? "", groups: hub.groups,
                projects: model.projects, initial: allExcept, before: mandate.projectIDs) { _ in nil })),
        ]
        for (name, size, view) in shots {
            for dark in [false, true] {
                let host = NSHostingView(rootView: view.environment(model).tint(.brand).environment(\.colorScheme, dark ? .dark : .light).preferredColorScheme(dark ? .dark : .light))
                host.frame = CGRect(origin: .zero, size: size)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .seconds(4))
                host.layoutSubtreeIfNeeded()
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(2) }
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: url.appendingPathComponent("\(name)-\(dark ? "dunkel" : "hell").png"))
                window.orderOut(nil); window.contentView = nil
            }
        }
        exit(0)
    }

    // MARK: Card 752EA185 "Freigeben für" on the Mac

    /// Set by the new-project sheet (DEBUG only): runs the sheet's own save, the function behind "Sichern".
    static var pressSave: (() -> Void)?

    /// The real AppKit switches of the hosted form, top to bottom (SwiftUI `Toggle` is an `NSSwitch` on the Mac).
    private static func switches(in host: NSView) -> [NSSwitch] {
        func walk(_ v: NSView) -> [NSSwitch] { (v as? NSSwitch).map { [$0] } ?? v.subviews.flatMap(walk) }
        return walk(host).sorted {
            let a = host.convert($0.bounds, from: $0).midY, b = host.convert($1.bounds, from: $1).midY
            return host.isFlipped ? a < b : a > b
        }
    }

    /// `TODO_DEBUG_ACCESS_RENDER=<dir>` (needs `TODO_DEBUG_SERVER`/`TODO_DEBUG_TOKEN`; seed: `LiveNewProjectAccessTests.testSeedAccessTour`):
    /// the REAL `NewProjectSheet` in an off-screen window (never shown). It is operated through the accessibility tree: first time
    /// (only the brain on), Wächter on, name, "Sichern" (the real `AppModel.addProject`); the server is read back. Then the remembered
    /// choice (dark), Wächter off, save. Light and dark pictures; `report.json` has every value. Exit 0 only if all claims hold.
    static func renderAccess(model: AppModel, dir: String) async {
        let url = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for _ in 0..<100 where model.phase != .signedIn { try? await Task.sleep(for: .milliseconds(100)) }
        guard model.phase == .signedIn, let client = model.client else { exit(3) }
        await model.reload()
        UserDefaults.standard.removeObject(forKey: "todo.newProjectAccess")
        var report: [String: Any] = [:]
        var failures: [String] = []
        func check(_ ok: Bool, _ what: String) { if !ok { failures.append(what) } }
        func grants() async -> [String: Int] {
            ((try? await client.connections()) ?? []).active.reduce(into: [:]) { $0[$1.displayName] = $1.projectIDs.count }
        }
        func open(dark: Bool) async -> (NSHostingView<AnyView>, NSWindow) {
            // A real window with a hosting controller, so the sheet's title and its "Abbrechen"/"Sichern" items appear; the
            // window is never shown, so it is told to look active (accent colour in the switches, enabled title bar).
            let view = AnyView(NewProjectSheet(parentID: nil).environment(model).tint(.brandText)
                .environment(\.controlActiveState, .key)
                .environment(\.colorScheme, dark ? .dark : .light).preferredColorScheme(dark ? .dark : .light))
            let controller = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable]
            window.setContentSize(CGSize(width: 480, height: 460))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.title = "Neues Projekt"
            // Only a key window draws the switches in the app colour, so it is really shown for the moment of the pictures.
            NSApp.setActivationPolicy(.regular)
            window.setFrameOrigin(NSPoint(x: 80, y: 120))
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.layoutIfNeeded()
            guard let host = controller.view as? NSHostingView<AnyView> else { exit(2) }
            for _ in 0..<60 where switches(in: host).count < 3 { try? await Task.sleep(for: .milliseconds(250)) }
            try? await Task.sleep(for: .seconds(2))
            window.layoutIfNeeded()
            return (host, window)
        }
        func shot(_ host: NSHostingView<AnyView>, _ name: String) {
            // The whole window frame: title bar, title and toolbar buttons around the content.
            let frame = host.window?.contentView?.superview ?? host
            frame.layoutSubtreeIfNeeded()
            guard let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { exit(2) }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: url.appendingPathComponent("\(name).png"))
        }
        // The dialog lists the connections by name.
        let names = NewProjectAccess.choices(grants: (try? await client.connections()) ?? [], mandates: (try? await client.brainMandates()) ?? []).map(\.name)
        func state(_ host: NSHostingView<AnyView>) -> [String: Bool] {
            let all = switches(in: host)
            if all.count != names.count { failures.append("found \(all.count) switches for \(names)") }
            return Dictionary(uniqueKeysWithValues: zip(names, all.map { $0.state == .on }))
        }
        func flip(_ name: String, in host: NSHostingView<AnyView>) {
            guard let i = names.firstIndex(of: name), i < switches(in: host).count else { failures.append("no switch \(name)"); return }
            switches(in: host)[i].performClick(nil)
        }
        func type(_ text: String, in host: NSHostingView<AnyView>, window: NSWindow) async {
            func fields(_ v: NSView) -> [NSTextField] { (v as? NSTextField).map { [$0] } ?? v.subviews.flatMap(fields) }
            guard let field = fields(host).first(where: { $0.isEditable }) else { failures.append("no name field"); return }
            window.makeFirstResponder(field)
            field.currentEditor()?.insertText(text)
            try? await Task.sleep(for: .milliseconds(600))
        }
        func save(_ host: NSHostingView<AnyView>) -> Bool {
            guard let press = pressSave else { return false }
            press()
            return true
        }
        func waitGrants(_ done: ([String: Int]) -> Bool) async -> [String: Int] {
            var last = await grants()
            for _ in 0..<40 where !done(last) { try? await Task.sleep(for: .milliseconds(500)); last = await grants() }
            return last
        }

        let before = await grants()
        report["before"] = before
        // First time: only the brain is on (both looks), nothing saved yet.
        for dark in [false, true] {
            let (host, window) = await open(dark: dark)
            let first = state(host)
            report["firstTime-\(dark ? "dark" : "light")"] = first
            check(first == ["Brain": true, "Codex": false, "Wächter": false], "first time \(dark ? "dark" : "light"): \(first)")
            await type("Neu Mac", in: host, window: window)
            shot(host, "mac-freigeben-erstes-mal-\(dark ? "dunkel" : "hell")")
            window.orderOut(nil); window.contentView = nil
        }
        // Light: Wächter on, name, save.
        do {
            let (host, window) = await open(dark: false)
            flip("Wächter", in: host)
            try? await Task.sleep(for: .milliseconds(600))
            check(state(host)["Wächter"] == true, "Wächter did not switch on")
            await type("Neu Mac Hell", in: host, window: window)
            shot(host, "mac-freigeben-gewaehlt-hell")
            check(save(host), "save (light) not pressable")
            let after = await waitGrants { $0["Wächter"] == (before["Wächter"] ?? 0) + 1 }
            report["afterLight"] = after
            check(after["Brain"] == (before["Brain"] ?? 0) + 1, "light: brain \(after)")
            check(after["Wächter"] == (before["Wächter"] ?? 0) + 1, "light: wächter \(after)")
            check(after["Codex"] == before["Codex"], "light: codex \(after)")
            window.orderOut(nil); window.contentView = nil
        }
        // The choice was remembered after the create succeeded.
        for dark in [false, true] {
            let (host, window) = await open(dark: dark)
            let again = state(host)
            report["remembered-\(dark ? "dark" : "light")"] = again
            check(again == ["Brain": true, "Codex": false, "Wächter": true], "remembered \(dark ? "dark" : "light"): \(again)")
            await type("Neu Mac", in: host, window: window)
            shot(host, "mac-freigeben-vorbelegt-\(dark ? "dunkel" : "hell")")
            if dark {
                flip("Wächter", in: host)
                try? await Task.sleep(for: .milliseconds(600))
                check(state(host)["Wächter"] == false, "Wächter did not switch off")
                check(save(host), "save (dark) not pressable")
                let afterLight = report["afterLight"] as? [String: Int] ?? [:]
                let afterDark = await waitGrants { $0["Brain"] == (afterLight["Brain"] ?? 0) + 1 }
                report["afterDark"] = afterDark
                check(afterDark["Brain"] == (afterLight["Brain"] ?? 0) + 1, "dark: brain \(afterDark)")
                check(afterDark["Wächter"] == afterLight["Wächter"], "dark: wächter must not change \(afterDark)")
            }
            window.orderOut(nil); window.contentView = nil
        }
        report["failures"] = failures
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url.appendingPathComponent("report.json"))
        }
        print("access-render: \(failures.isEmpty ? "OK" : "FAIL \(failures)")")
        exit(failures.isEmpty ? 0 : 5)
    }

    static func renderIfRequested(model: AppModel) async {
        if env["TODO_DEBUG_WINDOW_SHOTS"] != nil { await DebugWindowShots.run(model: model); return }
        if let dir = env["TODO_DEBUG_GROUPS_RENDER"] { await renderGroups(model: model, dir: dir); return }
        if let dir = env["TODO_DEBUG_ACCESS_RENDER"] { await renderAccess(model: model, dir: dir); return }
        if let dir = env["TODO_DEBUG_CALENDAR_RENDER"] { await renderCalendarSamples(dir: dir); return }
        if let dir = env["TODO_DEBUG_VARIANTS_RENDER"] { await renderVariantsSamples(dir: dir); return }
        if let dir = env["TODO_DEBUG_NOW_RENDER"] { await renderNowSamples(dir: dir); return }
        guard let spec = env["TODO_DEBUG_RENDER"] else { return }
        let parts = spec.components(separatedBy: ":")
        let dir = URL(fileURLWithPath: parts[0])
        let settle = parts.count > 1 ? Double(parts[1]) ?? 6 : 6
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for _ in 0..<100 where model.phase != .signedIn { try? await Task.sleep(for: .milliseconds(100)) }
        guard model.phase == .signedIn else { exit(3) }
        await model.reload()
        let hosting = env["TODO_DEBUG_RENDER_MODE"] == "hosting"
        let size = CGSize(width: 1280, height: 820)
        for (name, item) in [("feed", SidebarItem.feed), ("commandcenter", .commandCenter)] {
            for dark in [false, true] {
                model.selection = item
                let view = RootView().environment(model)
                    .frame(width: size.width, height: size.height)
                    .environment(\.colorScheme, dark ? .dark : .light)
                let file = dir.appendingPathComponent("mac-\(name)-\(dark ? "dark" : "light").png")
                if hosting {
                    let host = NSHostingView(rootView: view.preferredColorScheme(dark ? .dark : .light))
                    host.frame = CGRect(origin: .zero, size: size)
                    let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    window.contentView = host
                    host.layoutSubtreeIfNeeded()
                    try? await Task.sleep(for: .seconds(settle))
                    host.layoutSubtreeIfNeeded()
                    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(2) }
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: file)
                    window.orderOut(nil); window.contentView = nil
                } else {
                    try? await Task.sleep(for: .seconds(settle))
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                          let rep = NSBitmapImageRep(data: tiff) else { exit(2) }
                    try? rep.representation(using: .png, properties: [:])?.write(to: file)
                }
            }
        }
        exit(0)
    }
    #endif

    /// `TODO_DEBUG_SELECT`: feed | projects | today | upcoming | calendar | inbox | search | teams | project:<name> | task:<title>
    static func navigate(model: AppModel) async {
        guard let target = env["TODO_DEBUG_SELECT"] else { return }
        for _ in 0..<50 where model.phase != .signedIn { try? await Task.sleep(for: .milliseconds(100)) }
        let (selection, project, path) = (model.selection, model.selectedProjectID, model.path)
        await model.reload()
        await model.reloadTeams()
        defer { Task { await runActions(model: model) } }
        if let mode = DebugVoice.consent, let id = model.user?.id {
            let store = UserDefaultsVoiceConsentStore()
            if mode == "granted" { store.save(VoiceConsentRecord(version: VoiceConsent.currentVersion, acceptedAt: Date()), account: id, server: model.serverURL) }
            else { store.revoke(account: id, server: model.serverURL) }
        }
        // The loads above take long on a slow machine; whoever navigated meanwhile (a UI test) must not be thrown back.
        guard (model.selection, model.selectedProjectID, model.path) == (selection, project, path) else { return }
        switch target {
        case "feed": model.selection = .feed
        case "projects", "browse": model.selection = .projects
        case "inbox": model.selection = .inbox
        case "today": model.selection = .today
        case "upcoming": model.selection = .upcoming
        case "search": model.selection = .search
        case "teams": model.selection = .teams
        case "labels": model.selection = .labels
        case "account": model.selection = .account
        case "runner": model.selection = .runner
        case "activity": model.selection = .activity
        case "brain": model.selection = .brain
        case "commandcenter": model.selection = .commandCenter
        case "now": model.selection = .now
        case "calendar": model.selection = .calendar
        default:
            if target.hasPrefix("cc:"), let p = model.projects.first(where: { $0.name == String(target.dropFirst(3)) }) {
                model.selection = .projectCommandCenter(p.id)
            } else if target.hasPrefix("project:"), let p = model.projects.first(where: { $0.name == String(target.dropFirst(8)) }) {
                model.selectedProjectID = p.id
            } else if target.hasPrefix("task:"), let t = model.tasks.first(where: { $0.title == String(target.dropFirst(5)) }) {
                model.selectedProjectID = t.projectID
                try? await Task.sleep(for: .milliseconds(300))
                model.path = [t]
            }
        }
    }
}

/// Outcome of `DebugLaunch.deliverResponseIfRequested`, exposed to UI tests as one accessibility element.
@MainActor @Observable
final class DebugProbe {
    static let shared = DebugProbe()
    var enabled = false
    private(set) var completed: [String] = []
    func mark(_ name: String) { completed.append(name) }

    /// Reports the thread of the snooze copy the app built.
    static func reportGrouping(snoozeThread: String) {
        shared.mark("snoozeThread=\(snoozeThread.isEmpty ? "none" : snoozeThread)")
    }

    /// Reads back from the system how many registered categories carry a summary format.
    static func reportSummaries() async {
        let categories = await UNUserNotificationCenter.current().notificationCategories()
        shared.mark("summaries=\(categories.filter { !$0.categorySummaryFormat.isEmpty }.count)/\(categories.count)")
    }

    /// "completed:" followed by the handlers that ran on the main queue, e.g. `completed:willPresent,didReceive`.
    var status: String { "completed:" + completed.joined(separator: ",") }
}

/// `UNNotification` has no public initializer; decode an empty archive and override what the delegate reads.
private final class DebugNotification: UNNotification {
    private var fakeRequest: UNNotificationRequest?
    convenience init(request: UNNotificationRequest) {
        let archive = try! NSKeyedArchiver.archivedData(withRootObject: NSNull(), requiringSecureCoding: false)
        let coder = try! NSKeyedUnarchiver(forReadingFrom: archive)
        coder.requiresSecureCoding = false
        self.init(coder: coder)!
        fakeRequest = request
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    override var request: UNNotificationRequest { fakeRequest ?? super.request }
}

private final class DebugNotificationResponse: UNNotificationResponse {
    private var fakeNotification: UNNotification?
    convenience init(notification: UNNotification) {
        let archive = try! NSKeyedArchiver.archivedData(withRootObject: NSNull(), requiringSecureCoding: false)
        let coder = try! NSKeyedUnarchiver(forReadingFrom: archive)
        coder.requiresSecureCoding = false
        self.init(coder: coder)!
        fakeNotification = notification
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    override var notification: UNNotification { fakeNotification ?? super.notification }
    /// `TODO_DEBUG_DELIVER_ACTION` (e.g. `TODO_ANSWER`, `TODO_OPEN`) answers as that action button; unset = default tap.
    override var actionIdentifier: String {
        ProcessInfo.processInfo.environment["TODO_DEBUG_DELIVER_ACTION"] ?? UNNotificationDefaultActionIdentifier
    }
}
#endif
