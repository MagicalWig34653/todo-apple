import SwiftUI
import TodoCore

/// "Benachrichtigungen" sections for the account screen (iOS/iPad/Mac window) and the Mac settings window.
/// Hidden entirely when the server has no push endpoints.
struct NotificationSettingsSections: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    private var push: PushCoordinator { .shared }

    var body: some View {
        Group {
            if push.available {
                statusSection
                #if os(iOS)
                // With notifications off altogether the status section already explains it and links to the settings.
                if push.criticalAlertsApproved, push.serverSupport == .supported, push.authorization != .denied {
                    CriticalAlertsSection(
                        isOn: Binding(
                            get: { push.criticalAlertsOn },
                            set: { on in Task { await push.setCriticalAlerts(on, client: app.client, userID: app.user?.id) } }),
                        refused: push.criticalAlertsRefused,
                        openSettings: { push.openSystemSettings() })
                }
                #endif
                if push.serverSupport == .supported, push.prefs != nil {
                    categoriesSection
                    contentSection
                }
            }
        }
        .task { await app.pushSync() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await app.pushSync() } } }
    }

    // MARK: Status

    private var statusSection: some View {
        Section {
            LabeledContent("push.status") { Text(statusKey).foregroundStyle(Color.textSecondary) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("push.status")
            switch push.authorization {
            case .notDetermined, .unknown:
                Button("push.enable") { Task { await app.enablePush() } }
                    .tapTarget()
                    .accessibilityIdentifier("push.enable")
            case .denied:
                Text("push.denied.hint").font(.footnote).foregroundStyle(Color.textSecondary)
                Button("push.openSettings") { push.openSystemSettings() }.tapTarget()
                    .accessibilityIdentifier("push.openSettings")
            case .authorized: EmptyView()
            }
            if push.serverPushEnabled == false {
                Label { Text("push.serverOff") } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(.footnote).foregroundStyle(Color.textSecondary)
            }
            if let key = push.registrationErrorKey {
                Label { Text(LocalizedStringKey(key)) } icon: { Image(systemName: "exclamationmark.circle") }
                    .font(.footnote).foregroundStyle(Color.textSecondary)
            }
            if push.prefsLoad.offersRetry, push.prefs == nil {
                // The first load failed (offline, server error): say so instead of showing only the status.
                Label { Text("push.prefs.loadError") } icon: { Image(systemName: "exclamationmark.circle") }
                    .font(.footnote).foregroundStyle(Color.textSecondary)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("push.prefs.loadError")
                Button("push.prefs.retry") { Task { await app.pushSync() } }
                    .tapTarget()
                    .accessibilityIdentifier("push.prefs.retry")
            }
        } header: { Text("push.title") }
    }

    private var statusKey: LocalizedStringKey {
        switch push.authorization {
        case .authorized: "push.status.on"
        case .denied: "push.status.denied"
        case .notDetermined, .unknown: "push.status.notAsked"
        }
    }

    // MARK: Categories

    private func binding(_ category: PushCategory) -> Binding<Bool> {
        Binding(
            get: { push.prefs?.categories[category] ?? false },
            set: { value in Task { await push.setCategory(category, enabled: value, client: app.client) } })
    }

    private var categoriesSection: some View {
        Section {
            Toggle("push.cat.reminders", isOn: binding(.reminders))
                .accessibilityIdentifier("push.cat.reminders")
            Toggle("push.cat.questions", isOn: binding(.agentQuestions))
                .accessibilityIdentifier("push.cat.questions")
            Toggle("push.cat.reviews", isOn: binding(.agentReviews))
                .accessibilityIdentifier("push.cat.reviews")
            Toggle("push.cat.assignments", isOn: binding(.assignments))
                .accessibilityIdentifier("push.cat.assignments")
            Toggle("push.cat.comments", isOn: binding(.comments))
                .accessibilityIdentifier("push.cat.comments")
            Toggle("push.cat.assistant", isOn: binding(.assistant))
                .accessibilityIdentifier("push.cat.assistant")
            if push.prefs?.supportsBriefSettings == true {
                Toggle("push.cat.confirmations", isOn: binding(.confirmations))
                    .accessibilityIdentifier("push.cat.confirmations")
                Toggle("push.cat.dailyBrief", isOn: binding(.dailyBrief))
                    .accessibilityIdentifier("push.cat.dailyBrief")
                if push.prefs?.categories.dailyBrief == true { dailyBriefTime }
            }
        } header: { Text("push.categories") } footer: {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("push.categories.footer")
                if push.prefs?.supportsBriefSettings == true, push.prefs?.categories.dailyBrief == true {
                    Text("push.dailyBrief.footer")
                }
                if let key = push.prefsErrorKey {
                    Text(LocalizedStringKey(key)).foregroundStyle(Color.dueOverdue).accessibilityIdentifier("push.prefs.error")
                }
            }
        }
    }

    /// The server stores a UTC hour; the picker shows local times and saves the matching UTC hour.
    private var dailyBriefTime: some View {
        Picker("push.dailyBrief.time", selection: Binding(
            get: { DailyBriefHour.effective(push.prefs?.dailyBriefHour) },
            set: { hour in Task { await push.setDailyBriefHour(hour, client: app.client) } })) {
            ForEach(DailyBriefHour.options()) { option in
                Text(Self.clock(minutes: option.localMinutes)).tag(option.utcHour)
            }
        }
        .accessibilityIdentifier("push.dailyBrief.time")
    }

    private static func clock(minutes: Int) -> String {
        let base = Calendar.current.startOfDay(for: Date())
        let date = Calendar.current.date(byAdding: .minute, value: minutes, to: base) ?? base
        return date.formatted(date: .omitted, time: .shortened)
    }

    private var contentSection: some View {
        Section {
            Toggle("push.showContent", isOn: Binding(
                get: { push.prefs?.showContent ?? false },
                set: { v in Task { await push.setShowContent(v, client: app.client) } }))
                .accessibilityIdentifier("push.showContent")
            Toggle("push.badge", isOn: Binding(
                get: { push.prefs?.badge ?? true },
                set: { v in Task { await push.setBadge(v, client: app.client) } }))
                .accessibilityIdentifier("push.badge")
        } footer: { Text("push.showContent.footer") }
    }
}

