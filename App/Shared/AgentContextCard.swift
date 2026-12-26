import SwiftUI
import TodoCore

// MARK: Agent context in the task detail

/// What agents are doing on this card, shown at the top of the task detail: who works on it, progress, the latest
/// progress note, open questions and the pending review (answerable here, each with its own chat like the PWA), the
/// decided review with its chat, acceptance criteria and build screenshots. Hidden when the card has no agent activity,
/// so plain to-dos keep their short detail.
struct AgentContextCard: View {
    @Environment(AppModel.self) private var app
    let context: TaskContext
    let busy: Bool
    let onAnswer: (Question, String) -> Void
    let onDecide: (ReviewDecision, String?) -> Void
    /// Chosen variant of a review with variants (accepts the review with it).
    var onChoose: (String) -> Void = { _ in }
    /// Question or review a push or "Für mich" asked for: outlined.
    var focused: UUID?
    /// Named inside the outlined block: the card is scrolled there, so the task's title is out of view.
    var taskTitle = ""
    /// The focused question or review is laid out (it is then scrolled to).
    var onFocusShown: (UUID) -> Void = { _ in }
    /// After "Weitergeben".
    var onHandOver: () async -> Void = {}

    /// Scroll target of a question or review on the card.
    static func anchor(_ id: UUID) -> String { "focus-\(id.uuidString)" }

    static func hasContent(_ c: TaskContext) -> Bool {
        c.workflow.claimedLabel != nil || c.workflow.blockedReason?.isEmpty == false || !c.progressNotes.isEmpty
            || c.hasVisibleQuestions || c.review != nil || !c.builds.isEmpty
    }

