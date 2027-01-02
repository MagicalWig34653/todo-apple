import ImageIO
import PDFKit
import PhotosUI
import QuickLook
import SwiftUI
import TodoCore
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Upload/preview state for one task. The attachment list itself stays owned by the caller.
@MainActor @Observable
final class AttachmentsModel {
    var uploading = false
    var errorKey: String?
    var previewURL: URL?
    #if os(iOS)
    /// Pictures open in the app's own viewer (zoom, "In Fotos sichern"); everything else in the system preview.
    var picture: ViewerImage?
    #endif
    var openingID: UUID?

    static let previewDirectory = FileManager.default.temporaryDirectory.appending(path: "attachment-preview", directoryHint: .isDirectory)

    func upload(
        data: Data, filename: String, taskID: UUID, list: Binding<[TaskAttachment]>, _ app: AppModel
    ) async {
        guard let client = app.client else { return }
        uploading = true; errorKey = nil
        defer { uploading = false }
        do {
            let prepared = try Self.prepare(data: data, filename: filename)
            let created = try await client.uploadAttachment(
                taskID: taskID, filename: prepared.filename, mediaType: prepared.mediaType, data: prepared.data)
            if !list.wrappedValue.contains(where: { $0.id == created.id }) { list.wrappedValue.append(created) }
        } catch { await fail(error, app) }
    }

    func open(_ attachment: TaskAttachment, _ app: AppModel) async {
        guard let client = app.client else { return }
        openingID = attachment.id; errorKey = nil
        defer { openingID = nil }
        do {
            let file = try await client.downloadAttachmentFile(attachment, into: Self.previewDirectory)
            #if os(iOS)
            if let viewer = ViewerImage(attachment, file: file) { picture = viewer; return }
            #endif
            previewURL = file
        } catch { await fail(error, app) }
    }

    func setSuperseded(_ attachment: TaskAttachment, _ value: Bool, list: Binding<[TaskAttachment]>, _ app: AppModel) async {
        guard let client = app.client else { return }
        errorKey = nil
        do {
            let changed = try await client.setAttachmentSuperseded(attachment.id, value)
            if let i = list.wrappedValue.firstIndex(where: { $0.id == changed.id }) { list.wrappedValue[i] = changed }
        } catch { await fail(error, app) }
    }

    func clearPreviewFiles() { Self.clearPreviewCache() }

    /// Page count of a PDF; the download lands with the previews, so sign-out removes it too.
    static func pageCount(of attachment: TaskAttachment, _ client: APIClient) async -> Int? {
        guard let url = try? await client.downloadAttachmentFile(attachment, into: previewDirectory) else { return nil }
        return PDFDocument(url: url)?.pageCount
    }

    /// Removes the downloaded preview files (also on sign-out).
    static func clearPreviewCache() { try? FileManager.default.removeItem(at: previewDirectory) }

    private func fail(_ error: Error, _ app: AppModel) async {
        if error is CancellationError { return }
        switch error as? APIError {
        case .unauthorized: await app.handle(error)
        case .invalidInput, .server(status: 413, _), .server(status: 415, _): errorKey = "attachment.error.invalid"
        case .notFound, .forbidden: errorKey = "attachment.error.notFound"
        case .some(let e) where e == .decoding("attachment checksum mismatch"): errorKey = "attachment.error.corrupt"
        default:
            errorKey = (error as? AttachmentPreparationError) == .unsupported ? "attachment.error.unsupported"
                : (error as? AttachmentPreparationError) == .tooLarge ? "attachment.error.tooLarge" : "attachment.error.failed"
        }
    }

    enum AttachmentPreparationError: Error { case unsupported, tooLarge }

    /// Accepts PNG/JPEG/WebP/PDF as-is; other images (HEIC from the photo library) are converted to JPEG.
    static func prepare(data: Data, filename: String) throws -> (data: Data, filename: String, mediaType: String) {
        if let type = AttachmentRules.sniffMediaType(data) {
            guard data.count <= AttachmentRules.maxSize else {
                if type.hasPrefix("image/"), let jpeg = jpegData(from: data) { return (jpeg, jpegName(filename), "image/jpeg") }
                throw AttachmentPreparationError.tooLarge
            }
            return (data, filename, type)
        }
        guard let jpeg = jpegData(from: data) else { throw AttachmentPreparationError.unsupported }
        guard jpeg.count <= AttachmentRules.maxSize else { throw AttachmentPreparationError.tooLarge }
        return (jpeg, jpegName(filename), "image/jpeg")
    }

