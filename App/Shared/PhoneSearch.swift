#if os(iOS)
import SwiftUI
import TodoCore

/// The iPhone page "Suche" (`SearchView.svelte`, card 90421CDE): words and filters, hits, saved filters and labels.
struct PhoneSearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta

    @State private var words = ""
    @State private var projectID: UUID?
    @State private var labelID: UUID?
    @State private var status = ""
    /// The saved filter the current hits come from; typing a new search drops it.
    @State private var active: SavedFilter?
    @State private var hits: [SearchHit] = []
    /// Cards whose short id was typed (the server search does not know ids).
    @State private var idHits: [TodoTask] = []
    @State private var next: String?
    @State private var searched = false
    @State private var searching = false
    @State private var failed = false
    @State private var request = 0

    @State private var filters: [SavedFilter]?
    @State private var filtersFailed = false
    @State private var filterName = ""
    @State private var renaming: UUID?
    @State private var renameDraft = ""
    @State private var deletingFilter: UUID?

    @State private var newLabel = ""
    @State private var deletingLabel: UUID?
    @State private var renamingLabel: TaskLabel?

    private var query: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasCriteria: Bool { !query.isEmpty || projectID != nil || labelID != nil || !status.isEmpty }
    private var narrowed: Bool { projectID != nil || labelID != nil || !status.isEmpty || active != nil }
    private var criteria: SavedFilterCriteria {
        var c = active?.criteria ?? SavedFilterCriteria()
        c.q = query.isEmpty ? nil : query; c.projectID = projectID; c.labelID = labelID; c.status = status.isEmpty ? nil : status
        return c
    }

    var body: some View {
        PhonePageList {
            VStack(alignment: .leading, spacing: 14) {
                PhonePageHead(title: "view.search")
                form
                if let active { Text("pwa.search.activeFilter \(active.name)").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted) }
            }
            .phoneRow(top: 10, bottom: 10)

            results

            if hasCriteria && active == nil { saveRow.phoneRow(top: 10) }
            filterPanel.phoneRow(top: 10, bottom: 10)
            labelPanel.phoneRow(bottom: 24)
        }
        .task { await loadFilters() }
        .refreshable { await loadFilters(); await model.reload(); if searched { await run() } }
        .scrollDismissesKeyboard(.interactively)
        .sheet(item: $renamingLabel) { LabelRenameSheet(label: $0) }
        .quickAdd()
    }

    // MARK: Form

    private var form: some View {
        VStack(spacing: 8) {
            DynamicStack {
                PhoneInput(placeholder: "pwa.search.placeholder", text: $words, identifier: "search.field") { submit() }
                Button { submit() } label: {
                    Label("pwa.search.submit", systemImage: "magnifyingglass")
                }
                .buttonStyle(PWAKey(primary: true, height: 44, radius: 12, fill: false))
                .accessibilityIdentifier("search.submit")
            }
            DynamicStack {
                PhoneSelect(title: "pwa.search.project", value: $projectID,
                            options: [(UUID?.none, String(localized: "pwa.search.anyProject"))] + model.projects.map { (Optional($0.id), $0.name) },
                            identifier: "search.project")
                PhoneSelect(title: "pwa.search.label", value: $labelID,
                            options: [(UUID?.none, String(localized: "pwa.search.anyLabel"))] + meta.allLabels.map { (Optional($0.id), $0.name) },
                            identifier: "search.label")
            }
            PhoneSelect(title: "pwa.search.status", value: $status, options: [
                ("", String(localized: "pwa.search.anyStatus")), ("open", String(localized: "pwa.status.open")),
                ("in_progress", String(localized: "pwa.status.inProgress")), ("in_review", String(localized: "pwa.status.inReview")),
                ("done", String(localized: "pwa.status.done")),
            ], identifier: "search.status")
        }
        .onChange(of: words) { _, new in if new.isEmpty && !narrowed { clearHits() } }
    }

    // MARK: Hits

    @ViewBuilder private var results: some View {
        if searching {
            PhoneSkeleton().phoneRow()
        }
        if failed {
            PhoneLoadFailed { await run() }.phoneRow()
        }
        ForEach(idHits) { task in
            hitRow(kind: "pwa.search.hit.task", title: task.title, project: model.projects.first { $0.id == task.projectID }?.name) { model.path = [task] }
        }
        if searched && !searching && hits.isEmpty && idHits.isEmpty {
            PhoneEmpty(symbol: "magnifyingglass", title: "pwa.search.noResults", hint: narrowed ? "pwa.search.narrowed" : "pwa.search.tryOther") {
                if narrowed {
                    Button("pwa.search.reset") { reset() }.buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                }
            }
            .phoneRow()
            .accessibilityIdentifier("search.empty")
        }
        ForEach(hits) { hit in
            if let task = hit.task {
                hitRow(kind: "pwa.search.hit.task", title: task.title, project: hit.project.name) { model.path = [task] }
            } else {
                hitRow(kind: "pwa.search.hit.project", title: hit.project.name, project: nil) { model.selectedProjectID = hit.project.id }
            }
        }
        if next != nil {
            Button("pwa.search.more") { Task { await run(more: true) } }
                .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                .phoneRow()
        }
    }

    private func hitRow(kind: LocalizedStringKey, title: String, project: String?, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            DynamicStack(spacing: 8) {
                Text(kind).font(PWA.mono(12)).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(PWA.well.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(verbatim: title).font(PWA.font(14, .medium, relativeTo: .subheadline)).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let project { Text(verbatim: project).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted) }
            }
            .padding(12).frame(minHeight: 48).pwaModule(radius: 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .phoneRow()
        .accessibilityIdentifier("search.hit")
    }

    // MARK: Saved filters

    private var saveRow: some View {
        DynamicStack {
            PhoneInput(placeholder: "pwa.search.filterName", text: $filterName, identifier: "search.filterName") { saveFilter() }
            Button("pwa.search.saveFilter") { saveFilter() }
                .buttonStyle(PWAKey(height: 44, radius: 12, fill: false))
                .accessibilityIdentifier("search.saveFilter")
        }
    }

    private var filterPanel: some View {
        panel("pwa.search.filters") {
            if filtersFailed {
                PhoneLoadFailed { await loadFilters() }
            } else if let filters {
                if filters.isEmpty { Text("pwa.search.filters.empty").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted) }
                ForEach(filters) { filterRow($0) }
            } else {
                PhoneSkeleton()
            }
        }
    }

    private func filterRow(_ f: SavedFilter) -> some View {
        FlowLayout(spacing: 6) {
            if renaming == f.id {
                PhoneInput(placeholder: "pwa.search.filterName", text: $renameDraft, identifier: "search.renameField") { rename(f) }
                    .frame(width: 220)
                smallKey("save") { rename(f) }
                smallKey("cancel") { renaming = nil }
            } else if deletingFilter == f.id {
                Text("pwa.search.deleteFilterConfirm \(f.name)").font(PWA.font(14, relativeTo: .subheadline)).padding(.horizontal, 10)
                smallKey("task.delete", destructive: true) { delete(f) }
                smallKey("cancel") { deletingFilter = nil }
            } else {
                Button { apply(f) } label: { Text(verbatim: f.name).font(PWA.font(14, .semibold, relativeTo: .subheadline)).padding(.horizontal, 10).frame(minHeight: 44) }
                    .buttonStyle(.plain).accessibilityIdentifier("search.filter")
                textButton("pwa.search.rename") { renaming = f.id; renameDraft = f.name }
                if hasCriteria { textButton("pwa.search.overwrite") { overwrite(f) } }
                Button { deletingFilter = f.id } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(PWA.muted)
                    .accessibilityLabel(Text("pwa.search.deleteFilter \(f.name)"))
            }
        }
        .padding(6).frame(maxWidth: .infinity, alignment: .leading)
        .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Labels

    private var labelPanel: some View {
        panel("pwa.labels.manage") {
            if meta.allLabels.isEmpty { Text("pwa.labels.empty").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted) }
            FlowLayout(spacing: 6) {
                ForEach(meta.allLabels) { labelChip($0) }
            }
            DynamicStack {
                PhoneInput(placeholder: "pwa.labels.new", text: $newLabel, identifier: "search.newLabel") { addLabel() }
                Button("pwa.labels.create") { addLabel() }
                    .buttonStyle(PWAKey(height: 44, radius: 12, fill: false))
                    .accessibilityIdentifier("search.createLabel")
            }
        }
    }

    private func labelChip(_ l: TaskLabel) -> some View {
        HStack(spacing: 4) {
            if deletingLabel == l.id {
                Text("pwa.labels.deleteConfirm \(l.name)")
                smallKey("task.delete", destructive: true) { deletingLabel = nil; Task { await model.deleteLabel(l) } }
                smallKey("cancel") { deletingLabel = nil }
            } else {
                Button { labelID = l.id; Task { await run() } } label: { Text(verbatim: l.name).frame(minHeight: 36) }
                    .buttonStyle(.plain)
                Button { deletingLabel = l.id } label: { Image(systemName: "xmark").font(.system(size: 11)).frame(width: 32, height: 36).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("pwa.labels.remove \(l.name)"))
            }
        }
        .font(PWA.font(12, .medium, relativeTo: .caption))
        .padding(.leading, 10).padding(.trailing, 2)
        .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
        // Renaming is the app's own way; the web app only adds and removes labels.
        .contextMenu {
            Button { renamingLabel = l } label: { Label("label.rename.action", systemImage: "pencil") }
            Button(role: .destructive) { deletingLabel = l.id } label: { Label("label.delete.action", systemImage: "trash") }
        }
    }

    // MARK: Small pieces

    private func panel<C: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(PWA.font(16, .semibold)).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
    }

    private func smallKey(_ title: LocalizedStringKey, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(PWAKey(destructive: destructive, height: 34, radius: 9, fontSize: 12.8, fill: false))
    }

    private func textButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(PWA.font(12.8, .semibold, relativeTo: .caption)).foregroundStyle(PWA.muted).padding(.horizontal, 8).frame(minHeight: 44) }
            .buttonStyle(.plain)
    }

    // MARK: Actions

    private func submit() {
        active = nil
        Task { await run() }
    }

    private func clearHits() { request += 1; hits = []; idHits = []; next = nil; searched = false; failed = false; searching = false }

    private func reset() {
        projectID = nil; labelID = nil; status = ""; active = nil
        clearHits()
        if hasCriteria { Task { await run() } }
    }

    private func apply(_ f: SavedFilter) {
        active = f
        words = f.criteria.q ?? ""; projectID = f.criteria.projectID; labelID = f.criteria.labelID; status = f.criteria.status ?? ""
        Task { await run() }
    }

    private func run(more: Bool = false) async {
        guard let client = model.client else { return }
        request += 1
        let mine = request
        if !more { searching = true; failed = false }
        do {
            let cursor = more ? next : nil
            let page = if let active {
                try await client.filterResults(active.id, cursor: cursor)
            } else {
                try await client.search(query, projectID: projectID, labelID: labelID, status: status.isEmpty ? nil : TaskStatus(rawValue: status), cursor: cursor)
            }
            guard mine == request else { return }
            hits = more ? hits + page.items : page.items
            next = page.nextCursor
            if !more {
                let id = query.uppercased()
                idHits = active == nil && (4...8).contains(id.count) && id.allSatisfy(\.isHexDigit)
                    ? model.tasks.filter { $0.id.uuidString.hasPrefix(id) } : []
            }
            searched = true
        } catch {
            guard mine == request else { return }
            if !more { hits = []; idHits = []; next = nil; searched = false; failed = true }
            else { await model.handle(error) }
        }
        searching = false
    }

    private func loadFilters() async {
        guard let client = model.client else { return }
        do { filters = try await client.savedFilters(); filtersFailed = false }
        catch { if filters == nil { filtersFailed = true } }
    }

    private func change(_ work: @escaping (APIClient) async throws -> Void) {
        guard let client = model.client else { return }
        Task {
            do { try await work(client) } catch { await model.handle(error) }
            await loadFilters()
        }
    }

    private func saveFilter() {
        let name = filterName.trimmingCharacters(in: .whitespacesAndNewlines), c = criteria
        guard !name.isEmpty, hasCriteria else { return }
        change { _ = try await $0.createFilter(name: name, criteria: c); filterName = "" }
    }

    private func rename(_ f: SavedFilter) {
        let name = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        change { _ = try await $0.updateFilter(f, name: name); renaming = nil }
    }

    private func overwrite(_ f: SavedFilter) {
        let c = criteria
        change { _ = try await $0.updateFilter(f, criteria: c) }
    }

    private func delete(_ f: SavedFilter) {
        change {
            try await $0.deleteFilter(f.id)
            deletingFilter = nil
            if active?.id == f.id { active = nil }
        }
    }

    private func addLabel() {
        let name = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let client = model.client else { return }
        Task {
            do { _ = try await client.createLabel(name: name); newLabel = ""; await model.reload(); await meta.refresh(model) }
            catch { await model.handle(error) }
        }
    }
}

/// Side by side, one below the other at accessibility text sizes.
struct DynamicStack<Content: View>: View {
    var spacing: CGFloat = 8
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
    }
}
#endif
