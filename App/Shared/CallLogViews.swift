import SwiftUI
import TodoCore
#if os(iOS)
import Intents
import UIKit
#endif

// MARK: Model

/// Calls from the brain (GET /v1/calls, card 20B90D05): the card on top of the brain thread after a call that could not
/// become a conversation, and the list behind "Anrufe". Shown on the iPhone only, where calls ring.
@MainActor @Observable
final class CallLog {
    enum Load: Equatable { case idle, loading, loaded, failed, unavailable }
    /// Why the card is shown: an answered call without a conversation, or a callback from the recents or Siri.
    enum Notice: Equatable { case incoming(UUID), callback }

    var calls: [CallRecord] = []
    var load: Load = .idle
    var notice: Notice?
    var showList = false

    /// The call the card shows: the one that rang, or the latest one for a callback.
    var focused: CallRecord? {
        switch notice {
        case .incoming(let id): CallRecord.focused(calls, id: id)
        case .callback: CallRecord.focused(calls, id: nil)
        case nil: nil
        }
    }

    /// From `CallKitEffect.showCall`: `callID` nil is a callback.
    func show(callID: UUID?, app: AppModel) {
        notice = callID.map(Notice.incoming) ?? .callback
        Task {
            // A call can launch the app: wait for the restored session (at most 5 s) before asking the server.
            for _ in 0..<50 where app.client == nil { try? await Task.sleep(for: .milliseconds(100)) }
            await refresh(app)
        }
    }

    func refresh(_ app: AppModel) async {
        guard let client = app.client else { return }
        if calls.isEmpty || load != .loaded { load = .loading }
        do {
            var list = try await client.listCalls(limit: 30)
            // The call that rang may be older than the list's window: fetch it on its own.
            if case .incoming(let id) = notice, !list.contains(where: { $0.id == id }), let call = try? await client.call(id) {
                list.insert(call, at: 0)
            }
            calls = list
            load = .loaded
        } catch APIError.notFound {
            load = .unavailable
        } catch {
            load = .failed
        }
    }

    func dismiss() { notice = nil }

    func reset() { calls = []; load = .idle; notice = nil; showList = false }
}

#if os(iOS)
// MARK: Card on top of the brain thread

/// After answering a call (or calling back) without a conversation: who called, why, and what happens now.
struct CallNoticeCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    let log: CallLog

    private var isCallback: Bool { log.notice == .callback }
    /// At accessibility sizes the card stays short (title, the start of the reason, a short hint, one button) so the
    /// thread stays usable; "Ganzen Grund lesen" opens the list with the whole reason.
    private var compact: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .center, spacing: Space.s) {
                if !typeSize.isAccessibilitySize {
                    IconTile(symbol: isCallback ? "phone.arrow.up.right" : "phone.arrow.down.left", tint: .tileGreen, size: 24)
                }
                Text(isCallback ? LocalizedStringKey("call.notice.callbackTitle") : LocalizedStringKey("call.notice.title"))
                    .font(.sectionTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Space.s)
                Button { log.dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(Color.textSecondary)
                }
                .buttonStyle(.plain).tapTarget()
                .accessibilityLabel("call.notice.close")
                .accessibilityIdentifier("call.notice.close")
            }
            reason
            if compact {
                Text(isCallback ? LocalizedStringKey("call.notice.callbackShortHint") : LocalizedStringKey("call.notice.shortHint"))
                    .font(.subheadline)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("call.notice.shortHint")
                Button { log.showList = true } label: {
                    Text("call.notice.more").fixedSize(horizontal: false, vertical: true)
                }
                    .callButton()
                    .accessibilityIdentifier("call.notice.more")
            } else {
                CallNoticeHint(isCallback: isCallback)
                Button("calls.all") { log.showList = true }
                    .callButton()
                    .accessibilityIdentifier("call.notice.all")
            }
        }
        .padding(Space.m)
        // The short card grows up to the second accessibility size and wraps there, so title and button stay whole;
        // the list behind "Ganzen Grund lesen" shows everything at the full size.
        .dynamicTypeSize(compact ? ...DynamicTypeSize.accessibility2 : ...DynamicTypeSize.accessibility5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: Radius.l)
        .pageMargins().padding(.top, Space.s)
        .readableWidth()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("call.notice")
    }

    @ViewBuilder private var reason: some View {
        if let call = log.focused {
            VStack(alignment: .leading, spacing: Space.xxs) {
                let time = CallTime.text(call.startedAt)
                let header: LocalizedStringKey = isCallback ? "call.notice.last \(time)" : "call.notice.reason \(time)"
                Text(header)
                    .font(.rowMeta).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                CallReasonText(reason: call.reason, lineLimit: compact ? 2 : nil)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("call.notice.reason")
        } else {
            switch log.load {
            case .idle, .loading:
                HStack(spacing: Space.s) { ProgressView(); Text("call.notice.loading").foregroundStyle(Color.textSecondary) }
            case .failed:
                HStack(spacing: Space.s) {
                    Text("call.notice.failed").foregroundStyle(Color.dueOverdue)
                    Button("calls.retry") { Task { await log.refresh(app) } }.accessibilityIdentifier("call.notice.retry")
                }
            case .unavailable:
                Text("calls.unavailable.title").foregroundStyle(Color.textSecondary)
            case .loaded:
                // Callback without any call yet, or the ringing call is gone: the hint below says what to do.
                if !isCallback { Text("call.notice.missing").foregroundStyle(Color.textSecondary) }
            }
        }
    }
}