    private static func jpegName(_ filename: String) -> String {
        (filename as NSString).deletingPathExtension + ".jpg"
    }

    private static func jpegData(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}

struct AttachmentsSection: View {
    @Environment(AppModel.self) private var app
    let taskID: UUID
    @Binding var attachments: [TaskAttachment]
    /// Files a pending review asks to look at; with them every other file starts folded away (card BE8064D1).
    var named: [UUID] = []
    @State private var model = AttachmentsModel()
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var importing = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Lazy: with dozens of pictures only the rows on screen ask for theirs.
        LazyVStack(alignment: .leading, spacing: Space.s) {
            Text("task.attachments").font(.sectionTitle)
            let groups = AttachmentGroups(attachments, named: named)
            ForEach(groups.valid) { row($0) }
            if !groups.older.isEmpty {
                fold("attachment.older \(groups.older.count + groups.superseded.count)", id: "attachments.older") {
                    ForEach(groups.older) { row($0) }
                    if !groups.superseded.isEmpty { supersededFold(groups.superseded) }
                }
            } else if !groups.superseded.isEmpty {
                supersededFold(groups.superseded)
            }
            // One below the other when both do not fit on one line, instead of breaking the words apart.
            ViewThatFits(in: .horizontal) {
                HStack {
                    photoKey
                    Spacer()
                    fileKey
                    if model.uploading { ProgressView() }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    photoKey
                    fileKey
                    if model.uploading { ProgressView() }
                }
            }
            .disabled(model.uploading)
            if let key = model.errorKey {
                Text(LocalizedStringKey(key)).font(.caption).foregroundStyle(Color.dueOverdue)
            }
        }
        .font(.subheadline)
        .padding(Space.m)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { model.errorKey = "attachment.error.failed"; return }
                await model.upload(data: data, filename: "Foto.jpg", taskID: taskID, list: $attachments, app)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.png, .jpeg, .webP, .pdf]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { model.errorKey = "attachment.error.failed"; return }
                await model.upload(data: data, filename: url.lastPathComponent, taskID: taskID, list: $attachments, app)
            }
        }
        .quickLookPreview($model.previewURL)
        #if os(iOS)
        .fullScreenCover(item: $model.picture) { ImageViewer(picture: $0) }
        #endif
        .onDisappear { model.clearPreviewFiles() }
    }

    private var photoKey: some View {
        PhotosPicker(selection: $pickedPhoto, matching: .images) { Label("attachment.addPhoto", systemImage: "photo.badge.plus").font(.subheadline).foregroundStyle(Color.brandText).tapTarget() }
    }

    private var fileKey: some View {
        Button { importing = true } label: { Label("attachment.addFile", systemImage: "paperclip").font(.subheadline).foregroundStyle(Color.brandText).tapTarget() }.buttonStyle(.plain)
    }

    private func supersededFold(_ files: [TaskAttachment]) -> some View {
        fold("attachment.superseded \(files.count)", id: "attachments.superseded") {
            ForEach(files) { row($0).opacity(0.6) }
        }
    }

    private func fold<Content: View>(_ title: LocalizedStringKey, id: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        FoldSection(title: title, identifier: id, content: content)
    }

    private func row(_ a: TaskAttachment) -> some View {
        HStack(spacing: Space.s) {
        Button { Task { await model.open(a, app) } } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.m))
            layout {
                AttachmentThumbnail(attachment: a)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(verbatim: a.filename).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(a.size), countStyle: .file))
                        .font(.caption).foregroundStyle(Color.textSecondary)
                }
                if !typeSize.isAccessibilitySize { Spacer() }
                if model.openingID == a.id { ProgressView() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("attachment.open"))
            Menu {
                Button(a.supersededAt == nil ? "attachment.markSuperseded" : "attachment.restore",
                       systemImage: a.supersededAt == nil ? "clock.arrow.circlepath" : "arrow.uturn.backward") {
                    Task { await model.setSuperseded(a, a.supersededAt == nil, list: $attachments, app) }
                }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.textSecondary).tapTarget().contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("attachment.more \(a.filename)"))
            .accessibilityIdentifier("attachment.more.\(a.filename)")
        }
    }
}

