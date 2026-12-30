#if os(iOS)
import PhotosUI
import QuickLook
import SwiftUI
import TodoCore
import UniformTypeIdentifiers

/// The pill field of the web app's card (`ChatField.svelte`). Like `PWAField`, but the placeholder wraps at large text
/// sizes instead of being cut off, and the chat can put a paper clip next to the send key.
struct PhoneField<Accessory: View>: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    let busy: Bool
    let sendLabel: LocalizedStringKey
    var fieldID = "pwa.field"
    var sendID = "pwa.send"
    /// The key stays live with an empty field (the review says then what is missing).
    var emptyAllowed = false
    @ViewBuilder var accessory: () -> Accessory
    let send: () -> Void

    private var ready: Bool { !busy && (emptyAllowed || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(placeholder).foregroundStyle(PWA.muted).fixedSize(horizontal: false, vertical: true)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                // As high as the wrapped placeholder, so the whole of it opens the keyboard.
                TextField("", text: $text, axis: .vertical)
                    .foregroundStyle(PWA.text).tint(PWA.text).lineLimit(1...6)
                    .frame(maxHeight: .infinity)
                    .accessibilityLabel(Text(placeholder))
                    .accessibilityIdentifier(fieldID)
            }
            .fixedSize(horizontal: false, vertical: true)
            .font(PWA.font(16))
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .padding(.vertical, 2)
            accessory()
            Button(action: send) {
                Image(systemName: "paperplane").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ready ? PWA.primaryText : Color.white)
                    .frame(width: 36, height: 36)
                    .background(ready ? PWA.primaryBottom : PWA.color(0x7b7e85, 0x55565b), in: Circle())
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                    .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(.plain)
            .disabled(!ready)
            .accessibilityLabel(Text(sendLabel))
            .accessibilityIdentifier(sendID)
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 4)
        .pwaWell(RoundedRectangle(cornerRadius: 22, style: .continuous))
        // The visible field: UI tests measure gaps to its edge, not to the text line inside it.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(fieldID).capsule")
    }
}

extension PhoneField where Accessory == EmptyView {
    init(placeholder: LocalizedStringKey, text: Binding<String>, busy: Bool, sendLabel: LocalizedStringKey,
         fieldID: String = "pwa.field", sendID: String = "pwa.send", emptyAllowed: Bool = false, send: @escaping () -> Void) {
        self.init(placeholder: placeholder, text: text, busy: busy, sendLabel: sendLabel, fieldID: fieldID, sendID: sendID,
                  emptyAllowed: emptyAllowed, accessory: { EmptyView() }, send: send)
    }
}

/// The select of the web app's card for a `propertyRow` value: a raised key across the row, all of it opens the menu.
struct PhoneSelectKey: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label.multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
        }
        .font(PWA.font(16, relativeTo: .body)).foregroundStyle(PWA.text)
        .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44)
        .background(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
        .background(PWA.keyRim, in: RoundedRectangle(cornerRadius: 12).offset(y: configuration.isPressed ? 1 : 3))
        .padding(.bottom, 3)
        .contentShape(Rectangle())
    }
}

