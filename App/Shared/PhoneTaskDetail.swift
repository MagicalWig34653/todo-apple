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
                // Questions and the review come with the card's context: they are there at once and stay while the rest
                // loads. The fields wait: editing them before they have arrived would overwrite them.
                phoneQuestions
                if !awaitsAgentWork {
                    phoneProperties
                    phoneTabs
                }
                if !awaitsAgentWork, phoneTab == "history" { phoneHistory }
                else if !awaitsAgentWork, phoneTab == "tech", showsPipeline { phonePipeline }
                else { phoneOverview }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 40)
            .foregroundStyle(PWA.text)
            .font(PWA.font(14, relativeTo: .subheadline))
            .environment(\.pwaLook, true)
            .environment(\.plainHandover, true)
            // Links and menu labels in the text colour like the web app, not in the accent colour.
            .tint(PWA.text)
        }
        .hardTopEdge()
        .toolbarBackground(Self.phonePageColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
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
                AuditTimeText(date: model.context?.task.createdAt ?? model.task.createdAt, label: "time.created", identifier: "audit.created")
                Text(verbatim: "·").accessibilityHidden(true)
                AuditTimeText(date: model.context?.task.updatedAt ?? model.task.updatedAt, label: "time.updated", identifier: "audit.updated")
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
        // The one place of the status on the page: it shows it and changes it.
        return Menu {
            Picker("task.status", selection: statusBinding) {
                ForEach(TaskStatus.allCases, id: \.self) { statusLabel($0).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(dot).frame(width: 8, height: 8).accessibilityHidden(true)
                statusLabel(status).font(PWA.font(14, .medium, relativeTo: .subheadline))
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(PWA.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, 10).padding(.vertical, 4)
            .pwaWell(Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("task.status"))
        .accessibilityValue(statusLabel(status))
        .accessibilityIdentifier("task.statusPill")
    }

    private func phoneProgress(_ percent: Int) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(0..<10, id: \.self) { i in
                    Capsule().fill(i < (percent + 5) / 10 ? PWA.tickOn : PWA.dotOff).frame(width: 4, height: 18)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            // VoiceOver reads the number as a sentence; a container of its own would be a too small control to the audit.
            Text(verbatim: "\(percent) %").font(PWA.font(12, .medium, relativeTo: .caption)).monospacedDigit()
                .accessibilityLabel(Text("phone.task.progress.a11y \(percent)"))
        }
    }

    // MARK: Questions

    private var answeredInHistory: [Question] {
        (model.context?.answeredQuestions ?? []).filter { $0.id != focused }
    }

    @ViewBuilder private var phoneQuestions: some View {
        if let context = model.context {
            ForEach(context.questions.filter { $0.isOpen && !app.isSettled($0.id) }) { q in
                phoneTarget(q.id, "question") {
                    PhoneTaskQuestion(question: q, busy: model.agentBusy, projectID: context.projectID,
                                      draft: app.sentAnswers[q.id] ?? "", onChanged: { await model.loadSubtasks(app) }) { answer, own in
                        Task { await model.answer(q, with: answer, freeText: own, app) }
                    }
                }
                if q.agentQuestionID == nil, let me = app.user?.id,
                   (q.askedByType == "Person" && q.askedByID == me) || q.assigneeID == me {
                    Button("phone.task.withdraw") { Task { await model.withdraw(q, app) } }
                        .font(PWA.font(14, .semibold, relativeTo: .subheadline)).buttonStyle(.plain)
                        .frame(minHeight: 44).disabled(model.agentBusy)
                        .accessibilityIdentifier("question.withdraw")
                }
                PhoneThreadConversation(taskID: context.task.id, thread: .question(q.id), title: "chat.title.question", attached: attachmentList).id(q.id)
            }
            // The one just answered (and the one a push or "Für dich" opened) stays in place.
            let kept = context.answeredQuestions.filter { $0.id == focused }
                + context.questions.filter { $0.isOpen && app.isSettled($0.id) && app.sentAnswers[$0.id] != nil }
            ForEach(kept) { q in
                phoneTarget(q.id, "question") { phoneAnswered(q) }
            }
        }
    }

    private var attachmentList: Binding<[TaskAttachment]> {
        Binding(get: { model.attachments }, set: { model.attachments = $0 })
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
            if app.directory.supported { phoneAssignee }
            phoneDate
            phonePriority
            if phoneMore {
                phoneSection("task.labels") { labelsRow }
                phoneSection("task.reminders") { reminderRow }
                phoneSection("task.repeat") {
                    repeatRow
                    if let rule = model.planning.recurrence { recurrenceDetails(rule) }
                }
                if model.loaded, model.rightsKnown { PhoneAutoStart(model: model) }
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

    /// "Datum" with a plus like the web app; a set date is one line with a cross.
    private var phoneDate: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                PWALabel(text: Text("phone.task.date"))
                Spacer(minLength: 8)
                Menu {
                    ForEach(DuePreset.allCases) { preset in
                        Button { setDue(preset.date) } label: { Label(preset.title, systemImage: preset.icon) }
                    }
                    Button { if model.planning.dueAt == nil { setDue(DueFormat.tomorrow()) }; withAnimation { pickingDate.toggle() } } label: { Label("due.pick", systemImage: "calendar") }
                } label: {
                    Image(systemName: "plus").foregroundStyle(PWA.text).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text("due.pick"))
                .accessibilityIdentifier("task.due.add")
            }
            if let due = model.planning.dueAt {
                HStack {
                    Button { withAnimation { pickingDate.toggle() } } label: {
                        Text("phone.task.due \(DueFormat.text(due))").foregroundStyle(DueFormat.style(due).color)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("task.due")
                    Button { pickingDate = false; setDue(nil) } label: {
                        Image(systemName: "xmark").foregroundStyle(PWA.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("due.none"))
                }
            }
            if let start = model.planning.plannedAt {
                HStack {
                    Text("phone.task.planned \(model.planning.plannedAllDay ? start.formatted(.dateTime.day().month().year()) : start.formatted(.dateTime.day().month().year().hour().minute()))")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityIdentifier("task.planned")
                    Button { removePlannedStart() } label: {
                        Image(systemName: "xmark").foregroundStyle(PWA.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("phone.task.planned.remove"))
                    .accessibilityIdentifier("task.planned.remove")
                }
            }
            if pickingDate { datePickerRow }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(PWA.line).frame(height: 1) }
    }

    private var phonePriority: some View {
        let p = model.planning.priority
        return phoneSection("task.priority") {
            HStack(spacing: 10) {
                Image(systemName: p == 0 ? "flag" : "flag.fill").foregroundStyle(p == 0 ? PWA.muted : Color.priority(p)).accessibilityHidden(true)
                Menu {
                    ForEach([3, 2, 1, 0], id: \.self) { v in
                        Button { setPriority(v) } label: { checkedPriority(v, p == v) }
                    }
                } label: {
                    priorityName(p)
                }
                .menuStyle(.button).buttonStyle(PhoneSelectKey())
                .accessibilityIdentifier("task.priority.menu")
            }
        }
    }

    private func priorityName(_ p: Int) -> Text {
        switch p {
        case 3: Text("phone.task.priority.3")
        case 2: Text("phone.task.priority.2")
        case 1: Text("phone.task.priority.1")
        default: Text("phone.task.priority.0")
        }
    }

    @ViewBuilder private func checkedPriority(_ v: Int, _ on: Bool) -> some View {
        Label { priorityName(v) } icon: { Image(systemName: on ? "checkmark" : "flag") }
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
                    Text(verbatim: name)
                }
                .menuStyle(.button).buttonStyle(PhoneSelectKey())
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
            PhoneThreadConversation(taskID: context.task.id, thread: .review(review.id), title: "chat.title.review", attached: attachmentList).id(review.id)
        }
        if awaitsAgentWork {
            SkeletonRows(count: 4).padding(16).pwaModule().accessibilityIdentifier("card.loading")
        } else {
            phoneOverviewFields
        }
    }

    @ViewBuilder private var phoneOverviewFields: some View {
        phoneDescription
        if let builds = model.context?.builds, !builds.isEmpty { BuildStrip(builds: builds, total: builds.count) }
        let pictures = model.attachments.filter { $0.isImage && $0.supersededAt == nil }
        if !pictures.isEmpty { PhoneGallery(pictures: pictures) }
        phoneSubtasks
        if model.loaded, management || !model.criteria.isEmpty {
            PhoneCriteria(criteria: model.criteria, busy: model.criteriaBusy,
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
            PhoneConversation(model: model.chat, attached: attachmentList)
                .padding(16)
                .pwaModule()
                .id(Self.chatAnchor)
        } else {
            SkeletonRows(count: 3).padding(16).pwaModule().accessibilityIdentifier("card.loading")
        }
    }

    @ViewBuilder private func phoneReview(_ review: Review, context: TaskContext) -> some View {
        if review.isPending, !app.isSettled(review.id) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    PWAStatus(state: .waiting, title: Text("feed.kind.review")).padding(.bottom, 4)
                    if let by = review.requestedByLabel {
                        Text("pwa.requestedBy \(by)").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                    }
                    AuditTimeText(date: review.createdAt, label: "time.requested", identifier: "audit.requested")
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                    if !review.variants.isEmpty { ChoiceNeededBadge() }
                    MarkdownText(review.summary).fixedSize(horizontal: false, vertical: true)
                }
                ResponsibilityLine(kind: .review, itemID: review.id, projectID: context.projectID, assigneeID: review.reviewerID,
                                   assigneeName: review.assigneeName, runner: review.agentJobID != nil,
                                   onChanged: { await model.loadSubtasks(app) })
                if app.mayDecideReview(reviewerID: review.reviewerID, projectID: context.projectID) {
                    PhoneReviewControls(variants: review.variants, busy: model.agentBusy) { decision, note, variantID in
                        Task { await model.decide(decision, note: note, variantID: variantID, app) }
                    }
                    .environment(\.variantTaskID, context.task.id)
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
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
                PhoneMarkdown(source: text)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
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
                        .accessibilityLabel(Text(sub.isDone ? "phone.task.subtask.markOpen \(sub.title)" : "phone.task.subtask.markDone \(sub.title)"))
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
            Text(verbatim: note.actorLabel ?? String(localized: "phone.task.someone"))
            AuditTimeText(date: note.createdAt, identifier: "audit.note")
            if let percent = note.percent { Text(verbatim: "\(percent) %") }
        }
        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
    }

    // MARK: History

    private func phoneOpenInHistory(_ q: Question) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FlowLayout(spacing: 6) {
                if let who = q.askerDisplay { Text(verbatim: who) }
                AuditTimeText(date: q.createdAt, label: "time.asked", identifier: "audit.asked")
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            MarkdownText(q.prompt).font(PWA.font(14, .semibold, relativeTo: .subheadline))
            Text("phone.task.questions.open").foregroundStyle(PWA.text2)
        }
    }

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
            let open = (model.context?.questions ?? []).filter(\.isOpen)
            if !open.isEmpty || !answeredInHistory.isEmpty {
                PWALabel(text: Text("phone.task.questions"))
                ForEach(open) { q in phoneOpenInHistory(q) }
                ForEach(answeredInHistory) { q in phoneAnswered(q) }
            }
            PWALabel(text: Text("phone.task.events"))
            Text("phone.task.events.hint").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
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

/// The web app's `AutoStartToggle.svelte`: may the guard start this card at its planned start.
private struct PhoneAutoStart: View {
    let model: TaskDetailModel
    @State private var device: UUID?
    @Environment(AppModel.self) private var app

    var body: some View {
        let block = AutoStartBlock.check(status: model.task.status, plannedAt: model.planning.plannedAt, allDay: model.planning.plannedAllDay,
                                         isOwner: model.mayStart, bindings: model.startBindings.count)
        let enabled = model.planning.autoStart
        let devices = model.startBindings.uniquelyKeyed { $0.deviceID.uuidString }.map(\.item)
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { enabled }, set: { on in Task { await model.setAutoStart(on, device: device, app) } })) {
                Text("phone.task.autostart").font(PWA.font(14, .medium, relativeTo: .subheadline))
            }
            .tint(Color.brand)
            .disabled(model.autoStartSaving || (!enabled && block != nil) || (enabled && !model.mayStart))
            .accessibilityIdentifier("card.autostart")
            Group {
                if let block, !enabled || block == .owner { Text(reason(block)) }
                else { Text("phone.task.autostart.hint") }
                if model.autoStartAllowed == false { Text("phone.task.autostart.accountOff") }
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            .fixedSize(horizontal: false, vertical: true)
            if devices.count > 1, !enabled, model.mayStart {
                Picker("phone.task.autostart.device", selection: $device) {
                    Text(verbatim: "–").tag(UUID?.none)
                    ForEach(devices) { Text(verbatim: $0.deviceLabel).tag(UUID?.some($0.deviceID)) }
                }
                .tint(PWA.text)
            }
            if let error = model.autoStartError {
                Text(String(localized: error)).font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.bad)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(PWA.line).frame(height: 1) }
    }

    private func reason(_ block: AutoStartBlock) -> LocalizedStringKey {
        switch block {
        case .owner: "phone.task.autostart.block.owner"
        case .done: "phone.task.autostart.block.done"
        case .noStart: "phone.task.autostart.block.start"
        case .allDay: "phone.task.autostart.block.allDay"
        case .noBinding: "phone.task.autostart.block.binding"
        }
    }
}