/// A closed-by-default section whose whole title line is the tap target.
private struct FoldSection<Content: View>: View {
    let title: LocalizedStringKey
    let identifier: String
    @ViewBuilder let content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button { open.toggle() } label: {
                HStack(spacing: Space.s) {
                    Text(title)
                    Image(systemName: open ? "chevron.down" : "chevron.right").accessibilityHidden(true)
                    Spacer(minLength: 0)
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.textSecondary)
                .tapTarget().contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
            .accessibilityValue(Text(open ? "fold.open" : "fold.closed"))
            if open { content() }
        }
    }
}

/// Image attachments load their original through the authenticated preview route (AsyncImage cannot send the Bearer token);
/// only a small copy is kept.
struct AttachmentThumbnail: View {
    @Environment(AppModel.self) private var app
    let attachment: TaskAttachment
    @State private var image: Image?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                image.resizable().scaledToFill()
            } else if attachment.isImage, !failed {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: attachment.isImage ? "photo" : "doc.richtext").foregroundStyle(Color.textSecondary)
            }
        }
        .scaledSquare(TapTarget.minimum)
        .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
        .accessibilityHidden(true)
        // Before the first frame: a picture seen before is there at once.
        .onAppear { if image == nil, let kept = app.keptThumbnail(attachment.id) { image = Self.image(from: kept) } }
        .task(id: attachment.id) {
            guard attachment.isImage, image == nil else { return }
            let data = await app.thumbnail(attachment.id)
            guard !Task.isCancelled else { return }
            image = data.flatMap(Self.image(from:))
            failed = image == nil
        }
    }

    private static func image(from data: Data) -> Image? {
        #if canImport(UIKit)
        UIImage(data: data).map { Image(uiImage: $0) }
        #else
        NSImage(data: data).map { Image(nsImage: $0) }
        #endif
    }
}

extension AppModel {
    func keptThumbnail(_ id: UUID) -> Data? { cache?.data(for: "thumbnail:\(id.uuidString)") }

    /// The small picture of an attachment: kept per account (removed on sign-out), a few downloads at a time.
    func thumbnail(_ id: UUID) async -> Data? {
        if let kept = keptThumbnail(id) { return kept }
        if let running = thumbnailDownloads[id] { return await running.value }
        await thumbnailSlots.acquire()
        // Scrolled away while waiting: the next row is more important.
        guard !Task.isCancelled, let client, thumbnailDownloads[id] == nil, keptThumbnail(id) == nil else {
            thumbnailSlots.release()
            if let running = thumbnailDownloads[id] { return await running.value }
            return keptThumbnail(id)
        }
        let target = cache
        // Its own task: a row scrolling away does not throw away a started download.
        let download = Task<Data?, Never> {
            defer { thumbnailSlots.release(); thumbnailDownloads[id] = nil }
            guard let original = try? await client.previewAttachment(id),
                  let small = await Self.downscaled(original) else { return nil }
            target?.store(small, for: "thumbnail:\(id.uuidString)")
            return small
        }
        thumbnailDownloads[id] = download
        return await download.value
    }

    /// The first pictures of a card are fetched as soon as its list is known, before their rows ask.
    func warmThumbnails(_ files: [TaskAttachment], named: [UUID] = []) {
        // The rows the list shows first: the same content only once, a review's files ahead.
        let first = AttachmentGroups(files, named: named).valid.filter(\.isImage).prefix(12).filter { keptThumbnail($0.id) == nil }
        // Waiting downloads are served newest first, so the top row goes last into the queue.
        for file in first.reversed() { Task { _ = await thumbnail(file.id) } }
    }

    /// JPEG with at most `side` pixels on the long edge, decoded off the main thread.
    nonisolated static func downscaled(_ data: Data, side: Int = 180) async -> Data? {
        await Task.detached(priority: .utility) {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil as Data? }
            let out = NSMutableData()
            guard let sink = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(sink, picture, nil)
            return CGImageDestinationFinalize(sink) ? out as Data : nil
        }.value
    }
}

#if DEBUG
@MainActor private func attachmentsPreview() -> some View {
    AttachmentsSection(taskID: UUID(), attachments: .constant([]))
        .cardSurface().pageMargins().readableWidth()
        .environment(AppModel())
        .background(Color.canvas)
}
#Preview("Attachments light") { attachmentsPreview().preferredColorScheme(.light) }
#Preview("Attachments dark") { attachmentsPreview().preferredColorScheme(.dark) }
#Preview("Attachments accessibility5") { attachmentsPreview().dynamicTypeSize(.accessibility5) }
#endif
