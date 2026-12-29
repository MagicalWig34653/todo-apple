import SwiftUI
import TodoCore

struct ShareView: View {
    @Bindable var model: ShareModel

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("share.navigation"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if model.phase == .form || model.phase == .reading || model.phase == .empty {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("cancel") { model.cancel() }.accessibilityIdentifier("shareCancel")
                        }
                    }
                    if model.phase == .form || model.phase == .reading {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("share.save") { Task { await model.save() } }
                                .disabled(!model.canSave).accessibilityIdentifier("shareSave")
                        }
                    }
                }
        }
        .tint(Color("Brand"))
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .reading:
            ReadingPlaceholder()
        case .empty:
            ContentUnavailableView {
                Label("share.empty.title", systemImage: "tray")
            } description: {
                Text("share.empty.text")
            } actions: {
                prominent("share.close") { model.cancel() }
            }
        case .form:
            ShareForm(model: model)
        case .sending:
            scrolling {
                ProgressView()
                Group {
                    if let progress = model.progress { Text("share.sendingFile \(progress.file) \(progress.count)") } else { Text("share.sending") }
                }
                .font(.headline).accessibilityIdentifier("shareProgress")
                Text("share.sending.hint").font(.footnote).foregroundStyle(Color.textSecondary)
                Button("share.sendLater") { model.cancel() }.buttonStyle(.bordered).accessibilityIdentifier("shareSendLater")
            }
        case .done(let outcome):
            scrolling {
                Image(systemName: icon(outcome)).font(.largeTitle).foregroundStyle(Color("Brand")).accessibilityHidden(true)
                Text(verbatim: model.message(outcome)).font(.headline).accessibilityIdentifier("shareResult")
                if outcome == .fileMissing {
                    prominent("share.file.retry") { Task { await model.retryFiles() } }.accessibilityIdentifier("shareRetryFile")
                    Button("share.file.skip") { model.finishWithoutFiles() }.buttonStyle(.bordered).accessibilityIdentifier("shareSkipFile")
                } else {
                    prominent("share.close") { model.cancel() }.accessibilityIdentifier("shareClose")
                }
            }
        }
    }

    /// Centred, and scrollable so nothing is cut off at the largest text sizes.
    private func scrolling(@ViewBuilder _ content: () -> some View) -> some View {
        let rows = content()
        return GeometryReader { space in
            ScrollView {
                VStack(spacing: Space.l) { rows }
                    .multilineTextAlignment(.center)
                    .padding(Space.xl).frame(maxWidth: .infinity, minHeight: space.size.height)
            }
        }
    }

    /// White on the brand orange is too faint; `OnBrand` is the readable ink for it.
    private func prominent(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).foregroundStyle(Color("OnBrand")) }.buttonStyle(.borderedProminent)
    }

    private func icon(_ outcome: ShareModel.Outcome) -> String {
        switch outcome {
        case .sent: "checkmark.circle.fill"
        case .waiting, .signedOut: "clock"
        case .fileMissing, .failed: "exclamationmark.triangle"
        }
    }
}