    private var openQuestions: [Question] { context.questions.filter { $0.isOpen && !app.isSettled($0.id) } }
    /// Answered just now: shown as answered while the server has not said so yet.
    private var justAnswered: [Question] { context.questions.filter { $0.isOpen && app.isSettled($0.id) && app.sentAnswers[$0.id] != nil } }
    private var latestNote: ProgressNote? { context.progressNotes.max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) } }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            header
            if let reason = context.workflow.blockedReason, !reason.isEmpty {
                Label { MarkdownText(reason) } icon: { Image(systemName: LanePresentation.symbol("blocked")) }
                    .font(.subheadline).foregroundStyle(Color.dueOverdue)
            }
            if context.progress.source != "none" { progress }
            // The asked question or review stands first: chats of the others load later and would push it down.
            if let review = context.review, focused == review.id { reviewBlock(review) }
            ForEach(context.answeredQuestions + justAnswered) { q in
                if focused == q.id { answeredBlock(q) }
            }
            ForEach(openQuestions.filter { $0.id == focused } + openQuestions.filter { $0.id != focused }) { q in
                focusTarget(q.id, "question") {
                    QuestionAnswerView(prompt: q.prompt, options: q.options, asker: q.askerDisplay, blocking: q.blocking, askedAt: q.createdAt,
                                       responsibility: ResponsibilityLine(kind: .question, itemID: q.id, projectID: context.projectID,
                                                                          assigneeID: q.assigneeID, assigneeName: q.assigneeName,
                                                                          runner: q.agentQuestionID != nil, onChanged: onHandOver),
                                       busy: busy, talkFocus: .question(q.id), draft: app.sentAnswers[q.id] ?? "", alarm: q.alarm == true) { onAnswer(q, $0) }
                }
                ThreadConversation(taskID: context.task.id, thread: .question(q.id), title: "chat.title.question").id(q.id)
            }
            ForEach(context.answeredQuestions + justAnswered) { q in
                if focused != q.id { answeredBlock(q) }
            }
            if let review = context.review, focused != review.id { reviewBlock(review) }
            if !context.builds.isEmpty { BuildStrip(builds: context.builds, total: context.builds.count) }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .environment(\.variantTaskID, context.task.id)
    }

    private func answeredBlock(_ q: Question) -> some View {
        focusTarget(q.id, "question") { answeredQuestion(q).padding(focused == q.id ? Space.s : 0) } // room for the outline
    }

    @ViewBuilder private func reviewBlock(_ review: Review) -> some View {
        focusTarget(review.id, "review") {
            if review.isPending, app.isSettled(review.id) {
                sentDecision(review)
            } else if review.isPending {
                ReviewDecisionView(summary: review.summary, requestedBy: review.requestedByLabel, requestedAt: review.createdAt,
                                   variants: review.variants,
                                   mayDecide: app.mayDecideReview(reviewerID: review.reviewerID, projectID: context.projectID),
                                   responsibility: ResponsibilityLine(kind: .review, itemID: review.id, projectID: context.projectID,
                                                                      assigneeID: review.reviewerID, assigneeName: review.assigneeName,
                                                                      runner: review.agentJobID != nil, onChanged: onHandOver),
                                   busy: busy, onDecision: onDecide, onChoose: onChoose)
            } else {
                reviewResult(review)
            }
        }
        ThreadConversation(taskID: context.task.id, thread: .review(review.id), title: "chat.title.review").id(review.id)
    }

    private func focusTarget<Content: View>(_ id: UUID, _ kind: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if focused == id, !taskTitle.isEmpty {
                Text("push.card.task \(taskTitle)").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                    .padding(.horizontal, Space.s).padding(.top, Space.xs)
            }
            content()
        }
            .overlay { if focused == id { RoundedRectangle(cornerRadius: Radius.m, style: .continuous).stroke(Color.brand, lineWidth: 2) } }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(focused == id ? "card.focus.\(kind)" : "card.\(kind).\(id.uuidString)")
            .id(Self.anchor(id))
            .reportsPushReadable(focused == id)
            .task(id: focused == id) { if focused == id { onFocusShown(id) } }
    }

    /// Answered question: what was asked and when, then the answer and when it came (like the PWA's answered card).
    private func answeredQuestion(_ q: Question) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Label { Text("agent.question.answered") } icon: { Image(systemName: "checkmark.bubble.fill").foregroundStyle(Color.tileGreen) }
                .font(.subheadline.weight(.semibold))
            if focused == q.id {
                Text("push.card.answered").font(.subheadline).foregroundStyle(Color.textSecondary)
            }
            FlowLayout(spacing: Space.s) {
                if let who = q.askerDisplay { Text(verbatim: who) }
                AuditTimeText(date: q.createdAt, label: "time.asked", identifier: "audit.asked")
                AuditTimeText(date: q.answeredAt, label: "time.answered", identifier: "audit.answered")
            }
            .font(.caption).foregroundStyle(Color.textSecondary)
            MarkdownText(q.prompt).font(.subheadline).lineLimit(6).fixedSize(horizontal: false, vertical: true)
            if let answer = q.answer ?? app.sentAnswers[q.id], !answer.isEmpty {
                Text(verbatim: answer).font(.subheadline.weight(.semibold))
                    .padding(.leading, Space.s)
                    .overlay(alignment: .leading) { Capsule().fill(Color.hairline).frame(width: Space.xxs) }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: "bolt.fill").foregroundStyle(LanePresentation.color("running")).accessibilityHidden(true)
            Text("agent.section.title").font(.sectionTitle)
            Spacer(minLength: Space.xs)
            if let who = context.workflow.claimedLabel {
                Text(verbatim: who).font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary).lineLimit(1)
            }
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.s) {
                Text(verbatim: "\(context.progress.percent) %").font(.subheadline.weight(.semibold)).monospacedDigit()
                CommandFormat.progressText(context.progress).font(.caption).foregroundStyle(Color.textSecondary)
            }
            ProgressView(value: Double(min(max(context.progress.percent, 0), 100)), total: 100).tint(.brand)
            if let note = latestNote {
                MarkdownText(note.note).font(.subheadline).lineLimit(6).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Space.s) {
                    if let who = note.actorLabel { Text(verbatim: who) }
                    AuditTimeText(date: note.createdAt, identifier: "audit.note")
                }
                .font(.caption).foregroundStyle(Color.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Decided or withdrawn review: outcome, who and when, the summary and the decision note.
    private func sentDecision(_ review: Review) -> some View {
        let accepted = app.sentDecisions[review.id] != .requestChanges
        return VStack(alignment: .leading, spacing: Space.xs) {
            Label { Text(accepted ? "agent.review.accepted" : "agent.review.changes") } icon: {
                Image(systemName: accepted ? "checkmark.seal.fill" : "arrow.uturn.backward.circle.fill")
                    .foregroundStyle(accepted ? Color.tileGreen : Color.textSecondary)
            }
            .font(.subheadline.weight(.semibold))
            MarkdownText(review.summary).font(.subheadline).lineLimit(8).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func reviewResult(_ review: Review) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Label {
                switch review.state {
                case "accepted": Text("agent.review.accepted")
                case "changes_requested": Text("agent.review.changes")
                default: Text("agent.review.withdrawn")
                }
            } icon: {
                Image(systemName: review.state == "accepted" ? "checkmark.seal.fill" : review.state == "changes_requested" ? "arrow.uturn.backward.circle.fill" : "xmark.circle")
                    .foregroundStyle(review.state == "accepted" ? Color.tileGreen : Color.textSecondary)
            }
            .font(.subheadline.weight(.semibold))
            HStack(spacing: Space.s) {
                if let who = review.requestedByLabel { Text(verbatim: who) }
                AuditTimeText(date: review.createdAt, label: "time.requested", identifier: "audit.requested")
                AuditTimeText(date: review.decidedAt, label: "time.decided", identifier: "audit.decided")
            }
            .font(.caption).foregroundStyle(Color.textSecondary)
            MarkdownText(review.summary).font(.subheadline).lineLimit(8).fixedSize(horizontal: false, vertical: true)
            if review.state == "accepted", let chosen = review.chosenVariant, let text = review.chosenText {
                Text(verbatim: text).font(.subheadline.weight(.semibold))
                ChosenVariantView(review: review, chosen: chosen)
            }
            if let note = review.decisionNote, !note.isEmpty {
                MarkdownText(note).font(.subheadline)
                    .padding(.leading, Space.s)
                    .overlay(alignment: .leading) { Capsule().fill(Color.hairline).frame(width: Space.xxs) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("agent.review.result")
    }
}

// MARK: Previews

#if DEBUG
private enum AgentPreviewData {
    static let json = """
    {"task":{"id":"7A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","projectID":"0C1B3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","title":"Startseite","description":"","status":"in_progress","version":3},
     "projectID":"0C1B3B8E-6B3B-4E64-9A43-2C0B8C5C2C11",
     "workflow":{"taskID":"7A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","kind":"task","isFeature":false,"claimedLabel":"claude-code@mac"},
     "progress":{"percent":40,"source":"agent","subtasksDone":0,"subtasksTotal":0,"criteriaDone":1,"criteriaTotal":2},
     "progressNotes":[{"id":"1A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","taskID":"7A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","actorType":"Integration","actorID":"2A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","actorLabel":"Claude","note":"**Farbpalette** steht, Typografie im Entwurf.","percent":40}],
     "criteria":[{"id":"3A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","taskID":"7A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","text":"Mobil zuerst","completed":true,"version":1},
                 {"id":"4A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","taskID":"7A0C3B8E-6B3B-4E64-9A43-2C0B8C5C2C11","text":"Kontrast `AA`","completed":false,"version":1}],
     "subtasks":[],"comments":[],"questions":[],"builds":[]}
    """
    static var context: TaskContext? {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try? d.decode(TaskContext.self, from: Data(json.utf8))
    }
}

private struct AgentCardPreview: View {
    var body: some View {
        ScrollView {
            VStack(spacing: Space.l) {
                if let c = AgentPreviewData.context { AgentContextCard(context: c, busy: false, onAnswer: { _, _ in }, onDecide: { _, _ in }) }
                MarkdownText("# Ziele\n**Fett**, `Code` und ein [Link](https://example.com)\n- Punkt eins\n- Punkt zwei").font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .pageMargins()
        }
        .background(Color.canvas)
        .environment(AppModel())
    }
}

#Preview("Agent card light") { AgentCardPreview().preferredColorScheme(.light) }
#Preview("Agent card dark") { AgentCardPreview().preferredColorScheme(.dark) }
#Preview("Agent card accessibility5") { AgentCardPreview().dynamicTypeSize(.accessibility5) }
#endif