#if os(iOS)
/// The switch for security alarms despite mute and Focus; only in builds with Apple's approval (separate so previews can
/// show both states).
struct CriticalAlertsSection: View {
    @Binding var isOn: Bool
    let refused: Bool
    let openSettings: () -> Void

    var body: some View {
        Section {
            Toggle("push.critical", isOn: $isOn)
                .accessibilityIdentifier("push.critical")
            if refused {
                Text("push.critical.refused").font(.footnote).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("push.critical.refused")
                Button("push.openSettings", action: openSettings).tapTarget()
                    .accessibilityIdentifier("push.critical.openSettings")
            }
        } footer: { Text("push.critical.footer") }
    }
}

#if DEBUG
private struct CriticalAlertsPreview: View {
    @State var isOn: Bool
    var refused = false
    var body: some View { Form { CriticalAlertsSection(isOn: $isOn, refused: refused, openSettings: {}) } }
}
#Preview("Critical alerts light") { CriticalAlertsPreview(isOn: true).preferredColorScheme(.light) }
#Preview("Critical alerts dark, refused") { CriticalAlertsPreview(isOn: false, refused: true).preferredColorScheme(.dark) }
#Preview("Critical alerts accessibility5") { CriticalAlertsPreview(isOn: false, refused: true).dynamicTypeSize(.accessibility5) }
#endif
#endif

/// Explainer card, shown once in context (command center with open questions or reviews) before the system prompt.
struct PushPrimerCard: View {
    @Environment(AppModel.self) private var app
    private var push: PushCoordinator { .shared }
    @State private var hidden = false

    var visible: Bool {
        !hidden && !push.primerDismissed && push.available && push.authorization == .notDetermined && app.attentionCount > 0
    }

    var body: some View {
        if visible {
            PushPrimerContent(
                enable: { hide(); Task { await app.enablePush() } },
                later: { hide() })
        }
    }

    private func hide() { push.primerDismissed = true; hidden = true }
}

/// Layout of the explainer card (separate so previews can show it without push state).
struct PushPrimerContent: View {
    let enable: () -> Void
    let later: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Label { Text("push.primer.title").font(.headline) } icon: { Image(systemName: "bell.badge").foregroundStyle(Color.brandText) }
                .accessibilityAddTraits(.isHeader)
            Text("push.primer.message").font(.subheadline).foregroundStyle(Color.textSecondary)
            AdaptiveStack(spacing: Space.s) {
                Button("push.primer.enable", action: enable).buttonStyle(.primaryKey).tapTarget()
                    .accessibilityIdentifier("push.primer.enable")
                Button("push.primer.later", action: later).buttonStyle(.bordered).tapTarget()
                    .accessibilityIdentifier("push.primer.later")
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: Radius.m)
        .readableWidth()
        .pageMargins()
        .padding(.top, Space.s)
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
private struct PrimerPreview: View {
    var body: some View {
        VStack(spacing: 0) { PushPrimerContent(enable: {}, later: {}); Spacer() }
            .background(Color.canvas)
    }
}
#Preview("Primer light") { PrimerPreview().preferredColorScheme(.light) }
#Preview("Primer dark") { PrimerPreview().preferredColorScheme(.dark) }
#Preview("Primer accessibility5") { PrimerPreview().dynamicTypeSize(.accessibility5) }
#endif