/// The chat of the web app's card (`CardConversation.svelte`): initials, bubbles (own ones dark) and the pill field with
/// a paper clip. A file goes to the card's attachments, which also puts it into the task's chat.
struct PhoneConversation: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var model: ConversationModel
    var title: LocalizedStringKey?
    let attached: Binding<[TaskAttachment]>
    @State private var files = AttachmentsModel()
    @State private var pickingPhoto = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title).font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.text2)
                    .accessibilityAddTraits(.isHeader)
            }
            if !model.loaded {
                ProgressView()
            } else if model.failed && model.items.isEmpty {
                Button { Task { await model.load(app) } } label: {
                    Text("chat.loadFailed").foregroundStyle(PWA.bad).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            } else if model.items.isEmpty {
                Text("phone.task.chat.empty").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            ForEach(model.items) { c in
                bubble(c).contextMenu {
                    if c.isMine(app.user?.id) {
                        Button("comment.delete", role: .destructive) { Task { await model.delete(c, app) } }
                    }
                }
            }
            if let error = files.errorKey { Text(LocalizedStringKey(error)).foregroundStyle(PWA.bad) }
            composer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.\(model.thread.kindName)")
        .photosPicker(isPresented: $pickingPhoto, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { files.errorKey = "attachment.error.failed"; return }
                await upload(data, name: "photo.jpg")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.png, .jpeg, .webP, .pdf]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { files.errorKey = "attachment.error.failed"; return }
            Task { await upload(data, name: url.lastPathComponent) }
        }
    }

    private func upload(_ data: Data, name: String) async {
        await files.upload(data: data, filename: name, taskID: model.taskID, list: attached, app)
        await model.refresh(app)
    }

    private func avatar(_ name: String) -> some View {
        let words = name.split(separator: " ")
        let initials = words.count > 1 ? words.prefix(2).compactMap(\.first).map(String.init).joined() : String(name.prefix(2))
        return Text(verbatim: initials.uppercased())
            .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            .frame(width: 32, height: 32).background(PWA.color(0x4a3a8c, 0x5b4a9e), in: Circle())
            .accessibilityHidden(true)
    }

    private func name(_ author: CommentAuthor) -> String {
        switch author {
        case .me: String(localized: "chat.author.me")
        case .agent(let label): label ?? String(localized: "chat.author.agent")
        case .person(let person): person ?? String(localized: "chat.author.other")
        }
    }

    private func bubble(_ comment: Comment) -> some View {
        let author = comment.author(me: app.user?.id)
        let mine = author == .me
        let agent = if case .agent = author { true } else { false }
        let message = ChatMessage(comment)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(alignment: .top, spacing: 8) {
            if !typeSize.isAccessibilitySize { avatar(mine ? app.user?.displayName ?? name(author) : name(author)) }
            VStack(alignment: .leading, spacing: 4) {
                FlowLayout(spacing: 6) {
                    Text(verbatim: name(author)).fontWeight(.semibold)
                    AuditTimeText(date: comment.createdAt, identifier: "audit.comment")
                }
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                ChatMessageContent(text: message.body, files: message.files, markdown: true)
                    .font(PWA.font(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.primary)
                    // On the dark bubble everything inside reads as in the opposite appearance.
                    .environment(\.colorScheme, mine ? (scheme == .dark ? .light : .dark) : scheme)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(mine ? AnyShapeStyle(PWA.primaryBottom) : AnyShapeStyle(PWA.dotOff.opacity(0.5)), in: shape)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: !comment.isAttachment && ChatRefs.hasReferences(comment.body) ? .contain : .combine)
        .accessibilityIdentifier(agent ? "chat.bubble.agent" : mine ? "chat.bubble.mine" : "chat.bubble.other")
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !typeSize.isAccessibilitySize { avatar(app.user?.displayName ?? "") }
            PhoneField(placeholder: "chat.new", text: $model.draft, busy: model.sending, sendLabel: "chat.send",
                       fieldID: "chat.field.\(model.thread.kindName)", sendID: "chat.send.\(model.thread.kindName)") {
                Menu {
                    Button { pickingPhoto = true } label: { Label("attachment.addPhoto", systemImage: "photo.badge.plus") }
                    Button { importing = true } label: { Label("attachment.addFile", systemImage: "paperclip") }
                } label: {
                    Image(systemName: "paperclip").foregroundStyle(PWA.text2).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .disabled(files.uploading)
                .accessibilityLabel(Text("attachment.addFile"))
                .accessibilityIdentifier("chat.attach.\(model.thread.kindName)")
            } send: {
                guard model.canSend else { return }
                Task { await model.send(app) }
            }
        }
    }
}

/// The chat of a question or review: owns its model, like `ThreadConversation`.
struct PhoneThreadConversation: View {
    @Environment(AppModel.self) private var app
    @State private var model: ConversationModel
    let title: LocalizedStringKey
    let attached: Binding<[TaskAttachment]>

    init(taskID: UUID, thread: CommentThread, title: LocalizedStringKey, attached: Binding<[TaskAttachment]>) {
        _model = State(initialValue: ConversationModel(taskID: taskID, thread: thread))
        self.title = title
        self.attached = attached
    }

    var body: some View {
        PhoneConversation(model: model, title: title, attached: attached)
            .task { await model.load(app) }
    }
}

/// A card text block by block like the web app: bullets, and bold in the bold cut of the app's own typeface.
struct PhoneMarkdown: View {
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(PlanMarkdown.blocks(source, keepLineBreaks: true).enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let text) where !ChatRefs.hasReferences(text):
                    inline(text)
                case .bullet(let text, let indent) where !ChatRefs.hasReferences(text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: indent == 0 ? "•" : "◦").accessibilityHidden(true)
                        inline(text)
                    }
                    .padding(.leading, 8 + CGFloat(indent) * 16)
                default:
                    MarkdownBlockView(block: block)
                }
            }
        }
    }

    private func inline(_ text: String) -> some View {
        var styled = MarkdownFormat.attributed(text)
        for (intent, range) in styled.runs[\.inlinePresentationIntent] where intent?.contains(.stronglyEmphasized) == true {
            styled[range].font = PWA.font(15, .semibold)
        }
        return Text(styled).fixedSize(horizontal: false, vertical: true)
    }
}

/// "Bilder und Screenshots" of the web app's card (`ImageGallery.svelte`): one picture large, small ones to choose from.
struct PhoneGallery: View {
    @Environment(AppModel.self) private var app
    let pictures: [TaskAttachment]
    @State private var model = AttachmentsModel()
    @State private var chosen: UUID?
    @State private var shown: (id: UUID, image: UIImage)?

