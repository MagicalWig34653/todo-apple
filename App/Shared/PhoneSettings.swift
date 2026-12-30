#if os(iOS)
import SwiftUI
import TodoCore

/// The iPhone settings like `SettingsView.svelte` on a phone (card FC0F92F0): search and the list of pages, each entry opens its page.
/// The list is the one of the web app. The pages hold the app's settings sections; what the app has no own page for opens
/// in the browser and says so.
struct PhoneSettingsPage: View {
    @Environment(AppModel.self) private var app
    @Bindable var hub: SettingsHubModel
    @State private var query = ""
    @State private var opened: Entry?
    @State private var showHelp = false
    @Environment(\.openURL) private var openURL

    enum Entry: String, Identifiable, CaseIterable {
        case account, signIn, appearance, teams, agentAccess, help, adminAccounts, adminServer, adminDelivery, adminRules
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
            case .adminServer: "pwa.settings.adminServer"
            case .adminDelivery: "pwa.settings.adminDelivery"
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
            case .adminServer: "pwa.settings.adminServer.detail"
            case .adminDelivery: "pwa.settings.adminDelivery.detail"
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
            case .adminServer: "pwa.settings.adminServer.words"
            case .adminDelivery: "pwa.settings.adminDelivery.words"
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
            case .teams, .help, .adminServer, .adminDelivery: []
            }
        }
        /// The page as a whole lives in the web app only.
        var webPage: String? {
            switch self {
            case .adminServer: "admin-server"
            case .adminDelivery: "admin-delivery"
            default: nil
            }
        }
        /// Sections of the web page that the app has no own control for.
        var webSections: [(title: LocalizedStringKey, page: String, section: String?)] {
            switch self {
            case .account: [("pwa.settings.web.profile", "account", "profile"), ("pwa.settings.web.data", "account", "data")]
            case .signIn: [("pwa.settings.web.recovery", "sign-in", "recovery")]
            case .appearance: [("pwa.settings.web.email", "appearance", "email")]
            case .adminAccounts: [("pwa.settings.web.accounts", "admin-accounts", nil)]
            case .adminRules: [("pwa.settings.web.rules", "admin-rules", nil)]
            default: []
            }
        }
    }

    /// `/settings/<page>#<section>` of the web app of this server.
    static func webURL(_ server: String, page: String, section: String? = nil) -> URL? {
        guard let base = URL(string: server)?.appending(path: "settings/\(page)"),
              var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        parts.fragment = section
        return parts.url
    }

    private var personal: [Entry] { [.account, .signIn, .appearance, .teams, .agentAccess, .help] }
    private var admin: [Entry] { app.user?.isAdmin == true ? [.adminAccounts, .adminServer, .adminDelivery, .adminRules] : [] }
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
            case .adminServer, .adminDelivery:
                if let page = entry.webPage, let url = Self.webURL(app.serverURL, page: page) { openURL(url) }
            default: opened = entry
            }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: entry.title)).font(PWA.font(14, .medium, relativeTo: .subheadline))
                    Text(String(localized: entry.detail)).font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                    if entry.webPage != nil {
                        Text("pwa.settings.web.opens").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if entry == .teams, !app.teamInvitations.isEmpty { PWATag(title: app.teamInvitations.count.formatted(), warning: true) }
                Image(systemName: entry.webPage == nil ? "chevron.right" : "arrow.up.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(PWA.muted).accessibilityHidden(true)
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
            if !entry.webSections.isEmpty {
                Section {
                    ForEach(entry.webSections, id: \.section.self) { link in
                        if let url = PhoneSettingsPage.webURL(app.serverURL, page: link.page, section: link.section) {
                            Link(destination: url) {
                                LabeledContent { Image(systemName: "arrow.up.forward").accessibilityHidden(true) } label: { Text(link.title) }
                            }
                            .accessibilityIdentifier("settings.web.\(link.section ?? link.page)")
                        }
                    }
                } header: { Text("pwa.settings.web.header") } footer: { Text("pwa.settings.web.opens") }
            }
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