// MARK: List of calls

/// Every call from the brain with its state and reason, plus how to call back with Siri.
struct CallLogSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let log: CallLog

    var body: some View {
        NavigationStack {
            List {
                if let notice = log.notice {
                    Section { CallNoticeHint(isCallback: notice == .callback).accessibilityIdentifier("calls.notice.hint") }
                }
                Section("calls.section.siri") { SiriCallHint() }
                Section("calls.section.recent") { content }
            }
            .navigationTitle("calls.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } } }
            .refreshable { await log.refresh(app) }
            .task { await log.refresh(app) }
        }
    }

    @ViewBuilder private var content: some View {
        switch log.load {
        case .idle, .loading where log.calls.isEmpty:
            SkeletonRows(count: 3).listRowInsets(EdgeInsets()).accessibilityIdentifier("calls.loading")
        case .failed where log.calls.isEmpty:
            VStack(spacing: Space.s) {
                EmptyState(symbol: "wifi.exclamationmark", title: "calls.failed.title", message: "calls.failed.message", tint: .dueOverdue)
                Button("calls.retry") { Task { await log.refresh(app) } }.callButton().accessibilityIdentifier("calls.retry")
            }
        case .unavailable:
            EmptyState(symbol: "phone.badge.waveform", title: "calls.unavailable.title", message: "calls.unavailable.message", tint: .tileGray)
        default:
            if log.calls.isEmpty {
                EmptyState(symbol: "phone", title: "calls.empty.title", message: "calls.empty.message", tint: .tileGreen)
                    .accessibilityIdentifier("calls.empty")
            } else {
                ForEach(log.calls) { CallRow(call: $0) }
            }
        }
    }
}

struct CallRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let call: CallRecord

    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            IconTile(symbol: style.symbol, tint: style.tint)
            VStack(alignment: .leading, spacing: Space.xs) {
                // At accessibility sizes the time goes under the state instead of squeezing it.
                let header = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xxs)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                header {
                    Text(style.title).font(.rowTitle)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: Space.s) }
                    Text(CallTime.text(call.startedAt)).font(.rowMeta).foregroundStyle(Color.textSecondary)
                }
                CallReasonText(reason: call.reason)
                if call.logState == .notReached {
                    Text("calls.state.notReached.hint").font(.rowMeta).foregroundStyle(Color.textSecondary)
                } else if call.logState == .missed {
                    // The server says missed for both: nobody answered, or answered while the app cannot talk yet.
                    Text("calls.state.missed.hint").font(.rowMeta).foregroundStyle(Color.textSecondary)
                }
            }
        }
        .padding(.vertical, Space.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calls.row")
    }

    private var style: (symbol: String, tint: Color, title: LocalizedStringKey) {
        switch call.logState {
        case .ringing: ("phone.badge.waveform", .tileBlue, "calls.state.ringing")
        case .talked: ("phone.fill", .tileGreen, "calls.state.answered")
        case .declined: ("phone.down.fill", .tileOrange, "calls.state.declined")
        case .missed: ("phone.arrow.down.left", .tileTeal, "calls.state.missed")
        case .notReached: ("iphone.slash", .tileGray, "calls.state.notReached")
        }
    }
}

