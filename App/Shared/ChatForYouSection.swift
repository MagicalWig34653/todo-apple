import SwiftUI
import TodoCore

// MARK: "Neue Nachrichten an dich" on "Für dich" (concept §10.10, like `ChatForYou.svelte` of the web app)

/// Conversations where the person was named or takes part, from `ChatUnread.forYou`. Without new messages there is no section.
struct ChatForYouSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let entries = app.chatUnread?.forYou ?? []
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text("chat.forYou.title").font(Font.sectionTitle).foregroundStyle(Color.textSecondary)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("chat.forYou.title")
                    CountBadge(count: entries.count)
                }
                Text("chat.forYou.explain").font(.caption).foregroundStyle(Color.textSecondary)
                ForEach(entries) { entry in ChatForYouCard(entry: entry) }
            }
        }
    }
}

private struct ChatForYouCard: View {
    @Environment(AppModel.self) private var app
    let entry: ChatForYouEntry

    /// One conversation, one name: the project chat is "Projekt-Chat" here as in the chat list.
    private var title: String { entry.key == ChatThread.projectKey ? String(localized: "chat.projectChat") : entry.title }

    private var context: String {
        let project = String(localized: "chat.forYou.in \(entry.projectName)")
        let reason = entry.reason == .mention ? String(localized: "chat.forYou.mention") : String(localized: "chat.forYou.reply")
        return "\(project) · \(reason)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            AdaptiveStack(spacing: Space.s) {
                Text(verbatim: title).font(.headline).foregroundStyle(Color.primary)
                Spacer(minLength: 0)
                if let new = ChatWording.newLabel(entry.unread) { NewPill(text: new) }
            }
            Text(verbatim: context).font(.caption).foregroundStyle(Color.textSecondary)
            if let message = entry.lastMessage, let line = ChatWording.lastLine(message) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(verbatim: line).font(.subheadline).foregroundStyle(Color.primary).lineLimit(3)
                    Text(verbatim: ChatWording.clock(message.createdAt)).font(.caption).foregroundStyle(Color.textSecondary)
                }
            }
            Button { app.openConversation(projectID: entry.projectID, key: entry.key) } label: {
                Text("chat.forYou.open").tapTarget()
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("chat.forYou.openNamed \(title) \(entry.projectName)"))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

#if DEBUG
private struct ChatForYouPreview: View {
    @State private var app = AppModel()

    private var sample: ChatUnread? {
        let json = """
        {"total":3,"projects":[],"forYou":[
         {"projectID":"11111111-1111-1111-1111-111111111111","projectName":"Gartenfest","key":"project","title":"Gartenfest","unread":1,"reason":"mention",
          "lastMessage":{"authorName":"Bob","authorKind":"person","body":"@Alice bringst du die Bierbänke mit?","createdAt":"2026-12-16T08:31:00Z"}},
         {"projectID":"11111111-1111-1111-1111-111111111111","projectName":"Gartenfest","key":"task:22222222-2222-2222-2222-222222222222",
          "taskID":"22222222-2222-2222-2222-222222222222","title":"Kuchen bestellen","unread":2,"reason":"reply",
          "lastMessage":{"authorName":"Bob","authorKind":"person","body":"Der Bäcker braucht die Anzahl bis Freitag.","createdAt":"2026-12-16T08:31:00Z"}}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ChatUnread.self, from: Data(json.utf8))
    }

    var body: some View {
        ScrollView { ChatForYouSection().padding(Space.page) }
            .background(Color.canvas)
            .environment(app)
            .onAppear { app.chatUnread = sample }
    }
}

#Preview("For you chat light") { ChatForYouPreview().preferredColorScheme(.light) }
#Preview("For you chat dark") { ChatForYouPreview().preferredColorScheme(.dark) }
#Preview("For you chat accessibility5") { ChatForYouPreview().dynamicTypeSize(.accessibility5) }
#endif
