import SwiftUI
import TodoCore

/// "Für mich", the first section of "Für dich" (card E9300901): questions, reviews and cards assigned to this account,
/// answerable here, with loading, empty and failure state.
struct ForMeSection: View {
    @Environment(AppModel.self) private var app
    let model: ForMeModel
    let roleAsks: RoleAskModel
    /// After a handover: reload this section and the feed below.
    let changed: () async -> Void

    var body: some View {
        if model.shownPhase(app) != .hidden {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text("forMe.title").font(Font.sectionTitle).foregroundStyle(Color.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("forMe.title")
                    let count = (model.visible(app)?.count ?? 0) + app.assistant.requests.count + roleAsks.pending.count
                    if count > 0 { CountBadge(count: count) }
                }
                switch model.shownPhase(app) {
                case .loading:
                    SkeletonRows(count: 2)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("forMe.loading"))
                        .accessibilityIdentifier("forMe.loading")
                case .failed: failure
                case .empty:
                    // A waiting request (assistant or role) is something that waits.
                    if app.assistant.requests.isEmpty, roleAsks.rows.isEmpty {
                        Label("forMe.empty", systemImage: "checkmark.circle")
                            .font(.subheadline).foregroundStyle(Color.textSecondary)
                            .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
                            .cardSurface()
                            .accessibilityIdentifier("forMe.empty")
                    }
                case .content: if let data = model.visible(app) { entries(data) }
                case .hidden: EmptyView()
                }
                if !app.assistant.requests.isEmpty { AssistantRequestsSection() }
                if !roleAsks.rows.isEmpty { RoleAskSection(model: roleAsks) }
            }
        }
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Label("forMe.failed", systemImage: "wifi.exclamationmark")
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("forMe.failed")
            Button("forMe.retry") { Task { await model.load(app) } }
                .buttonStyle(.bordered).controlSize(.large).disabled(model.loading)
                .accessibilityIdentifier("forMe.retry")
        }
        .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    @ViewBuilder private func entries(_ data: ForMe) -> some View {
        if model.failed {
            Label("forMe.stale", systemImage: "wifi.exclamationmark").font(.footnote).foregroundStyle(Color.textSecondary)
        }
        ForEach(data.questions) { q in
            card(q.id) {
                projectLine(q.projectName, q.projectID)
                QuestionAnswerView(prompt: q.prompt, options: q.options, asker: q.askerDisplay, blocking: q.blocking, askedAt: q.createdAt,
                                   taskTitle: q.taskTitle,
                                   responsibility: ResponsibilityLine(kind: .question, itemID: q.id, projectID: q.projectID, assigneeID: q.assigneeID,
                                                                      assigneeName: q.assigneeName, runner: q.agentQuestionID != nil, entry: q.prompt, onChanged: changed),
                                   busy: model.busy.contains(q.id), talkFocus: .question(q.id), draft: app.sentAnswers[q.id] ?? "") { answer in
                    Task { await model.answer(q, with: answer, app) }
                }
                openButton(q.id) { open(q.taskID, q.projectID, q.taskTitle, .question(q.id)) }
            }
        }
        ForEach(data.reviews) { r in
            card(r.id) {
                projectLine(r.projectName, r.projectID)
                ReviewDecisionView(summary: r.summary, requestedBy: r.requestedByLabel, requestedAt: r.createdAt, taskTitle: r.taskTitle,
                                   variants: r.variants, mayDecide: app.mayDecideReview(reviewerID: r.reviewerID, projectID: r.projectID),
                                   responsibility: ResponsibilityLine(kind: .review, itemID: r.id, projectID: r.projectID, assigneeID: r.reviewerID,
                                                                      assigneeName: r.assigneeName, runner: r.agentJobID != nil, entry: r.summary, onChanged: changed),
                                   busy: model.busy.contains(r.id),
                                   onDecision: { d, note in Task { await model.decide(r, d, note: note, app) } },
                                   onChoose: { variant in Task { await model.decide(r, .accept, note: nil, variantID: variant, app) } })
                    .environment(\.variantTaskID, r.taskID)
                openButton(r.id) { open(r.taskID, r.projectID, r.taskTitle, .review(r.id)) }
            }
        }
        if !data.tasks.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(data.tasks.enumerated()), id: \.element.id) { index, task in
                    if index > 0 { Divider().padding(.leading, TapTarget.minimum) }
                    // The local copy carries unsent edits (a tick made offline).
                    TaskRow(task: app.tasks.first { $0.id == task.id } ?? task)
                        .padding(.vertical, Space.xxs).padding(.trailing, Space.s)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("forMe.item.\(task.id.uuidString)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
        if data.truncated { Text("forMe.truncated").font(.caption).foregroundStyle(Color.textSecondary) }
    }

    private func card<Content: View>(_ id: UUID, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.s) { content() }
            .padding(Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("forMe.item.\(id.uuidString)")
    }

    @ViewBuilder private func projectLine(_ name: String?, _ id: UUID?) -> some View {
        if let name, let id {
            HStack(spacing: Space.xs) {
                ProjectDot(id: id, size: 8)
                Text(verbatim: name)
            }
            .font(.caption).foregroundStyle(Color.textSecondary).padding(.horizontal, Space.xs)
        }
    }

    private func openButton(_ id: UUID, open: @escaping () -> Void) -> some View {
        Button(action: open) { Text("forMe.open").fontWeight(.semibold).foregroundStyle(Color.brandText).tapTarget() }
            .buttonStyle(.plain).font(.footnote)
            .padding(.horizontal, Space.xs)
            .accessibilityIdentifier("forMe.open.\(id.uuidString)")
    }

    private func open(_ taskID: UUID, _ projectID: UUID?, _ title: String?, _ focus: CardFocus) {
        guard let projectID = projectID ?? app.tasks.first(where: { $0.id == taskID })?.projectID else { return }
        app.cardFocus = .init(taskID: taskID, focus: focus)
        app.path = [app.tasks.first { $0.id == taskID } ?? TodoTask(id: taskID, projectID: projectID, title: title ?? "")]
    }
}
