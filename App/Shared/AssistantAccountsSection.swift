import SwiftUI
import TodoCore

#if DEBUG
#Preview("Assistant accounts") {
    List { AssistantAccountsSection(model: .preview(accounts: ["Lino", "Vaty"], candidates: ["Mara"])) }
}
#Preview("Empty, Dark") {
    List { AssistantAccountsSection(model: .preview(accounts: [], candidates: ["Lino"])) }.preferredColorScheme(.dark)
}
#endif

/// Settings of an administrator (card 5EFACBBD): who may use the assistant. Open requests stay on "Für dich".
struct AssistantAccountsSection: View {
    @Environment(AppModel.self) private var app
    let model: SettingsHubModel

    var body: some View {
        Section {
            if let accounts = model.assistantAccounts {
                if accounts.isEmpty { Text("settings.assistant.empty").foregroundStyle(Color.textSecondary) }
                ForEach(accounts) { account in
                    HStack {
                        Text(verbatim: account.name)
                        Spacer(minLength: Space.s)
                        Button("settings.assistant.remove", role: .destructive) { Task { await model.removeAssistantAccount(account, app) } }
                            .buttonStyle(.borderless).disabled(model.busy)
                            .accessibilityLabel(Text("settings.assistant.removeNamed \(account.name)"))
                            .accessibilityIdentifier("settings.assistant.remove.\(account.name)")
                    }
                }
                if model.assistantCandidates.isEmpty {
                    Text("settings.assistant.everybody").foregroundStyle(Color.textSecondary)
                } else {
                    Menu {
                        ForEach(model.assistantCandidates) { candidate in
                            Button { Task { await model.addAssistantAccount(candidate, app) } } label: { Text(verbatim: candidate.name) }
                        }
                    } label: {
                        // The whole row opens the menu, not only the words.
                        Label("settings.assistant.add", systemImage: "plus")
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .disabled(model.busy)
                    .accessibilityIdentifier("settings.assistant.add")
                }
                if let note = model.assistantNote { Text(verbatim: note).font(.footnote).accessibilityIdentifier("settings.assistant.note") }
            } else if model.assistantAccountsLoading {
                SkeletonRows(count: 2).listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("settings.assistant.loading")
            } else if model.assistantAccountsFailed {
                Text("settings.assistant.failed").foregroundStyle(Color.textSecondary)
                Button("settings.assistant.reload") { Task { await model.loadAssistantAccounts(app) } }
                    .accessibilityIdentifier("settings.assistant.reload")
            }
        } header: {
            Text("settings.assistant")
        } footer: {
            Text("settings.assistant.hint")
        }
    }
}
