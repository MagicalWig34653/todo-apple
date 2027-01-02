import SwiftUI
import TodoCore
import UniformTypeIdentifiers

/// Reads what the other app handed over, keeps the form and sends it through the shared mailbox.
@MainActor @Observable
final class ShareModel {
    enum Phase: Equatable {
        case reading, form, empty, sending
        /// Closing is all that is left.
        case done(Outcome)
    }
    enum Outcome: Equatable { case sent, waiting, signedOut, fileMissing, failed }

    struct File: Identifiable {
        let id = UUID()
        let name: String
        let mediaType: String
        let data: Data
    }

    var phase = Phase.reading
    var title = ""
    var notes = ""
    var due: Date?
    var priority = 0
    /// Another project: the note about the refused one is out of date.
    var projectID: UUID? { didSet { if projectID != oldValue { refusedProject = nil } } }
    var files: [File] = []
    var labelIDs: Set<UUID> = []
    /// "File 2 of 3" while sending.
    var progress: (file: Int, count: Int)?
    /// Files the server refused, and the stored share they belong to.
    private(set) var missing: [String] = []
    private var missingItem: UUID?
    private var closed = false
    /// Names that cannot go along, with the reason.
    var tooLarge: [String] = []
    var unsupported: [String] = []
    /// The project the server refused, to say so in the form.
    var refusedProject: String?

    let context: ShareContext?
    private let box: ShareBox?
    private let onClose: () -> Void

    var projects: [ShareContext.ProjectChoice] { context?.projects ?? [] }
    var labels: [TaskLabel] { context?.labels ?? [] }
    var projectName: String { projects.first { $0.id == projectID }?.name ?? ShareBox.inboxName }
    var canSave: Bool { phase == .form && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    init(inputs: [NSExtensionItem], box: ShareBox? = ShareBox.appGroup(), close: @escaping () -> Void) {
        onClose = close
        self.box = box
        context = box?.context()
        projectID = context?.projects.first { $0.name == ShareBox.inboxName }?.id ?? context?.projects.first?.id
        Task { await read(inputs) }
    }

    func cancel() { close() }

    private func close() {
        guard !closed else { return }
        closed = true
        onClose()
    }

    func remove(_ file: File) { files.removeAll { $0.id == file.id } }

    // MARK: Reading

    private func read(_ inputs: [NSExtensionItem]) async {
        var pageTitle: String?, url: URL?, selection: String?, text: String?
        for item in inputs {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
                    // Safari: ShareSelection.js sends title, address and the marked text.
                    let results = await Self.safariResults(provider)
                    pageTitle = results["title"] ?? pageTitle
                    url = results["url"].flatMap(URL.init(string:)) ?? url
                    selection = results["selection"] ?? selection
                } else if let type = Self.fileType(provider) {
                    await readFile(provider, type: type)
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let shared = await Self.load(URL.self, from: provider) {
                        url = url ?? shared
                        pageTitle = pageTitle ?? item.attributedContentText?.string
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    text = await Self.load(String.self, from: provider) ?? text
                }
            }
        }
        let draft = ShareDraft(pageTitle: pageTitle, url: url, selection: selection, text: text,
                               files: files.map { ($0.name, $0.mediaType) })
        title = switch draft.title {
        case .text(let value): value
        case .photos(let count): String(localized: "share.title.photos \(count) \(Self.today)")
        case .files(let count): String(localized: "share.title.files \(count) \(Self.today)")
        }
        notes = draft.notes
        #if DEBUG
        // UI tests hold the reading state long enough to look at it (`TODO_DEBUG_SHARE_READ_DELAY` on the app).
        if let group = Bundle.main.object(forInfoDictionaryKey: "TodoAppGroup") as? String,
           let delay = UserDefaults(suiteName: group)?.double(forKey: "debug.shareReadDelay"), delay > 0 {
            try? await Task.sleep(for: .seconds(delay))
        }
        #endif
        // A file that cannot go along still makes a task, so the reason is shown in the form.
        phase = draft.isEmpty && tooLarge.isEmpty && unsupported.isEmpty ? .empty : .form
    }

    private static var today: String { Date().formatted(.dateTime.day(.twoDigits).month(.twoDigits)) }

