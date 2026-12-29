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
                    HStack(spacing: Space.s) {
                        Label("share.queue.banner \(model.shareItems.count)", systemImage: "tray.and.arrow.up")
                        Image(systemName: "chevron.forward").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                    }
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
                        status(item).font(.footnote).foregroundStyle(Color.textSecondary)
                        VStack(alignment: .leading, spacing: 0) {
                            if item.userID == nil {
                                Button("share.queue.send") { Task { await model.sendShared(item) } }.frame(minHeight: TapTarget.minimum)
                            } else if item.problem == .refused {
                                Menu("share.queue.toProject") {
                                    ForEach(projects) { choice in
                                        Button { Task { await model.moveShared(item, to: choice.id) } } label: { Text(verbatim: choice.name) }
                                    }
                                }
                                .frame(minHeight: TapTarget.minimum)
                            } else if item.problem == .fileRefused {
                                Button("share.file.retry") { Task { await model.sendShared(item) } }.frame(minHeight: TapTarget.minimum)
                            }
                            if item.problem == .fileRefused {
                                // The task is on the server; only the refused copy goes away.
                                Button("share.file.skip") { model.discardShared(item) }.frame(minHeight: TapTarget.minimum)
                            } else {
                                Button("share.queue.discard", role: .destructive) { discarding = item }.frame(minHeight: TapTarget.minimum)
                            }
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

    private var projects: [Project] { model.projects.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }

    private func status(_ item: SharedItem) -> Text {
        if item.userID == nil { return Text("share.queue.unassigned") }
        switch item.problem {
        case .refused: return Text("share.queue.refused")
        case .fileRefused: return Text("share.done.fileMissing \(item.files.map(\.name).formatted(.list(type: .and)))")
        case nil: return Text("share.queue.waiting")
        }
    }
}
