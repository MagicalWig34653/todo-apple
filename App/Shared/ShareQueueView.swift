import SwiftUI
import TodoCore

/// A quiet line above the app while something from the share menu is not on the server yet; nothing otherwise.
struct ShareQueueBanner: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var showing = false

    func body(content: Content) -> some View {
        // A stack, not a safe area inset: an inset on the tab view does not push the navigation bars down.
        VStack(spacing: 0) {
            if !model.shareItems.isEmpty {
                Button { showing = true } label: {
                    Label("share.queue.banner \(model.shareItems.count)", systemImage: "tray.and.arrow.up")
                        .font(.footnote.weight(.medium)).foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, minHeight: TapTarget.minimum)
                        .background(Color.canvasRaised)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("shareQueueBanner")
            }
            content
        }
            .sheet(isPresented: $showing) { ShareQueueSheet() }
    }
}

private struct ShareQueueSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var discarding: SharedItem?

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.shareItems) { item in
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(verbatim: item.title).font(.body.weight(.semibold))
                        Text(status(item)).font(.footnote).foregroundStyle(Color.textSecondary)
                        HStack(spacing: Space.l) {
                            if item.userID == nil {
                                Button("share.queue.send") { Task { await model.sendShared(item) } }
                            } else if item.problem == .refused {
                                Button("share.queue.toInbox") { Task { await model.sendShared(item) } }
                            }
                            Button("share.queue.discard", role: .destructive) { discarding = item }
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .navigationTitle(Text("share.queue.title"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("share.close") { dismiss() } } }
            .confirmationDialog("share.queue.discardQuestion", isPresented: Binding(get: { discarding != nil }, set: { if !$0 { discarding = nil } }), titleVisibility: .visible) {
                Button("share.queue.discard", role: .destructive) { if let discarding { model.discardShared(discarding) } }
                Button("cancel", role: .cancel) {}
            }
        }
        .onChange(of: model.shareItems.isEmpty) { _, empty in if empty { dismiss() } }
    }

    private func status(_ item: SharedItem) -> LocalizedStringKey {
        if item.userID == nil { return "share.queue.unassigned" }
        switch item.problem {
        case .refused: return "share.queue.refused"
        case .fileRefused: return "share.queue.fileRefused"
        case nil: return "share.queue.waiting"
        }
    }
}
