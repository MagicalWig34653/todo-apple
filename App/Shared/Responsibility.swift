import SwiftUI
import TodoCore

// Responsibility in the interface (card E9300901, backend ADR 0043), like the PWA's `assignees.svelte.ts` and
// `Responsibility.svelte`. The server checks every right; this only offers what will work.

/// Own role and assignable people per project. The list needs `edit`; readers only know the names the server sends along.
@MainActor @Observable
final class AssigneeDirectory {
    private var lists: [UUID: [Assignee]] = [:]
    private var roles: [UUID: ShareRole] = [:]
    private var answered: Set<UUID> = []
    private var failed: Set<UUID> = []
    /// False once the server proved to know nothing about responsibility: then there is nothing to show or choose.
    private(set) var supported = true
    @ObservationIgnored private var asked: [UUID: Date] = [:]
    /// Rights and members change rarely.
    private static let maxAge: TimeInterval = 60

    enum PeopleState { case loading, failed, ready }
    /// Whether `people` is the server's answer yet. Without the right to assign it is `ready` and simply empty.
    func peopleState(_ projectID: UUID) -> PeopleState {
        !supported || answered.contains(projectID) ? .ready : failed.contains(projectID) ? .failed : .loading
    }
    func people(_ projectID: UUID?) -> [Assignee] { projectID.flatMap { lists[$0] } ?? [] }
    func role(_ projectID: UUID?) -> ShareRole? { projectID.flatMap { roles[$0] } }
    func mayAssign(_ projectID: UUID?) -> Bool { supported && (role(projectID).map { $0 >= .edit } ?? false) }
    func markUnsupported() { supported = false }

    func load(_ projectID: UUID?, _ app: AppModel, force: Bool = false) async {
        guard let projectID, let client = app.client else { return }
        if !force, let at = asked[projectID], Date().timeIntervalSince(at) < Self.maxAge { return }
        asked[projectID] = Date()
        failed.remove(projectID)
        do {
            let role = try await client.visibility(projectID: projectID).role
            if roles[projectID] != role { roles[projectID] = role }
            guard let role, role >= .edit else { lists[projectID] = nil; answered.insert(projectID); return }
            do {
                let list = try await client.assignees(projectID: projectID)
                if lists[projectID] != list { lists[projectID] = list }
                answered.insert(projectID)
            } catch APIError.notFound {
                // Also "project invisible": only a missing `/for-me` as well proves an older server.
                do { _ = try await client.forMe(); failed.insert(projectID) } catch APIError.notFound { supported = false }
            }
        } catch {
            // Offline or cancelled: the next appearance asks again.
            asked[projectID] = nil
            if !(error is CancellationError) { failed.insert(projectID) }
        }
    }

    /// Name of a responsible person, or "eine andere Person" for somebody this account cannot name.
    func label(_ id: UUID, serverName: String?, projectID: UUID?, me: User?) -> String {
        AssignmentRules.name(of: id, serverName: serverName, people: people(projectID), me: me.map { ($0.id, $0.displayName) })
            ?? String(localized: "assign.otherPerson")
    }
}

extension AppModel {
    /// Whether this account may decide the review: a named one only its person or the project management.
    func mayDecideReview(reviewerID: UUID?, projectID: UUID?) -> Bool {
        AssignmentRules.mayDecideReview(reviewerID: reviewerID, me: user?.id, role: directory.role(projectID))
    }

    /// "Weitergeben" of a question or review; nil removes the person. A refusal shows a notice.
    func handOver(_ kind: AssignmentKind, id: UUID, to assignee: UUID?, named: String? = nil) async {
        guard let client else { return }
        handedOver[id] = .some(assignee)
        do {
            switch kind {
            case .question: _ = try await client.setQuestionAssignee(id, to: assignee)
            case .review: _ = try await client.setReviewAssignee(id, to: assignee)
            case .task: apply(try await client.setTaskAssignee(id, to: assignee))
            }
            Haptics.success()
        } catch {
            handedOver[id] = nil
            await refuse(error, entry: named ?? String(localized: "assign.field"))
        }
        await refreshCommandSummary()
    }
}

