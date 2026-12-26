import SwiftUI
import TodoCore

@main
private enum TodoAppEntry {
    @MainActor
    static func main() {
        #if DEBUG && os(macOS)
        if Bundle.main.bundleIdentifier == "de.linolaske.todo.ipctest",
           CommandLine.arguments.dropFirst().first == "--watchdog-probe" {
            Task { @MainActor in
                await WatchdogAppProbe.run(Array(CommandLine.arguments.dropFirst(2)))
            }
            // AppKit/SwiftUI offscreen drawing must remain on the original main thread.
            RunLoop.main.run()
            exit(70)
        }
        #endif
        TodoApp.main()
    }
}

struct TodoApp: App {
    @State private var model = AppModel()
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #elseif os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    #if os(iOS)
    init() {
        // A VoIP push can launch the app in the background without a scene: the calls need the model (session) before that.
        let m = AppModel()
        _model = State(initialValue: m)
        CallCoordinator.shared.model = m
    }
    #endif

    #if DEBUG && os(macOS)
    init() {
        // TODO_DEBUG_RENDER runs without any window (activation policy .prohibited), so `.task { start() }` never fires.
        let m = AppModel()
        _model = State(initialValue: m)
        if DebugLaunch.renderRequested { Task { @MainActor in await m.start() } }
        DebugWindowShots.startLinkProbe(model: m)
    }
    #endif

    var body: some Scene {
        WindowGroup("app.title", id: "main") {
            Group {
                #if DEBUG
                if let sample = DebugLaunch.assistantSample { AssistantSampleScreen(state: sample) }
                else { RootView().environment(model).hapticHost().task { await model.start() } }
                #else
                RootView().environment(model).hapticHost().task { await model.start() }
                #endif
            }
                // `todolino://frage/<id>` (Wächter, card 5B57CF02); a link before sign-in waits in the push coordinator.
                #if os(macOS)
                .modifier(ExternalLinks(model: model))
                #else
                .onOpenURL { model.openExternal($0) }
                #endif
                #if os(macOS)
                // The window that exists takes the link; without this macOS opens a second one (scripts/mac-link-handover.sh).
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
                #endif
                #if os(iOS)
                // Tapping a brain call in the Phone app's recents (or Siri) calls back (card 20B90D05).
                .onContinueUserActivity("INStartCallIntent") { CallCoordinator.shared.callBack($0) }
                #endif
                #if DEBUG
                .overlay(alignment: .topLeading) { DebugProbeView() }
                #endif
                .preferredColorScheme(model.colorScheme.swiftUI)
                #if os(macOS)
                .frame(minWidth: 820, minHeight: 560)
                #endif
        }
        .commands { AppCommands(model: model) }
        #if os(macOS)
        .defaultSize(width: 1280, height: 820)
        #endif
        #if os(macOS)
        // Agent office (card 7BBD6482): one window, also listed in the Window menu.
        Window("office.title", id: OfficeWindow.id) { OfficeWindow().environment(model) }
            .defaultSize(width: 1120, height: 720)
        Settings { SettingsView().environment(model) }
        #endif
    }
}

#if os(macOS)
/// Links from outside: `todolino://office` opens the agent office, everything else goes to the model.
private struct ExternalLinks: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    let model: AppModel

    func body(content: Content) -> some View {
        content.onOpenURL { url in
            if OfficeLink.matches(url) { openWindow(id: OfficeWindow.id) } else { model.openExternal(url) }
        }
    }
}
#endif

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        #if DEBUG
        // Debug screenshots without a server: `TODO_DEBUG_NOW_PREVIEW=full|empty` shows the "Jetzt" screen with sample data.
        if let variant = ProcessInfo.processInfo.environment["TODO_DEBUG_NOW_PREVIEW"] {
            OverviewNowPreviewHost(data: variant == "empty" ? OverviewNow(serverTime: OverviewNowSample.now) : variant == "builds" ? OverviewNowSample.buildsOnly : OverviewNowSample.data)
        } else if let scene = ProcessInfo.processInfo.environment["TODO_DEBUG_PHONE_PREVIEW"] {
            #if os(iOS)
            PhoneCallPreviewHost(scene: scene)
            #endif
        } else if ProcessInfo.processInfo.environment["TODO_DEBUG_CALENDAR_PREVIEW"] != nil {
            // Same idea for the calendar: sample data, no server (card 8CECAD24, phase 1).
            CalendarPreviewHost()
        } else { realBody }
        #else
        realBody
        #endif
    }

    @ViewBuilder private var realBody: some View {
        switch model.phase {
        case .launching: LaunchingView()
        case .signedOut: LoginView()
        case .signedIn:
            MainView().onAppear { model.openPendingPushLink() }
                .modifier(LogoutQuestion())
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.openPendingPushLink(); Task { await model.pushSync() } }
                }
        }
    }
}

