#if os(iOS)
import SwiftUI
import TodoCore

/// The iPhone settings like `SettingsView.svelte` on a phone (card FC0F92F0): search and the list of pages, each entry opens its page.
/// The pages hold the app's existing settings sections; only the pages the app has something for appear.
struct PhoneSettingsPage: View {
    @Environment(AppModel.self) private var app
    @Bindable var hub: SettingsHubModel
    @State private var query = ""
    @State private var opened: Entry?
    @State private var showHelp = false

    enum Entry: String, Identifiable, CaseIterable {
        case account, signIn, appearance, teams, agentAccess, help, adminAccounts, adminRules
        var id: String { rawValue }
        var title: String.LocalizationValue {
            switch self {
            case .account: "pwa.settings.account"
            case .signIn: "pwa.settings.signIn"
            case .appearance: "pwa.settings.appearance"
            case .teams: "pwa.settings.teams"
            case .agentAccess: "pwa.settings.agentAccess"
            case .help: "pwa.settings.help"
            case .adminAccounts: "pwa.settings.adminAccounts"
            case .adminRules: "pwa.settings.adminRules"
            }
        }
        var detail: String.LocalizationValue {
            switch self {
            case .account: "pwa.settings.account.detail"
            case .signIn: "pwa.settings.signIn.detail"
            case .appearance: "pwa.settings.appearance.detail"
            case .teams: "pwa.settings.teams.detail"
            case .agentAccess: "pwa.settings.agentAccess.detail"
            case .help: "pwa.settings.help.detail"
            case .adminAccounts: "pwa.settings.adminAccounts.detail"
            case .adminRules: "pwa.settings.adminRules.detail"
            }
        }
        /// Words of the sections behind the entry, for the search.
        var keywords: String.LocalizationValue {
            switch self {
            case .account: "pwa.settings.account.words"
            case .signIn: "pwa.settings.signIn.words"
            case .appearance: "pwa.settings.appearance.words"
            case .teams: "pwa.settings.teams.words"
            case .agentAccess: "pwa.settings.agentAccess.words"
            case .help: "pwa.settings.help.words"
            case .adminAccounts: "pwa.settings.adminAccounts.words"
            case .adminRules: "pwa.settings.adminRules.words"
            }
        }
        var parts: Set<SettingsPart> {
            switch self {
            case .account: [.sessions, .voice]
            case .signIn: [.passkeys]
            case .appearance: [.appearance, .notifications]
            case .agentAccess: [.connections, .runner]
            case .adminAccounts: [.assistantAccounts]
            case .adminRules: [.deployAllowList]
            case .teams, .help: []
            }
        }
    }

    private var personal: [Entry] { [.account, .signIn, .appearance, .teams, .agentAccess, .help] }
    private var admin: [Entry] {
        var list: [Entry] = []
        if hub.assistantAccounts != nil || hub.assistantAccountsFailed || hub.assistantAccountsLoading { list.append(.adminAccounts) }
        if hub.deployAllowList != nil { list.append(.adminRules) }
        return list
    }
    private func found(_ entries: [Entry]) -> [Entry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return entries }
        return entries.filter { e in [e.title, e.detail, e.keywords].contains { String(localized: $0).localizedStandardContains(q) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("view.account").font(DisplayFont.font(size: 32, relativeTo: .largeTitle)).tracking(-1.92)
                        .accessibilityAddTraits(.isHeader)
                    Text("pwa.settings.intro").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField("", text: $query, prompt: Text("pwa.settings.search").foregroundStyle(PWA.muted))
                    .font(PWA.font(16)).padding(.horizontal, 14).frame(minHeight: 44)
                    .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(Text("pwa.settings.search"))
                    .accessibilityIdentifier("settings.search")
                group("pwa.settings.group.personal", found(personal))
                group("pwa.settings.group.admin", found(admin))
                if found(personal + admin).isEmpty {
                    Text("pwa.settings.search.empty").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 32)
        }
        .foregroundStyle(PWA.text)
        .background(PWA.ground)
        // The page brings its own title, as in the web app; the bar keeps the back button.
        .navigationTitle("view.account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } }
        .navigationDestination(item: $opened) { PhoneSettingsSubpage(hub: hub, entry: $0) }
        .sheet(isPresented: $showHelp) { HelpView() }
        .task { await hub.load(app) }
        .refreshable { await hub.load(app) }
    }

    @ViewBuilder private func group(_ title: LocalizedStringKey, _ entries: [Entry]) -> some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                PWALabel(text: Text(title)).padding(.horizontal, 10).padding(.bottom, 4)
                ForEach(entries) { row($0) }
            }
        }
    }

    private func row(_ entry: Entry) -> some View {
        Button {
            switch entry {
            case .teams: app.selection = .teams
            case .help: showHelp = true
            default: opened = entry
            }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: entry.title)).font(PWA.font(14, .medium, relativeTo: .subheadline))
                    Text(String(localized: entry.detail)).font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if entry == .teams, !app.teamInvitations.isEmpty { PWATag(title: app.teamInvitations.count.formatted(), warning: true) }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(PWA.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.page.\(entry.rawValue)")
    }
}

/// One page: the sections of the app's settings that belong to the entry.
private struct PhoneSettingsSubpage: View {
    @Environment(AppModel.self) private var app
    @Bindable var hub: SettingsHubModel
    let entry: PhoneSettingsPage.Entry

    var body: some View {
        List {
            if entry == .account {
                Section {
                    LabeledContent("account.name") { Text(verbatim: app.user?.displayName ?? "") }
                    if let u = app.user?.username { LabeledContent("account.username") { Text(verbatim: u) } }
                    LabeledContent("login.server") { Text(verbatim: app.serverURL).textSelection(.enabled) }
                } header: { Text("settings.account") }
            }
            SettingsHubSections(model: hub, only: entry.parts)
            if entry == .account {
                Section { Button("logout", role: .destructive) { Task { await app.requestLogout() } } }
            }
        }
        .font(PWA.font(15))
        .scrollContentBackground(.hidden)
        .background(PWA.ground)
        .navigationTitle(String(localized: entry.title))
        .navigationBarTitleDisplayMode(.inline)
        .modifier(ProjectGroupsSheets(model: hub))
        .modifier(SettingsErrorAlert(model: hub, on: true))
        .refreshable { await hub.load(app) }
    }
}
#endif