/// "Brain mit Todolino anrufen" (Lino's wording) and, if needed, the button that lets Siri do it.
struct SiriCallHint: View {
    @State private var status = SiriAccess.status

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("calls.siri.phrase").fixedSize(horizontal: false, vertical: true)
            switch status {
            case .notDetermined:
                Button("calls.siri.allow") { SiriAccess.request { status = $0 } }
                .callButton()
                .accessibilityIdentifier("calls.siri.allow")
            case .denied, .restricted:
                Text("calls.siri.denied").font(.subheadline).foregroundStyle(Color.textSecondary)
                // Opens the app's page in Settings, where the Siri switch lives too.
                Button("calls.siri.settings") { PlatformSettings.openMicrophoneSettings() }
                    .callButton()
                    .accessibilityIdentifier("calls.siri.settings")
            case .authorized:
                Text("calls.siri.ready").font(.subheadline).foregroundStyle(Color.textSecondary)
            @unknown default:
                EmptyView()
            }
        }
        .padding(.vertical, Space.xs)
    }
}

/// The server's reason as written (never localized or read as Markdown), or that the brain gave none; with a line limit
/// it ends in "…".
struct CallReasonText: View {
    let reason: String?
    var lineLimit: Int?
    var body: some View {
        Group {
            if let reason, !reason.isEmpty { Text(verbatim: reason) } else { Text("calls.noReason").foregroundStyle(Color.textSecondary) }
        }
        .font(.body)
        .lineLimit(lineLimit)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Calling the brain does not work yet, a voice message does: what to do instead, without promising an answer.
struct CallNoticeHint: View {
    let isCallback: Bool
    var body: some View {
        Text(isCallback ? LocalizedStringKey("call.notice.callbackHint") : LocalizedStringKey("call.notice.hint"))
            .font(.subheadline)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// The call views' buttons: solid brand with `onBrand` text (at least 4.5:1 light and dark; the tinted
    /// `.bordered` style measured 3.2 to 4.3:1).
    func callButton() -> some View {
        buttonStyle(.borderedProminent).tint(Color.brand).foregroundStyle(Color.onBrand)
    }
}

/// `INPreferences` throws without the Siri entitlement, which only unsigned simulator builds lack (UI tests build with
/// `CODE_SIGNING_ALLOWED=NO`); those see Siri as restricted. Debug: `TODO_DEBUG_SIRI_STATUS` (notDetermined, denied,
/// authorized) sets the state without asking the system, and "Siri erlauben" then grants it.
enum SiriAccess {
    static var status: INSiriAuthorizationStatus {
        #if DEBUG
        if let stub = stub { return stub }
        #endif
        return entitled ? INPreferences.siriAuthorizationStatus() : .restricted
    }

    @MainActor static func request(_ done: @escaping @MainActor (INSiriAuthorizationStatus) -> Void) {
        #if DEBUG
        if stub != nil { done(.authorized); return }
        #endif
        guard entitled else { done(.restricted); return }
        INPreferences.requestSiriAuthorization { granted in Task { @MainActor in done(granted) } }
    }

    private static var entitled: Bool {
        #if targetEnvironment(simulator)
        FileManager.default.fileExists(atPath: Bundle.main.bundleURL.appending(path: "_CodeSignature").path)
        #else
        true
        #endif
    }

    #if DEBUG
    private static var stub: INSiriAuthorizationStatus? {
        switch ProcessInfo.processInfo.environment["TODO_DEBUG_SIRI_STATUS"] {
        case "notDetermined": .notDetermined
        case "denied": .denied
        case "authorized": .authorized
        default: nil
        }
    }
    #endif
}

enum CallTime {
    /// "Heute, 07:12", "Gestern, 21:40" or "3. Dez., 07:12".
    static func text(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return String(localized: "calls.time.today \(time)") }
        if Calendar.current.isDateInYesterday(date) { return String(localized: "calls.time.yesterday \(time)") }
        return date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }
}
#endif
