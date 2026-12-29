import SwiftUI
import TodoCore

/// Data of the start page ("Übersicht" of the web app, card 0D43EA32). Every widget has its own state: one that fails
/// says so and offers a retry, the others keep their numbers.
@Observable @MainActor
final class PhoneStartModel {
    private(set) var center: DashboardCenter?
    private(set) var centerFailed = false
    private(set) var activity: [ActivityItem]?
    private(set) var activityFailed = false
    private(set) var seats: DashboardSeats?
    private(set) var seatsFailed = false
    private(set) var layout = DashboardLayout.standard
    private(set) var saveFailed = false
    /// Questions and reviews of "Für dich", answered through the same model as that page.
    let needs = FeedModel()
    var editing = false
    var range = DashboardRange.month
    private var pendingSaves = 0
    private var saving: Task<Void, Never>?

    var numbers: DashboardNumbers? { center?.numbers }

    func open(needsOf app: AppModel) -> [FeedNeedsYou] {
        needs.state.needsYou.filter {
            ($0.kind == "question" || $0.kind == "review") && $0.concernsMe != false
                && !app.isSettled($0.questionID) && !app.isSettled($0.reviewID)
        }
    }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        needs.failureShownOnPage = true
        async let center: Void = loadCenter(client)
        async let activity: Void = loadActivity(client)
        async let seats: Void = loadSeats(client)
        async let layout: Void = loadLayout(client)
        async let needs: Void = needs.load(app)
        _ = await (center, activity, seats, layout, needs)
    }

    private func loadCenter(_ client: APIClient) async {
        do { center = try await client.dashboardCenter(); centerFailed = false }
        catch is CancellationError {}
        catch { centerFailed = true }
    }

    private func loadActivity(_ client: APIClient) async {
        do { activity = try await client.activityFeed(limit: 4).items; activityFailed = false }
        catch is CancellationError {}
        catch { activityFailed = true }
    }

    private func loadSeats(_ client: APIClient) async {
        do { seats = try await client.dashboardSeats(); seatsFailed = false }
        catch is CancellationError {}
        catch { seatsFailed = true }
    }

    private func loadLayout(_ client: APIClient) async {
        // Offline or an older server: the last known layout stays. A change made while the request ran wins.
        guard let loaded = try? await client.dashboardLayout(), pendingSaves == 0 else { return }
        layout = loaded
    }

    /// Shows the change at once and saves in order.
    func change(_ next: [WidgetPlacement], _ app: AppModel) {
        layout = next
        guard let client = app.client else { return }
        pendingSaves += 1
        let before = saving
        saving = Task {
            await before?.value
            do { try await client.saveDashboardLayout(next); saveFailed = false }
            catch is CancellationError {}
            catch { saveFailed = true }
            pendingSaves -= 1
        }
    }
}