/// One line of a question or review: "Für <Name>" (or "Entscheidet: <Name>" when somebody else has to decide a named
/// review) and "Weitergeben" with the assignable people. Nothing to show and nothing to do: no line.
struct ResponsibilityLine: View {
    @Environment(AppModel.self) private var app
    let kind: AssignmentKind
    let itemID: UUID
    let projectID: UUID?
    /// The person stored on the question or review (`reviewerID` of a review).
    let assigneeID: UUID?
    var assigneeName: String?
    /// Belongs to a runner job: cannot be handed over.
    var runner = false
    /// Named in the notice when the server refuses the handover.
    var entry: String?
    let onChanged: () async -> Void
    @Environment(\.pwaLook) private var pwa
    @Environment(\.dynamicTypeSize) private var typeSize

    private var handoverColor: Color {
#if os(iOS)
        if pwa { return PWA.handover }
#endif
        return Color.brandText
    }

    /// iPhone page only: moves the line up so that the visible gaps above and below it are equal (card 8D1C2B07). These are
    /// measures of the font and of the tap target around the words, checked by `test1cHandoverHasTheSameGapAboveAndBelow`.
    private var raise: CGFloat {
        guard pwa else { return 0 }
        if typeSize.isAccessibilitySize { return 15 }
        return kind == .question ? 2.3 : -1.9
    }

    var body: some View {
        let directory = app.directory
        let allowed = directory.supported && AssignmentRules.mayHandOver(
            kind, reviewerID: assigneeID, me: app.user?.id, role: directory.role(projectID), runner: runner)
        // What was just chosen stands until the server has answered.
        let shown = app.handedOver[itemID] ?? assigneeID
        let others = kind == .review && !app.mayDecideReview(reviewerID: shown, projectID: projectID)
        let name = shown.map { directory.label($0, serverName: shown == assigneeID ? assigneeName : nil, projectID: projectID, me: app.user) }
        FlowLayout(spacing: Space.s) {
            if directory.supported, let name {
                Group { if others { Text("assign.decides \(name)").fontWeight(.semibold) } else { Text("assign.for \(name)").foregroundStyle(Color.textSecondary) } }
                    // The same height as "Weitergeben" (it grows with the text size), so both words stay on one line.
                    .tapTarget()
                    .accessibilityIdentifier("assign.line.\(itemID.uuidString)")
            }
            if allowed {
                Menu {
                    if shown != nil { Button("assign.nobody") { handOver(nil) } }
                    ForEach(directory.people(projectID).candidates(for: kind).filter { $0.userID != shown }) { person in
                        Button { handOver(person.userID) } label: { Text(verbatim: person.displayName) }
                    }
                } label: {
                    Text(pwa ? "pwa.handover" : "assign.handover").fontWeight(.semibold).foregroundStyle(handoverColor).tapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("assign.handover.\(itemID.uuidString)")
            }
        }
        .font(.footnote)
        .padding(.top, -raise).padding(.bottom, raise)
        .task(id: projectID) { await directory.load(projectID, app) }
    }

    private func handOver(_ person: UUID?) {
        Task {
            await app.handOver(kind, id: itemID, to: person, named: entry)
            // Also after a refusal: show the real state.
            await onChanged()
            if app.handedOver[itemID] == .some(person) { app.handedOver[itemID] = nil }
        }
    }
}

/// Equal visible gaps around the line between the text of a question or review and its answer controls (card
/// 8D1C2B07): the text above reaches down to its baseline only after the room for descenders, so that much is added below.
struct BetweenTextAndControls: ViewModifier {
    /// A font measure, not a layout spacing: what the caption font keeps below its baseline.
    #if os(iOS)
    @ScaledMetric(relativeTo: .caption) private var descender: CGFloat = 3
    #else
    private let descender: CGFloat = 2
    #endif

    func body(content: Content) -> some View { content.padding(.bottom, descender) }
}
