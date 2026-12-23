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
    var projectID: UUID?
    var files: [File] = []
    /// Names that cannot go along, with the reason.
    var tooLarge: [String] = []
    var unsupported: [String] = []
    /// The project the server refused, to say so in the form.
    var refusedProject: String?

    let context: ShareContext?
    private let box: ShareBox?
    private let close: () -> Void

    var projects: [ShareContext.ProjectChoice] { context?.projects ?? [] }
    var projectName: String { projects.first { $0.id == projectID }?.name ?? ShareBox.inboxName }
    var canSave: Bool { phase == .form && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    init(inputs: [NSExtensionItem], close: @escaping () -> Void) {
        self.close = close
        box = ShareBox.appGroup()
        context = box?.context()
        projectID = context?.projects.first { $0.name == ShareBox.inboxName }?.id ?? context?.projects.first?.id
        Task { await read(inputs) }
    }

    func cancel() { close() }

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
        // A file the server does not take still makes a task, so the reason is shown in the form.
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
        return types.first { $0.conforms(to: .data) && !$0.conforms(to: .url) && !$0.conforms(to: .plainText) }?.identifier
    }

    private func readFile(_ provider: NSItemProvider, type: String) async {
        guard files.count < ShareBox.maxFiles else { return }
        let fallback = provider.suggestedName ?? String(localized: "share.file")
        let loaded: (name: String, data: Data)? = await withCheckedContinuation { done in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                // The file only exists inside this callback.
                guard let url, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { done.resume(returning: nil); return }
                done.resume(returning: (url.lastPathComponent, data))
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
        let item = SharedItem(
            server: context?.server ?? "", userID: context?.userID, projectID: projectID,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines), notes: notes, dueAt: due, priority: priority)
        guard (try? box.add(item, files: files.map { ($0.name, $0.mediaType, $0.data) })) != nil else {
            phase = .done(.failed); return
        }
        guard let context, let url = URL(string: context.server) else { await finish(.signedOut); return }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 15
        let client = APIClient(baseURL: url, session: URLSession(configuration: configuration),
                               tokenStore: SessionStores.forServer(ServerIdentity.origin(url)))
        switch await box.send(item.id, client: client, server: context.server, userID: context.userID) {
        case .sent, .skipped: await finish(.sent)
        case .waiting: await finish(.waiting)
        case .rejected:
            if box.item(item.id)?.problem == .refused {
                // Nothing was created: back to the form to pick another project.
                box.remove(item.id)
                refusedProject = projectName
                phase = .form
            } else {
                await finish(.fileMissing)
            }
        }
    }

    private func finish(_ outcome: Outcome) async {
        phase = .done(outcome)
        UIAccessibility.post(notification: .announcement, argument: String(localized: outcome.message))
        // The good news closes by itself; anything to read stays until "Fertig".
        guard outcome == .sent, !UIAccessibility.isVoiceOverRunning else { return }
        try? await Task.sleep(for: .seconds(1.2))
        close()
    }
}

extension ShareModel.Outcome {
    var message: String.LocalizationValue {
        switch self {
        case .sent: "share.done.sent"
        case .waiting: "share.done.waiting"
        case .signedOut: "share.done.signedOut"
        case .fileMissing: "share.done.fileMissing"
        case .failed: "share.done.failed"
        }
    }
}
