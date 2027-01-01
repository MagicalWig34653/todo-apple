import SwiftUI
import TodoCore

/// Deploys waiting for this account (card 92516C58): the one entry for "Für dich", "Überblick" and "Jetzt", like
/// `WaitingDeploys.svelte` of the web app. A row opens the plan in the deploy sheet, where it is confirmed or declined.
/// Nothing waits = nothing is drawn.
struct WaitingDeploysSection: View {
    let items: [WaitingDeploy]
    @Binding var opened: WaitingDeploy?

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                Label {
                    Text(Self.title(items.count))
                        .accessibilityIdentifier("deploy.waiting.title")
                } icon: { Image(systemName: Self.symbol).foregroundStyle(Color.priority(2)).accessibilityHidden(true) }
                .font(Font.sectionTitle).foregroundStyle(Color.textSecondary)
                .accessibilityAddTraits(.isHeader)
                ForEach(items) { item in
                    Button { opened = item } label: { WaitingDeployRow(item: item) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("deploy.waiting.row")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The one symbol for a waiting deploy, here and in the sidebar.
    static let symbol = "paperplane.fill"

    static func title(_ count: Int) -> LocalizedStringKey {
        count == 1 ? "deploy.waiting.titleOne" : "deploy.waiting.title \(count)"
    }
}

private struct WaitingDeployRow: View {
    let item: WaitingDeploy

    private var counts: String {
        let upload = item.upload == 1 ? String(localized: "deploy.waiting.uploadOne") : String(localized: "deploy.waiting.upload \(item.upload)")
        let delete = item.delete == 0 ? nil
            : item.delete == 1 ? String(localized: "deploy.waiting.deleteOne") : String(localized: "deploy.waiting.delete \(item.delete)")
        let stand = item.stand.map { item.refClaimed == true ? String(localized: "deploy.waiting.claimed \($0)") : $0 }
        return [item.isRollback ? String(localized: "deploy.waiting.rollback") : nil, stand, upload, delete]
            .compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: Space.s) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                AdaptiveStack(spacing: Space.s) {
                    DeployStageBadge(isProd: item.isProd)
                    Text(verbatim: item.targetName).font(.rowTitle.weight(.semibold)).foregroundStyle(Color.primary)
                }
                Text(verbatim: [item.projectName, item.requestedAt.map { CommandFormat.relative($0, now: Date()) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.rowMeta).foregroundStyle(Color.textSecondary)
                // What this deploy belongs to: its cards, else the plan's note.
                if !item.cards.isEmpty {
                    Text("deploy.waiting.card \(item.cards.map { "„\($0.title)“" }.joined(separator: ", "))")
                        .font(.subheadline).foregroundStyle(Color.primary)
                } else if let note = item.note, !note.isEmpty {
                    Text(verbatim: note).font(.subheadline).foregroundStyle(Color.primary)
                }
                Text(verbatim: counts).font(.rowMeta).foregroundStyle(Color.textSecondary)
                if item.blocked == true {
                    Label("deploy.waiting.locked", systemImage: "lock.fill").font(.rowMeta).foregroundStyle(Color.dueOverdue)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .contentShape(Rectangle())
    }
}

/// Test or production, told by word and shape, not only by colour.
struct DeployStageBadge: View {
    let isProd: Bool

    var body: some View {
        Group {
            if isProd {
                Label("deploy.stage.prod", systemImage: "exclamationmark.triangle.fill").labelStyle(.titleAndIcon)
                    .foregroundStyle(Color.white).padding(.horizontal, Space.s).padding(.vertical, 2)
                    .background(Color.attentionBlocking, in: Capsule())
            } else {
                Text("deploy.stage.test")
                    .foregroundStyle(Color.textSecondary).padding(.horizontal, Space.s).padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
            }
        }
        .font(.caption.weight(.semibold))
    }
}

extension View {
    /// The deploy sheet of a tapped entry. It hangs on the screen, not on the entry: the entry goes away once decided,
    /// the result must stay readable.
    func waitingDeploySheet(_ opened: Binding<WaitingDeploy?>) -> some View { modifier(WaitingDeploySheet(opened: opened)) }
}

private struct WaitingDeploySheet: ViewModifier {
    @Binding var opened: WaitingDeploy?
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.sheet(item: $opened, onDismiss: { Task { await app.refreshCommandSummary() } }) { item in
            if let project = app.projects.first(where: { $0.id == item.projectID }) {
                DeployTargetsSheet(project: project, planID: item.planID).environment(app).tint(.brandText)
            } else {
                // Not in the local data yet: the way of the notification, which loads it or says it is gone.
                Color.clear.onAppear { opened = nil; app.open(.deployPlan(planID: item.planID, projectID: item.projectID)) }
            }
        }
    }
}

extension AppModel {
    /// What waits for approval now, optionally of one project and everything below it.
    func waitingDeploys(under root: UUID? = nil) -> [WaitingDeploy] {
        let all = commandSummary?.waiting(at: Date()) ?? []
        guard let root else { return all }
        var ids: Set = [root]
        var size = 0
        while size != ids.count {
            size = ids.count
            for p in projects where p.parentID.map(ids.contains) == true { ids.insert(p.id) }
        }
        return all.filter { ids.contains($0.projectID) }
    }
}