/// The waiting question of the web app's card (`QuestionAnswer.svelte`): signal frame, keys for the options, own answer.
private struct PhoneTaskQuestion: View {
    let question: Question
    let busy: Bool
    let projectID: UUID?
    let draft: String
    let onChanged: () async -> Void
    /// The answer and whether it is the person's own text (not one of the options).
    let answer: (String, Bool) -> Void
    @State private var text = ""
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWAStatus(state: .waiting, title: Text("phone.task.question"))
            if let asker = question.askerDisplay {
                Text(question.blocking ? "pwa.askedBy.blocking \(asker)" : "pwa.askedBy \(asker)")
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            AuditTimeText(date: question.createdAt, label: "time.asked", identifier: "audit.asked")
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            MarkdownText(question.prompt).font(PWA.font(15, .semibold))
            ResponsibilityLine(kind: .question, itemID: question.id, projectID: projectID,
                               assigneeID: question.assigneeID, assigneeName: question.assigneeName,
                               runner: question.agentQuestionID != nil, onChanged: onChanged)
            // An entry that shows nothing (no conversation possible) would still take a gap below the line.
            if app.phone.account == nil || app.phone.state == .ready { PhoneEntryButton(look: .card, focus: .question(question.id)) }
            if !question.options.isEmpty {
                PhoneOptions(options: question.options.uniquelyKeyed { $0 }.map { ($0.id, $0.item) }, busy: busy) { answer($1, false) }
            }
            PhoneField(placeholder: question.options.isEmpty ? "pwa.answerPlaceholder" : "pwa.ownAnswer", text: $text, busy: busy,
                       sendLabel: "cc.question.send", fieldID: "question.answer", sendID: "question.send") {
                let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !busy else { return }
                answer(value, !question.options.isEmpty)
                text = ""
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PWA.signal, lineWidth: 2).allowsHitTesting(false))
        .onAppear { if text.isEmpty { text = draft } }
    }
}

private extension View {
    /// Content must not stay readable under the floating toolbar buttons.
    @ViewBuilder func hardTopEdge() -> some View {
        if #available(iOS 26.0, *) { scrollEdgeEffectStyle(.hard, for: .top) } else { self }
    }
}
#endif