/// Title, note, files, due date, priority, project: the fields of the quick add in the app.
private struct ShareForm: View {
    @Bindable var model: ShareModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Form {
            if let name = model.refusedProject {
                Section { Label("share.refused \(name)", systemImage: "lock").accessibilityIdentifier("shareRefused") }
            }
            Section {
                TextField("quickAdd.title", text: $model.title, axis: .vertical).lineLimit(1...4).font(.headline)
                    .accessibilityIdentifier("shareTitle")
                TextField("quickAdd.notes", text: $model.notes, axis: .vertical).lineLimit(1...6)
                    .accessibilityIdentifier("shareNotes")
            }
            if !model.files.isEmpty || !model.tooLarge.isEmpty || !model.unsupported.isEmpty {
                Section("share.files") {
                    ForEach(model.files) { fileRow($0) }
                    ForEach(model.tooLarge, id: \.self) { Label("share.tooLarge \($0)", systemImage: "exclamationmark.triangle") }
                    ForEach(model.unsupported, id: \.self) { Label("share.unsupported \($0)", systemImage: "exclamationmark.triangle") }
                }
            }
            Section {
                VStack(alignment: .leading, spacing: Space.s) {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s)) : AnyLayout(FlowLayout(spacing: Space.s))
                    layout { ForEach(DuePreset.allCases) { chip($0) } }
                }
                if let due = model.due {
                    DatePicker("due.pick", selection: Binding(get: { due }, set: { model.due = $0 }))
                    Button("due.none", role: .destructive) { model.due = nil }
                } else {
                    Button { model.due = DueFormat.tomorrow() } label: { Label("due.pick", systemImage: "calendar") }
                }
                Picker("task.priority", selection: $model.priority) {
                    Text("priority.p4").tag(0)
                    Text("priority.p3").tag(1)
                    Text("priority.p2").tag(2)
                    Text("priority.p1").tag(3)
                }
                if !model.projects.isEmpty {
                    Picker("share.project", selection: $model.projectID) {
                        ForEach(model.projects) { project in
                            Text(verbatim: String(repeating: "  ", count: project.depth) + project.name).tag(UUID?.some(project.id))
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("shareProject")
                }
                if !model.labels.isEmpty {
                    NavigationLink {
                        LabelChoice(model: model)
                    } label: {
                        LabeledContent("task.labels") {
                            Text(verbatim: model.labels.filter { model.labelIDs.contains($0.id) }.map(\.name).joined(separator: ", "))
                        }
                    }
                    .accessibilityIdentifier("shareLabels")
                }
            }
        }
    }

    private func fileRow(_ file: ShareModel.File) -> some View {
        HStack(spacing: Space.m) {
            if file.mediaType.hasPrefix("image/"), let image = UIImage(data: file.data)?.preparingThumbnail(of: CGSize(width: 88, height: 88)) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: Space.s)).accessibilityHidden(true)
            } else {
                Image(systemName: "doc").frame(width: 44, height: 44).accessibilityHidden(true)
            }
            Text(verbatim: file.name).lineLimit(2)
            Spacer()
            Button { model.remove(file) } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .accessibilityLabel(Text("share.removeFile \(file.name)"))
        }
    }

    private func chip(_ preset: DuePreset) -> some View {
        let active = DuePreset.highlighted(for: model.due, picked: nil).contains(preset)
        return Button {
            model.due = active ? nil : preset.date
        } label: {
            Label(preset.title, systemImage: preset.icon)
                .font(.footnote.weight(.medium))
                .foregroundStyle(active ? Color("OnBrand") : Color.primary)
                .padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(active ? Color("Brand") : Color(.tertiarySystemFill), in: Capsule())
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct LabelChoice: View {
    @Bindable var model: ShareModel

    var body: some View {
        List(model.labels) { label in
            let chosen = model.labelIDs.contains(label.id)
            Button {
                if chosen { model.labelIDs.remove(label.id) } else { model.labelIDs.insert(label.id) }
            } label: {
                HStack {
                    Text(verbatim: label.name).foregroundStyle(Color.primary)
                    Spacer()
                    if chosen { Image(systemName: "checkmark").accessibilityHidden(true) }
                }
            }
            .accessibilityAddTraits(chosen ? .isSelected : [])
        }
        .navigationTitle(Text("task.labels"))
    }
}

/// Placeholder rows in the shape of the form while the content is read.
private struct ReadingPlaceholder: View {
    var body: some View {
        Form {
            Section {
                Text(verbatim: "Placeholder title of the task").font(.headline)
                Text(verbatim: "Placeholder note line")
            }
            Section {
                Text(verbatim: "Placeholder date")
                Text(verbatim: "Placeholder priority")
                Text(verbatim: "Placeholder project")
            }
        }
        .redacted(reason: .placeholder)
        .disabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("share.reading"))
    }
}