    /// The type to load as a file; nil for addresses and plain text.
    private static func fileType(_ provider: NSItemProvider) -> String? {
        let types = provider.registeredTypeIdentifiers.compactMap(UTType.init)
        if let match = types.first(where: { $0.conforms(to: .image) || $0.conforms(to: .pdf) }) { return match.identifier }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            return types.first { !$0.conforms(to: .url) }?.identifier ?? UTType.data.identifier
        }
        let named = provider.suggestedName.map { !($0 as NSString).pathExtension.isEmpty } ?? false
        return types.first { $0.conforms(to: .data) && !$0.conforms(to: .url) && (named || !$0.conforms(to: .plainText)) }?.identifier
    }

    private func readFile(_ provider: NSItemProvider, type: String) async {
        guard files.count < ShareBox.maxFiles else { return }
        let fallback = provider.suggestedName ?? String(localized: "share.file")
        // Finder also hands over the file's address. Without it the representation is named after its type.
        let original: String? = await withCheckedContinuation { done in
            guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return done.resume(returning: nil) }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url?.lastPathComponent) }
        }
        let loaded: (name: String, data: Data)? = await withCheckedContinuation { done in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                // The file only exists inside this callback.
                guard let url, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { done.resume(returning: nil); return }
                done.resume(returning: (original ?? url.lastPathComponent, data))
            }
        }
        guard let loaded else { unsupported.append(fallback); return }
        switch ShareFiles.prepare(name: loaded.name, data: loaded.data) {
        case .ready(let name, let mediaType, let data): files.append(File(name: name, mediaType: mediaType, data: data))
        case .tooLarge(let name): tooLarge.append(name)
        case .unsupported(let name): unsupported.append(name)
        }
    }

    private static func safariResults(_ provider: NSItemProvider) async -> [String: String] {
        await withCheckedContinuation { done in
            provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier) { value, _ in
                let results = (value as? [String: Any])?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                done.resume(returning: (results ?? [:]).compactMapValues { $0 as? String })
            }
        }
    }

    private static func load<T: _ObjectiveCBridgeable>(_ type: T.Type, from provider: NSItemProvider) async -> T?
    where T: Sendable, T._ObjectiveCType: NSItemProviderReading {
        await withCheckedContinuation { done in
            _ = provider.loadObject(ofClass: type) { value, _ in done.resume(returning: value) }
        }
    }

    // MARK: Saving

    /// Stored first, sent second: nothing is lost when the sheet closes or there is no connection.
    func save() async {
        guard canSave, let box else { phase = .done(.failed); return }
        phase = .sending
        refusedProject = nil
        var item = SharedItem(
            server: context?.server ?? "", userID: context?.userID, projectID: projectID,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines), notes: notes, dueAt: due, priority: priority)
        item.labelIDs = labels.map(\.id).filter(labelIDs.contains)
        guard (try? box.add(item, files: files.map { ($0.name, $0.mediaType, $0.data) })) != nil else {
            phase = .done(.failed); return
        }
        await send(item.id)
    }

    /// The refused files once more.
    func retryFiles() async {
        guard let id = missingItem, let box else { return }
        phase = .sending
        try? box.retry(id)
        await send(id)
    }

    func finishWithoutFiles() {
        if let id = missingItem { box?.remove(id) }
        close()
    }

    private func send(_ id: UUID) async {
        guard let box, let context, let url = URL(string: context.server) else { await finish(.signedOut); return }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 15
        let client = APIClient(baseURL: url, session: URLSession(configuration: configuration),
                               tokenStore: SessionStores.forServer(ServerIdentity.origin(url)))
        progress = nil
        let result = await box.send(id, client: client, server: context.server, userID: context.userID) { file, count in
            Task { @MainActor [weak self] in self?.progress = (file, count) }
        }
        switch result {
        case .sent: await finish(.sent)
        case .waiting, .skipped: await finish(.waiting)
        case .rejected:
            if box.item(id)?.problem == .refused {
                // Nothing was created: back to the form to pick another project.
                box.remove(id)
                refusedProject = projectName
                phase = .form
            } else {
                missing = box.item(id)?.files.map(\.name) ?? []
                missingItem = id
                await finish(.fileMissing)
            }
        }
    }

    func message(_ outcome: Outcome) -> String {
        switch outcome {
        case .sent: String(localized: "share.done.sent")
        case .waiting: String(localized: "share.done.waiting")
        case .signedOut: String(localized: "share.done.signedOut")
        case .fileMissing: String(localized: "share.done.fileMissing \(missing.formatted(.list(type: .and)))")
        case .failed: String(localized: "share.done.failed")
        }
    }

    private func finish(_ outcome: Outcome) async {
        phase = .done(outcome)
        AccessibilityNotification.Announcement(message(outcome)).post()
        // The good news closes by itself; anything to read stays until "Fertig".
        #if os(iOS)
        let voiceOver = UIAccessibility.isVoiceOverRunning
        #else
        let voiceOver = NSWorkspace.shared.isVoiceOverEnabled
        #endif
        guard outcome == .sent, !voiceOver else { return }
        try? await Task.sleep(for: .seconds(1.2))
        close()
    }
}
