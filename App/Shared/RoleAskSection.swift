import SwiftUI
import TodoCore

// MARK: Role requests on "Für dich" (card 7BB1167B, like `RoleAskCard.svelte` of the web app)

/// Open requests for a higher role in projects this account manages (`GET /v1/me/role-requests`), decided in place.
/// A decided one stays with its outcome until the view is pulled to refresh. A server without requests shows nothing.
@MainActor @Observable
final class RoleAskModel {
    private(set) var rows: [RoleAsk] = []
    /// Outcome line per decided row.
    private(set) var results: [String: String] = [:]
    private(set) var busy: Set<String> = []
    /// The row a tapped notification is about.
    var highlighted: String?
    @ObservationIgnored private var sequence = 0
    @ObservationIgnored private var latest: Task<Bool, Never>?

    var pending: [RoleAsk] { rows.filter { results[$0.id] == nil } }

    func seed(_ app: AppModel) {
        if rows.isEmpty { rows = app.coldStart.roleAsks.filter { !app.isSettled($0.requestID) } }
    }

    /// False if the list could not be fetched; what is shown then stays. A load overtaken by a newer one (pull to
    /// refresh, live update) answers with the newer result, so a tapped notification is not lost to a parallel reload.
    @discardableResult
    func load(_ app: AppModel, clearResults: Bool = false) async -> Bool {
        guard let client = app.client else { return false }
        LiveHub.shared.subscribe(self) { [weak self] in
            if let self, self.busy.isEmpty { await self.load(app) }
        }
        if rows.isEmpty, let old = try? await app.rememberedClient?.roleAsks(), rows.isEmpty { rows = old.filter { !app.isSettled($0.requestID) } }
        sequence += 1
        let mine = sequence
        let task = Task { await fetch(app, client, mine, clearResults: clearResults) }
        latest = task
        return await task.value
    }

    private func fetch(_ app: AppModel, _ client: APIClient, _ mine: Int, clearResults: Bool) async -> Bool {
        do {
            let fresh = try await client.roleAsks()
            guard mine == sequence else { return await latest?.value ?? false }
            if clearResults { results = [:] }
            // The same person asking again (for more) is a new request, not the decided one.
            for ask in fresh { results[ask.id] = nil }
            rows = fresh + rows.filter { old in results[old.id] != nil && !fresh.contains { $0.id == old.id } }
            return true
        } catch APIError.notFound {
            if mine == sequence { rows = []; results = [:] }
        } catch APIError.unauthorized {
            await app.handle(APIError.unauthorized(reason: nil))
        } catch {}
        return false
    }

    func decide(_ ask: RoleAsk, grant: Bool, _ app: AppModel) async {
        guard let client = app.client, !busy.contains(ask.id) else { return }
        busy.insert(ask.id)
        defer { busy.remove(ask.id) }
        do {
            if grant { _ = try await client.setGrant(projectID: ask.projectID, principalType: .person, principalID: ask.userID, role: ask.role) }
            else { try await client.declineRoleAsk(projectID: ask.projectID, userID: ask.userID) }
            Haptics.success()
            if let request = ask.requestID { app.settle(request) }
            results[ask.id] = grant ? String(localized: "roleAsk.granted \(ask.userName) \(ask.role.title)") : String(localized: "roleAsk.declined")
            if highlighted == ask.id { highlighted = nil }
        } catch { await app.handle(error) }
        await app.refreshCommandSummary()
    }
}

extension ShareRole {
    /// Name of the role as the sharing sheet writes it.
    var title: String {
        // A plain `String` first: interpolating into `LocalizationValue` would look up the format key "role.%@".
        let key = "role." + rawValue
        return String(localized: String.LocalizationValue(key))
    }
}

struct RoleAskSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: RoleAskModel

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(model.rows) { ask in card(ask).id(ask.id) }
        }
    }

    private func card(_ ask: RoleAsk) -> some View {
        let role = ask.role.title
        let busy = model.busy.contains(ask.id)
        return VStack(alignment: .leading, spacing: Space.s) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("roleAsk.kind").font(.caption.weight(.semibold)).foregroundStyle(Color.brandText)
                Text("roleAsk.title \(ask.userName) \(role)").font(.subheadline.weight(.semibold))
                Text("roleAsk.in \(ask.projectName)").font(.caption).foregroundStyle(Color.textSecondary)
            }
            if let result = model.results[ask.id] {
                Label { Text(verbatim: result) } icon: { Image(systemName: "checkmark.circle") }
                    .font(.subheadline).foregroundStyle(Color.textSecondary)
            } else {
                AdaptiveStack(spacing: Space.s) {
                    Button { decide(ask, true) } label: { Text("roleAsk.grant \(role)").frame(maxWidth: fullWidth).tapTarget() }
                        .callButton()
                        .accessibilityLabel(Text("roleAsk.grantNamed \(role) \(ask.userName)"))
                    Button { decide(ask, false) } label: { Text("roleAsk.decline").foregroundStyle(Color.primary).frame(maxWidth: fullWidth).tapTarget() }
                        // Tinted text on the tinted fill is below 4.5:1.
                        .buttonStyle(.bordered).tint(.secondary)
                        .accessibilityLabel(Text("roleAsk.declineNamed \(ask.userName) \(ask.projectName)"))
                }
                // A capsule around several lines of large text turns into an oval that crowds the words.
                .buttonBorderShape(typeSize.isAccessibilitySize ? .roundedRectangle(radius: Radius.l) : .automatic)
                .disabled(busy)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay(alignment: .topTrailing) { if busy { ProgressView().controlSize(.small).padding(Space.s) } }
        .overlay {
            if model.highlighted == ask.id {
                RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Color.brand, lineWidth: 2).allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(model.highlighted == ask.id ? "card.focus.roleAsk" : "roleAsk.card")
    }

    private var fullWidth: CGFloat? { typeSize.isAccessibilitySize ? .infinity : nil }

    private func decide(_ ask: RoleAsk, _ grant: Bool) {
        Task { await model.decide(ask, grant: grant, app) }
    }
}
