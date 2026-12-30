import SwiftUI
import TodoCore
#if os(iOS)
import UniformTypeIdentifiers
#endif

/// A file chosen for a task that does not exist yet.
struct PickedFile: Identifiable {
    let id = UUID()
    let name: String
    let mediaType: String
    let data: Data
}

#if os(iOS)
/// The iPhone's "Neue Aufgabe", rebuilt from the draft window of the web app (`CardDraft.svelte`, card 90421CDE).
/// State, text recognition and saving are the ones of `QuickAddSheet`.
extension QuickAddSheet {
    var phoneBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: "#").foregroundStyle(model.projectColor(project)).accessibilityHidden(true)
                Text(verbatim: chosenProject?.name ?? "").foregroundStyle(PWA.muted)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("cancel"))
            }
            .font(PWA.mono(12)).padding(.horizontal, 16).padding(.top, 8)
            Divider().overlay(PWA.line)
            ScrollView { phoneFields.padding(16) }
                .scrollDismissesKeyboard(.interactively)
            Divider().overlay(PWA.line)
            // Large text: one below the other, so no word breaks; capped like other bar chrome.
            DynamicStack(spacing: 12) {
                Button { dismiss() } label: { Text("cancel").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                Button(saving ? "pwa.create.creating" : "pwa.create.submit") { save() }
                    .buttonStyle(PWAKey(primary: true, height: 40, radius: 10, fill: false))
                    .disabled(!canSave)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("quickAddSave")
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .foregroundStyle(PWA.text)
        .font(PWA.font(14))
        .background(PWA.deviceBottom)
        .presentationBackground(PWA.deviceBottom)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { start() }
        .task(id: project) { await loadProject() }
    }

    private var phoneFields: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                TextField(text: $title, prompt: Text("pwa.create.titlePlaceholder").foregroundStyle(PWA.muted), axis: .vertical) { Text("quickAdd.title") }
                    .font(PWA.font(28, relativeTo: .title))
                    .lineLimit(1...6)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { if canSave { save() } }
                    .onChange(of: title) { _, new in
                        // A wrapping field turns Return into a line break: that means "save".
                        if new.contains("\n") {
                            title = new.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                            if canSave { save() }
                            return
                        }
                        applyParse(new)
                    }
                    .accessibilityIdentifier("quickAddTitle")
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                if !recognized.isEmpty {
                    (Text("quickAdd.recognized") + Text(verbatim: " " + recognized.joined(separator: " · ")).fontWeight(.semibold))
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                preview
            }

            VStack(alignment: .leading, spacing: 8) {
                DynamicStack {
                    PWALabel(text: Text("pwa.create.description")).frame(maxWidth: .infinity, alignment: .leading)
                    PWASegmented(options: [(id: "write", title: "pwa.create.write"), (id: "preview", title: "pwa.create.preview")],
                                 chosen: showPreview ? "preview" : "write") { showPreview = $0 == "preview" }
                }
                Group {
                    if showPreview {
                        if notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("pwa.create.previewEmpty").foregroundStyle(PWA.muted)
                        } else {
                            MarkdownText(notes)
                        }
                    } else {
                        TextField(text: $notes, prompt: Text("pwa.create.descriptionPlaceholder").foregroundStyle(PWA.muted), axis: .vertical) { Text("pwa.create.description") }
                            .lineLimit(5...14)
                            .accessibilityIdentifier("quickAddNotes")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
                .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            attachmentFields
            propertyCard
        }
    }

    private var attachmentFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            DynamicStack {
                PWALabel(text: Text("pwa.create.attachments")).frame(maxWidth: .infinity, alignment: .leading)
                PhoneFileKey { picked in add(picked) }
            }
            ForEach(files) { file in
                HStack {
                    Text(verbatim: file.name).lineLimit(1).truncationMode(.middle)
                    Text(verbatim: "· " + Int64(file.data.count).formatted(.byteCount(style: .file))).foregroundStyle(PWA.muted)
                    Spacer()
                    Button { files.removeAll { $0.id == file.id } } label: { Image(systemName: "xmark").frame(width: 44, height: 36).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("pwa.create.removeFile \(file.name)"))
                }
                .padding(.leading, 12)
                .pwaWell(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if files.isEmpty { Text("pwa.create.attachmentsHint").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted) }
            if let problem { Text(problem).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.bad) }
        }
    }

    private var propertyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            field("pwa.create.project") {
                PhoneSelect(title: "pwa.create.project", value: $project,
                            options: flatProjects().map { (Optional($0.0.id), String(repeating: "  ", count: $0.1) + $0.0.name) },
                            identifier: "create.project")
                    .onChange(of: project) { _, _ in projectTouched = projectTouched || focused }
            }
            if model.directory.mayAssign(project) {
                field("assign.field") {
                    PhoneSelect(title: "assign.field", value: $assignee,
                                options: [(UUID?.none, String(localized: "assign.nobody"))] + model.directory.people(project).candidates(for: .task).map { (Optional($0.userID), $0.displayName) },
                                identifier: "create.assignee")
                }
            }
            if !columns.isEmpty {
                field("pwa.create.column") {
                    PhoneSelect(title: "pwa.create.column", value: $column, options: columns.map { ($0.id, $0.name) }, identifier: "create.column")
                }
            }
            field("task.priority") {
                PhoneSelect(title: "task.priority", value: Binding(get: { priority }, set: { priorityTouched = true; priority = $0 }),
                            options: [(0, String(localized: "pwa.priority.none")), (1, String(localized: "pwa.priority.low")),
                                      (2, String(localized: "pwa.priority.medium")), (3, String(localized: "pwa.priority.high"))],
                            identifier: "create.priority")
            }
            field("pwa.create.due") { dueFields }
            field("task.labels", divider: false) {
                if meta.allLabels.isEmpty {
                    Text("pwa.create.noLabels").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                } else {
                    FlowLayout(spacing: 6) { ForEach(meta.allLabels) { labelToggle($0) } }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .pwaModule()
    }

    private var dueFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let value = due {
                    DatePicker("pwa.create.due", selection: Binding(get: { value }, set: { dueTouched = true; pickedPreset = nil; due = $0 }),
                               displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                    Spacer()
                    Button { dueTouched = true; pickedPreset = nil; due = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("due.none"))
                } else {
                    Button { dueTouched = true; due = DueFormat.tomorrow() } label: {
                        HStack { Text("due.pick"); Spacer(); Image(systemName: "calendar") }
                            .foregroundStyle(PWA.muted).padding(.horizontal, 16).frame(minHeight: 44)
                            .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("create.duePick")
                }
            }
            // Only the app has these: the usual dates in one tap.
            FlowLayout(spacing: 6) {
                ForEach(DuePreset.allCases) { preset in
                    let on = DuePreset.highlighted(for: due, picked: pickedPreset).contains(preset)
                    Button {
                        Haptics.tap(); dueTouched = true
                        pickedPreset = on ? nil : preset
                        due = on ? nil : preset.date
                    } label: { Text(preset.title) }
                        .buttonStyle(PWAKey(primary: on, height: 34, radius: 9, fontSize: 12.8, fill: false))
                        .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func labelToggle(_ label: TaskLabel) -> some View {
        let on = labelIDs.contains(label.id)
        return Button {
            if on { labelIDs.remove(label.id) } else { labelIDs.insert(label.id) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                Text(verbatim: label.name)
            }
            .font(PWA.font(12, .medium, relativeTo: .caption))
            .padding(.horizontal, 10).frame(minHeight: 36)
            .pwaWell(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func field<C: View>(_ title: LocalizedStringKey, divider: Bool = true, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            PWALabel(text: Text(title))
            content()
            if divider { Divider().overlay(PWA.line).padding(.top, 6) }
        }
        .padding(.vertical, 8)
    }

    private func add(_ picked: [(name: String, data: Data)]) {
        problem = nil
        for file in picked {
            do {
                let prepared = try AttachmentsModel.prepare(data: file.data, filename: file.name)
                files.append(PickedFile(name: prepared.filename, mediaType: prepared.mediaType, data: prepared.data))
            } catch { problem = "pwa.create.fileProblem" }
        }
    }

    /// People and own board columns belong to the chosen project; a choice does not carry over.
    private func loadProject() async {
        assignee = nil; columns = []; column = nil
        guard let project, let client = model.client else { return }
        await model.directory.load(project, model)
        guard let board = try? await client.board(projectID: project), board.hasOwnColumns else { return }
        columns = board.columns.filter(\.isReal)
        column = columns.first?.id
    }
}

/// "Dateien hinzufügen": the system's file picker.
private struct PhoneFileKey: View {
    let picked: ([(name: String, data: Data)]) -> Void
    @State private var choosing = false

    var body: some View {
        Button { choosing = true } label: { Label("pwa.create.addFiles", systemImage: "paperclip") }
            .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.png, .jpeg, .webP, .pdf, .heic], allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                picked(urls.compactMap { url in
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    return (try? Data(contentsOf: url)).map { (url.lastPathComponent, $0) }
                })
            }
    }
}
#endif