    private var current: TaskAttachment { pictures.first { $0.id == chosen } ?? pictures[0] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWALabel(text: Text("phone.task.gallery"))
            Button { Task { await model.open(current, app) } } label: {
                Group {
                    if let shown, shown.id == current.id {
                        Image(uiImage: shown.image).resizable().scaledToFit()
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 192, maxHeight: 420)
                .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: current.filename))
            .accessibilityHint(Text("attachment.open"))
            FlowLayout(spacing: 8) {
                Text(verbatim: current.filename).foregroundStyle(PWA.muted)
                if pictures.count > 1, let index = pictures.firstIndex(where: { $0.id == current.id }) {
                    Text("phone.task.gallery.count \(index + 1) \(pictures.count)").foregroundStyle(PWA.muted)
                }
                Button { Task { await model.open(current, app) } } label: {
                    Label("phone.task.gallery.enlarge", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(PWAKey(height: 36, radius: 10, fontSize: 13))
                .fixedSize()
            }
            .font(PWA.font(12, relativeTo: .caption))
            if pictures.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(pictures) { picture in
                            Button { chosen = picture.id } label: {
                                AttachmentThumbnail(attachment: picture)
                                    .overlay {
                                        if picture.id == current.id {
                                            RoundedRectangle(cornerRadius: 8).strokeBorder(PWA.signal, lineWidth: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: picture.filename))
                            .accessibilityAddTraits(picture.id == current.id ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if let key = model.errorKey { Text(LocalizedStringKey(key)).foregroundStyle(PWA.bad) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.gallery")
        .task(id: current.id) {
            guard let client = app.client, shown?.id != current.id else { return }
            let id = current.id
            guard let file = try? await client.downloadAttachmentFile(current, into: AttachmentsModel.previewDirectory),
                  let image = UIImage(contentsOfFile: file.path), !Task.isCancelled else { return }
            shown = (id, image)
        }
        .quickLookPreview($model.previewURL)
        .fullScreenCover(item: $model.picture) { ImageViewer(picture: $0) }
    }
}

/// "Kriterien" of the web app's card (`TaskCriteria.svelte`): progress, ticks with a delete cross, and the add field.
struct PhoneCriteria: View {
    let criteria: [TaskCriterion]
    let busy: Bool
    let onAdd: (String) -> Void
    let onToggle: (TaskCriterion) -> Void
    let onEdit: (TaskCriterion, String) -> Void
    let onDelete: (TaskCriterion) -> Void
    @State private var newText = ""
    @State private var editing: TaskCriterion?
    @State private var editText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PWALabel(text: Text("phone.task.criteria"))
            Group {
                if criteria.isEmpty { Text("phone.task.criteria.empty") }
                else { Text("criteria.count \(criteria.filter(\.completed).count) \(criteria.count)") }
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            ForEach(criteria) { c in row(c) }
            VStack(alignment: .leading, spacing: 8) {
                TextField("", text: $newText, prompt: Text("phone.task.criteria.new").foregroundStyle(PWA.muted), axis: .vertical)
                    .font(PWA.font(16)).lineLimit(1...4)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .pwaWell(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityLabel(Text("phone.task.criteria.new"))
                    .accessibilityIdentifier("criteria.field")
                Button("phone.task.criteria.add", action: add)
                    .buttonStyle(PWAKey(height: 44, radius: 12, fontSize: 14))
                    .disabled(busy || newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("criteria.addButton")
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.criteria")
        .alert("phone.task.criteria.edit", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("phone.task.criteria.new", text: $editText)
            Button("cancel", role: .cancel) {}
            Button("phone.task.criteria.save") {
                let value = editText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let c = editing, !value.isEmpty { onEdit(c, value) }
            }
        }
    }

    private func add() {
        let value = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !busy else { return }
        onAdd(value)
        newText = ""
    }

    private func row(_ c: TaskCriterion) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button { onToggle(c) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: c.completed ? "checkmark.circle.fill" : "circle").foregroundStyle(PWA.text2)
                    Text(verbatim: c.text).strikethrough(c.completed).foregroundStyle(c.completed ? PWA.muted : PWA.text)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(c.completed ? .isSelected : [])
            .accessibilityValue(Text(c.completed ? "agent.criterion.done" : "agent.criterion.open"))
            .accessibilityIdentifier("criteria.row")
            .contextMenu {
                Button("phone.task.criteria.edit") { editText = c.text; editing = c }
                Button("phone.task.criteria.delete", role: .destructive) { onDelete(c) }
            }
            Button { onDelete(c) } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(PWA.muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("phone.task.criteria.remove \(c.text)"))
        }
        .disabled(busy)
    }
}
#endif
