import SwiftUI
import TodoCore

#Preview("Interne Deploy-Ziele, Light") {
    List { DeployAllowListSection(list: DeployAllowList(entries: ["intern.example.org", "10.45.0.0/24"], fixedByServer: false)) }
}

#Preview("Interne Deploy-Ziele, Dark, leer") {
    List { DeployAllowListSection(list: DeployAllowList(entries: [], fixedByServer: false)) }.preferredColorScheme(.dark)
}

#Preview("Interne Deploy-Ziele, accessibility5") {
    List { DeployAllowListSection(list: DeployAllowList(entries: ["fd12:3456:789a::/48"], fixedByServer: true)) }
        .dynamicTypeSize(.accessibility5)
}

/// Administrators see which internal servers may be used as deploy targets (backend ADR 0039). Changed in the web app.
struct DeployAllowListSection: View {
    let list: DeployAllowList

    var body: some View {
        Section {
            if list.entries.isEmpty { Text("settings.deployTargets.empty").foregroundStyle(Color.textSecondary) }
            // By position: the server may deliver an entry twice.
            ForEach(Array(list.entries.enumerated()), id: \.offset) { _, entry in
                Label { Text(verbatim: entry).font(.callout.monospaced()).textSelection(.enabled) } icon: { Image(systemName: "network") }
            }
        } header: {
            Text("settings.deployTargets")
        } footer: {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("settings.deployTargets.hint")
                if list.fixedByServer { Text("settings.deployTargets.fixed") }
            }
        }
    }
}
