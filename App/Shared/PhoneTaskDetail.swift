#if os(iOS)
import SwiftUI
import TodoCore
import UIKit

/// The iPhone task page, rebuilt from the phone view of the web app's card window (`CardDetailBody.svelte`, card 5A6D2F68).
/// Model, actions and the property menus stay in `TaskDetailView`; this is only what is on screen.
extension TaskDetailView {
    static var phonePageColor: Color { PWA.color(0xe9eaed, 0x1d1e20, cream: 0xe6e6e3) }

    var phonePage: some View {
        ScrollView {
            // Not lazy: the scroll targets of a push must exist as soon as the card is loaded.
            VStack(alignment: .leading, spacing: 16) {
                phoneHead
                if focusClosed {
                    Label("push.card.closed", systemImage: "checkmark.circle")
                        .font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.text2)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
                        .accessibilityIdentifier("card.closed")
                }
                if !awaitsAgentWork {
                    phoneQuestions
                    phoneProperties
                    phoneTabs
                    if phoneTab == "history" { phoneHistory }
                    else if phoneTab == "tech", showsPipeline { phonePipeline }
                    else { phoneOverview }
                } else {
                    SkeletonRows(count: 4).padding(16).pwaModule().accessibilityIdentifier("card.loading")
                }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 40)
            .foregroundStyle(PWA.text)
            .font(PWA.font(14, relativeTo: .subheadline))
            .environment(\.pwaLook, true)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Self.phonePageColor)
    }

    // MARK: Head (title, ids, times, progress)

    private var phoneHead: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                TaskCheckbox(checked: model.task.isDone, priority: 0, size: 28) {
                    Task { await model.setStatus(model.task.isDone ? .open : .done, app) }
                    Haptics.success()
                }
                TextField(accessible: "task.title", text: $title, axis: .vertical)
                    .font(PWA.font(28, relativeTo: .title)).tracking(-0.5)
                    .strikethrough(model.task.isDone)
                    .foregroundStyle(model.task.isDone ? PWA.muted : PWA.text)
                    .padding(.top, 4)
                    .onSubmit(saveText)
                    .accessibilityIdentifier("task.title")
            }
            FlowLayout(spacing: 10) {
                phoneID
                phoneStatusPill
            }
            FlowLayout(spacing: 6) {
                let ofTask = model.context?.namesTaskTimes == true
                AuditTimeText(date: model.context?.task.createdAt ?? model.task.createdAt, label: ofTask ? "time.taskCreated" : "time.created", identifier: "audit.created")
                AuditTimeText(date: model.context?.task.updatedAt ?? model.task.updatedAt, label: ofTask ? "time.taskUpdated" : "time.updated", identifier: "audit.updated")
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            if let context = model.context { phoneProgress(context.progress.percent) }
            if let reason = model.context?.workflow.blockedReason, !reason.isEmpty {
                Label { MarkdownText(reason) } icon: { Image(systemName: "hand.raised.fill") }
                    .foregroundStyle(PWA.bad)
            }
        }
    }

    private var phoneID: some View {
        let short = String(model.task.id.uuidString.prefix(8))
        return Button {
            UIPasteboard.general.string = model.task.id.uuidString
            Haptics.success()
        } label: {
            HStack(spacing: 6) {
                Text("phone.task.card").foregroundStyle(PWA.muted)
                Text(verbatim: short).font(PWA.mono(12, .regular)).foregroundStyle(PWA.text2)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .pwaWell(Capsule())
            }
            .font(PWA.font(12, relativeTo: .caption))
            .frame(minHeight: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("phone.task.copyID \(short)"))
        .accessibilityIdentifier("task.id")
    }

    private var phoneStatusPill: some View {
        let status = TaskStatus(rawValue: model.task.status) ?? .open
        let dot: Color = switch status {
        case .open: PWA.muted
        case .inProgress: .blue
        case .inReview: PWA.signal
        case .done: .green
        }
        return HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 8, height: 8).accessibilityHidden(true)
            statusLabel(status).font(PWA.font(14, .medium, relativeTo: .subheadline))
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .pwaWell(Capsule())
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("task.statusPill")
    }

    private func phoneProgress(_ percent: Int) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(0..<10, id: \.self) { i in
                    Capsule().fill(i < (percent + 5) / 10 ? PWA.tickOn : PWA.dotOff).frame(width: 4, height: 18)
                }
            }
            Spacer(minLength: 8)
            Text(verbatim: "\(percent) %").font(PWA.font(12, .medium, relativeTo: .caption)).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(percent) %"))
    }

    // MARK: Questions

    @ViewBuilder private var phoneQuestions: some View {
        if let context = model.context {
            ForEach(context.questions.filter { $0.isOpen && !app.isSettled($0.id) }) { q in
                phoneTarget(q.id, "question") {
                    PhoneTaskQuestion(question: q, projectID: context.projectID, busy: model.agentBusy,
                                      draft: app.sentAnswers[q.id] ?? "", onChanged: { await model.loadSubtasks(app) }) { answer in
                        Task { await model.answer(q, with: answer, app) }
                    }
                }
                ThreadConversation(taskID: context.task.id, thread: .question(q.id), title: "chat.title.question").id(q.id)
            }
            let answered = context.answeredQuestions + context.questions.filter { $0.isOpen && app.isSettled($0.id) && app.sentAnswers[$0.id] != nil }
            ForEach(answered) { q in
                phoneTarget(q.id, "question") { phoneAnswered(q) }
            }
        }
    }

    private func phoneTarget<Content: View>(_ id: UUID, _ kind: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if focused == id {
                Text("push.card.task \(model.task.title)").font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            content()
        }
        .overlay { if focused == id { RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.brand, lineWidth: 2) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(focused == id ? "card.focus.\(kind)" : "card.\(kind).\(id.uuidString)")
        .id(AgentContextCard.anchor(id))
    }

    private func phoneAnswered(_ q: Question) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if focused == q.id { Text("push.card.answered").foregroundStyle(PWA.text2) }
            FlowLayout(spacing: 6) {
                if let who = q.askerDisplay { Text(verbatim: who) }
                AuditTimeText(date: q.createdAt, label: "time.asked", identifier: "audit.asked")
                AuditTimeText(date: q.answeredAt, label: "time.answered", identifier: "audit.answered")
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            MarkdownText(q.prompt)
            if let answer = q.answer ?? app.sentAnswers[q.id], !answer.isEmpty {
                Text(verbatim: answer).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                    .padding(.horizontal, 12).padding(.vertical, 8).pwaWell(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
    }

    // MARK: Properties

    private var phoneProperties: some View {
        VStack(alignment: .leading, spacing: 0) {
            if phoneMore {
                phoneSection("phone.task.project") {
                    breadcrumb
                }
            }
            if app.directory.supported { phoneAssignee }
            phoneSection("phone.task.date") {
                dueRow
                if pickingDate { datePickerRow }
            }
            phoneSection("task.priority") { priorityRow }
            if phoneMore {
                phoneSection("task.labels") { labelsRow }
                phoneSection("task.reminders") { reminderRow }
                phoneSection("task.repeat") {
                    repeatRow
                    if let rule = model.planning.recurrence { recurrenceDetails(rule) }
                }
                if management, !model.dependencies.isEmpty || model.milestone != nil {
                    PlanningLinksCard(dependencies: model.dependencies, milestone: model.milestone) { t in app.path = [app.tasks.first { $0.id == t.id } ?? t] }
                        .padding(.vertical, 8)
                }
            }
            Button {
                withAnimation(.snappy) { phoneMore.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.down").rotationEffect(.degrees(phoneMore ? 180 : 0))
                    Text(phoneMore ? "phone.task.fewer" : "phone.task.more").multilineTextAlignment(.leading)
                }
                .font(PWA.font(14, .semibold, relativeTo: .subheadline))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("card.moreFields")
            if phoneMore {
                phoneSection("phone.task.details", divider: false) { statusRow }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .pwaModule()
        .task(id: model.task.projectID) { await app.directory.load(model.task.projectID, app) }
    }

    private func phoneSection<Content: View>(_ title: LocalizedStringKey, divider: Bool = true, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PWALabel(text: Text(title))
            content()
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { if divider { Rectangle().fill(PWA.line).frame(height: 1) } }
    }

    private var phoneAssignee: some View {
        let current = model.responsible
        let projectID = model.task.projectID
        let name = current.id.map { app.directory.label($0, serverName: current.name, projectID: projectID, me: app.user) }
            ?? String(localized: "assign.nobody")
        return phoneSection("assign.field") {
            if app.directory.mayAssign(projectID) {
                Menu {
                    Button { assign(nil) } label: { checked("assign.nobody", current.id == nil) }
                    ForEach(app.directory.people(projectID).candidates(for: .task)) { person in
                        Button { assign(person.userID) } label: {
                            if person.userID == current.id { Label { Text(verbatim: person.displayName) } icon: { Image(systemName: "checkmark") } }
                            else { Text(verbatim: person.displayName) }
                        }
                    }
                } label: {
                    HStack {
                        Text(verbatim: name).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down").font(.caption)
                    }
                    .font(PWA.font(16, relativeTo: .body)).foregroundStyle(PWA.text)
                    .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44)
                    .background(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
                    .background(PWA.keyRim, in: RoundedRectangle(cornerRadius: 12).offset(y: 3))
                    .padding(.bottom, 3)
                }
                .disabled(model.assigning)
                .accessibilityIdentifier("assign.field")
            } else {
                Text(verbatim: name).accessibilityIdentifier("assign.field")
            }
        }
    }

    // MARK: Tabs

    private var showsPipeline: Bool { model.pipelineDetail(management: management) != .none && model.pipeline != nil }

    private var phoneTabs: some View {
        var options: [(id: String, title: LocalizedStringKey)] = [("overview", "phone.task.tab.overview"), ("history", "phone.task.tab.history")]
        if showsPipeline { options.append(("tech", "phone.task.tab.tech")) }
        let chosen = options.contains { $0.id == phoneTab } ? phoneTab : "overview"
        return PWASegmented(options: options, chosen: chosen) { phoneTab = $0 }
    }

    @ViewBuilder private var phonePipeline: some View {
        if let pipeline = model.pipeline {
            PipelineCard(pipeline: pipeline, busy: model.pipelineBusy, execution: executionState(pipeline),
                         startOnly: model.pipelineDetail(management: management) == .startOnly) { d, comment in
                Task { await model.decidePlan(d, comment: comment, app) }
            }
        }
    }

    // MARK: Overview

    @ViewBuilder private var phoneOverview: some View {
        if let context = model.context, let review = context.review {
            phoneTarget(review.id, "review") { phoneReview(review, context: context) }
            ThreadConversation(taskID: context.task.id, thread: .review(review.id), title: "chat.title.review").id(review.id)
        }
        phoneDescription
        if let builds = model.context?.builds, !builds.isEmpty { BuildStrip(builds: builds, total: builds.count) }
        phoneSubtasks
        if model.loaded, management || !model.criteria.isEmpty {
            CriteriaCard(criteria: model.criteria, busy: model.criteriaBusy,
                         onAdd: { text in Task { await model.addCriterion(text, app) } },
                         onToggle: { c in Task { await model.updateCriterion(c, completed: !c.completed, app) } },
                         onEdit: { c, text in Task { await model.updateCriterion(c, text: text, app) } },
                         onDelete: { c in Task { await model.deleteCriterion(c, app) } })
        }
        if model.ready {
            AttachmentsSection(taskID: model.task.id, attachments: $model.attachments, named: model.context?.review?.namedAttachmentIDs ?? [])
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
            phoneLatestNote
            VStack(alignment: .leading, spacing: 12) {
                ConversationView(model: model.chat, title: "chat.title.task")
                ChatComposer(model: model.chat, inline: true)
            }
            .padding(16)
            .cardSurface()
            .id(Self.chatAnchor)
        } else {
            SkeletonRows(count: 3).padding(16).pwaModule().accessibilityIdentifier("card.loading")
        }
    }

    @ViewBuilder private func phoneReview(_ review: Review, context: TaskContext) -> some View {
        if review.isPending, !app.isSettled(review.id) {
            ReviewDecisionView(summary: review.summary, requestedBy: review.requestedByLabel, requestedAt: review.createdAt,
                               variants: review.variants,
                               mayDecide: app.mayDecideReview(reviewerID: review.reviewerID, projectID: context.projectID),
                               responsibility: ResponsibilityLine(kind: .review, itemID: review.id, projectID: context.projectID,
                                                                  assigneeID: review.reviewerID, assigneeName: review.assigneeName,
                                                                  runner: review.agentJobID != nil, onChanged: { await model.loadSubtasks(app) }),
                               busy: model.agentBusy,
                               onDecision: { d, note in Task { await model.decide(d, note: note, app) } },
                               onChoose: { variantID in Task { await model.decide(.accept, note: nil, variantID: variantID, app) } })
                .pwaModule()
        } else {
            let accepted = app.isSettled(review.id) && review.isPending
                ? app.sentDecisions[review.id] != .requestChanges : review.state == "accepted"
            VStack(alignment: .leading, spacing: 8) {
                Text(accepted ? "agent.review.accepted" : review.state == "withdrawn" ? "agent.review.withdrawn" : "agent.review.changes")
                    .font(PWA.font(15, .semibold, relativeTo: .headline))
                FlowLayout(spacing: 6) {
                    if let who = review.requestedByLabel { Text(verbatim: who) }
                    AuditTimeText(date: review.createdAt, label: "time.requested", identifier: "audit.requested")
                    AuditTimeText(date: review.decidedAt, label: "time.decided", identifier: "audit.decided")
                }
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                MarkdownText(review.summary)
                if review.state == "accepted", let chosen = review.chosenVariant, let text = review.chosenText {
                    Text(verbatim: text).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                    ChosenVariantView(review: review, chosen: chosen)
                }
                if let note = review.decisionNote, !note.isEmpty { MarkdownText(note).foregroundStyle(PWA.text2) }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .pwaModule()
            .environment(\.variantTaskID, context.task.id)
            .accessibilityIdentifier("agent.review.result")
        }
    }

    private var phoneDescription: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "text.alignleft").foregroundStyle(PWA.muted).padding(.top, 2).accessibilityHidden(true)
            if editingDescription || text.isEmpty {
                TextField(accessible: "task.description", text: $text, axis: .vertical)
                    .lineLimit(1...30)
                    .focused($descriptionFocused)
                    .accessibilityIdentifier("task.description")
            } else {
                // Formatted like the web app until tapped, then the plain text to edit.
                MarkdownText(text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { editingDescription = true; descriptionFocused = true }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("task.description")
            }
        }
        .font(PWA.font(15))
        .onChange(of: descriptionFocused) { _, on in if !on { editingDescription = false; saveText() } }
    }

    private var phoneSubtasks: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.subtasks) { sub in
                HStack(spacing: 10) {
                    TaskCheckbox(checked: sub.isDone, priority: 0, size: 22) { Haptics.check(); Task { await model.toggleSubtask(sub, app) } }
                    Text(verbatim: sub.title).font(PWA.font(14, .medium, relativeTo: .subheadline)).strikethrough(sub.isDone)
                        .foregroundStyle(sub.isDone ? PWA.muted : PWA.text)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { Rectangle().fill(PWA.line).frame(height: 1) }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus").foregroundStyle(PWA.muted).accessibilityHidden(true)
                TextField(accessible: "subtask.add", text: $newSubtask).submitLabel(.done).accessibilityIdentifier("subtask.add").onSubmit {
                    let t = newSubtask; newSubtask = ""
                    Task { await model.addSubtask(t, app); await meta.refresh(app) }
                }
            }
            .frame(minHeight: 44)
        }
    }

    private var latestNote: ProgressNote? {
        model.context?.progressNotes.max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    @ViewBuilder private var phoneLatestNote: some View {
        if let note = latestNote {
            VStack(alignment: .leading, spacing: 6) {
                phoneNoteHead(note, title: true)
                MarkdownText(note.note).lineLimit(3)
                Button("phone.task.allNotes \(model.context?.progressNotes.count ?? 0)") { phoneTab = "history" }
                    .font(PWA.font(14, .semibold, relativeTo: .subheadline)).buttonStyle(.plain).frame(minHeight: 32)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .pwaModule()
        }
    }

    private func phoneNoteHead(_ note: ProgressNote, title: Bool) -> some View {
        FlowLayout(spacing: 6) {
            if title { Text("phone.task.latestNote") }
            if let who = note.actorLabel { Text(verbatim: who) }
            AuditTimeText(date: note.createdAt, identifier: "audit.note")
            if let percent = note.percent { Text(verbatim: "\(percent) %") }
        }
        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
    }

    // MARK: History

    private var phoneHistory: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let notes = model.context?.progressNotes, !notes.isEmpty {
                PWALabel(text: Text("phone.task.notes"))
                ForEach(notes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        phoneNoteHead(note, title: false)
                        MarkdownText(note.note)
                    }
                }
            }
            PWALabel(text: Text("task.activity"))
            if model.activity.isEmpty {
                Text("phone.task.noActivity").foregroundStyle(PWA.muted)
            }
            ForEach(model.activity) { a in
                VStack(alignment: .leading, spacing: 2) {
                    activityText(a.kind)
                    FlowLayout(spacing: 6) {
                        if let at = a.createdAt { Text(at, format: .dateTime.day().month().year().hour().minute()) }
                        if let name = a.actorName { Text(verbatim: name) }
                    }
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The waiting question of the web app's card (`QuestionAnswer.svelte`): signal frame, keys for the options, own answer.
private struct PhoneTaskQuestion: View {
    let question: Question
    let projectID: UUID?
    let busy: Bool
    let draft: String
    let onChanged: () async -> Void
    let answer: (String) -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("phone.task.question", systemImage: "questionmark.circle")
                .font(PWA.font(12.5, .semibold, relativeTo: .caption)).foregroundStyle(PWA.signalInk)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(PWA.signal, in: Capsule())
            FlowLayout(spacing: 6) {
                if let who = question.askerDisplay { Text(verbatim: who) }
                if question.blocking { Text("cc.question.blocking") }
                AuditTimeText(date: question.createdAt, label: "time.asked", identifier: "audit.asked")
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            MarkdownText(question.prompt).font(PWA.font(15, .semibold))
            ResponsibilityLine(kind: .question, itemID: question.id, projectID: projectID,
                               assigneeID: question.assigneeID, assigneeName: question.assigneeName,
                               runner: question.agentQuestionID != nil, onChanged: onChanged)
            PhoneEntryButton(look: .card, focus: .question(question.id))
            if !question.options.isEmpty {
                PWAKeyRow(basis: 128) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                        Button { answer(option) } label: { Text(verbatim: option) }
                            .buttonStyle(PWAKey(primary: index == 0))
                            .disabled(busy)
                    }
                }
            }
            PWAField(placeholder: "cc.question.placeholder", text: $text, busy: busy, sendLabel: "cc.question.send") {
                let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { return }
                answer(value)
                text = ""
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PWA.signal, lineWidth: 2).allowsHitTesting(false))
        .onAppear { if text.isEmpty { text = draft } }
    }
}
#endif