/// While the last state is read: only the page colour. A spinner appears when that takes unusually long, so a normal
/// start shows no flash of one.
private struct LaunchingView: View {
    @State private var slow = false

    var body: some View {
        ZStack {
            #if os(iOS)
            Color(.systemBackground).ignoresSafeArea()  // same ground as the launch screen
            #else
            Color.canvas.ignoresSafeArea()
            #endif
            if slow { ProgressView() }
        }
        .task { if (try? await Task.sleep(for: .seconds(2))) != nil { slow = true } }
    }
}

/// Menu-bar commands (Mac menu bar, iPad menu bar and the keyboard shortcut overlay on iPad).
struct AppCommands: Commands {
    let model: AppModel

    private var signedIn: Bool { model.phase == .signedIn }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("task.add") { model.quickAddRequests += 1 }
                .keyboardShortcut("n").disabled(!signedIn)
            Button("project.new") { model.newProjectRequests += 1 }
                .keyboardShortcut("n", modifiers: [.command, .shift]).disabled(!signedIn)
        }
        CommandGroup(after: .textEditing) {
            Button("menu.find") { model.selection = .search }
                .keyboardShortcut("f").disabled(!signedIn)
        }
        CommandGroup(after: .sidebar) {
            Button("menu.refresh") { Task { await model.reload() } }
                .keyboardShortcut("r").disabled(!signedIn)
        }
        CommandMenu("menu.go") {
            Group {
            Button("view.inbox") { model.selection = .inbox }.keyboardShortcut("1")
            Button("view.today") { model.selection = .today }.keyboardShortcut("2")
            Button("view.upcoming") { model.selection = .upcoming }.keyboardShortcut("3")
            Button("view.commandCenter") { model.selection = .commandCenter }.keyboardShortcut("4")
            Button("view.now") { model.selection = .now }.keyboardShortcut("7")
            Button("view.calendar") { model.selection = .calendar }.keyboardShortcut("8")
            Button("view.labels") { model.selection = .labels }.keyboardShortcut("5")
            Divider()
            Button("view.teams") { model.selection = .teams }.keyboardShortcut("6")
            }
            .disabled(!signedIn)
        }
    }
}

#if os(macOS)
/// Settings window (Cmd+,): account, server, version.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var hub = SettingsHubModel(logoutSurface: .settings)

    var body: some View {
        Form {
            Section {
                LabeledContent("account.name") { Text(verbatim: model.user?.displayName ?? "–") }
                if let u = model.user?.username { LabeledContent("account.username") { Text(verbatim: u) } }
                LabeledContent("login.server") { Text(verbatim: model.serverURL).textSelection(.enabled) }
                LabeledContent("help.version") { Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") }
            }
            if model.phase == .signedIn { SettingsHubSections(model: hub) }
            if model.phase == .signedIn {
                Section { Button("logout", role: .destructive) { Task { await model.requestLogout(from: .settings) } } }
            }
        }
        .formStyle(.grouped)
        .modifier(ProjectGroupsSheets(model: hub))
        .modifier(LogoutQuestion(surface: .settings))
        .task(id: model.sessionGeneration) { if model.phase == .signedIn { await hub.load(model) } }
        .frame(minWidth: 460, idealWidth: 460, minHeight: 480, idealHeight: 560)
    }
}
#endif

#if DEBUG && os(macOS)
#Preview("Settings light") { SettingsView().environment(AppModel()).preferredColorScheme(.light) }
#Preview("Settings dark") { SettingsView().environment(AppModel()).preferredColorScheme(.dark) }
#Preview("Settings accessibility5") { SettingsView().environment(AppModel()).dynamicTypeSize(.accessibility5) }
#endif

#if DEBUG
/// One invisible accessibility element with the outcome of `TODO_DEBUG_DELIVER_RESPONSE` (only present when requested).
private struct DebugProbeView: View {
    var body: some View {
        if DebugProbe.shared.enabled {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement().accessibilityLabel(Text(verbatim: DebugProbe.shared.status))
                .accessibilityIdentifier("debug.pushProbe")
        }
    }
}
#endif
