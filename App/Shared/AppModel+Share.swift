import Foundation
import TodoCore

// The app's side of the share menu (card 2ED1127F): it tells the extension who is signed in and sends what waits.
extension AppModel {
    /// Written after every data change; the extension offers these projects.
    func publishShareContext() {
        guard let box = shareBox, let user else { return }
        func walk(_ nodes: [ProjectNode], _ depth: Int) -> [ShareContext.ProjectChoice] {
            nodes.flatMap { [.init(id: $0.project.id, name: $0.project.name, depth: depth)] + walk($0.children ?? [], depth + 1) }
        }
        // Labels come with the first sync of a launch; until then (or offline) the stored ones stay.
        let stored = box.context().flatMap { $0.server == serverURL && $0.userID == user.id ? $0.labels : nil }
        box.saveContext(ShareContext(server: serverURL, userID: user.id, projects: walk(tree, 0), labels: metaFromFeed
                                     ? feedLabels.map { TaskLabel(id: $0.id, name: $0.name, version: $0.version) } : stored ?? []))
    }

    func refreshShareQueue() {
        let items = user.flatMap { shareBox?.waiting(server: serverURL, userID: $0.id) } ?? []
        if items != shareItems { shareItems = items }
    }

    /// Sends what was shared while there was no connection (or by an extension that was closed too early).
    func flushShareQueue() async {
        guard let box = shareBox, let user, let client else { return }
        await box.flush(client: client, server: serverURL, userID: user.id)
        refreshShareQueue()
    }

    func sendShared(_ item: SharedItem) async {
        guard let user else { return }
        if item.userID == nil { try? shareBox?.claim(item.id, server: serverURL, userID: user.id) }
        if item.problem == .fileRefused { try? shareBox?.retry(item.id) }
        await syncNow()
    }

    func moveShared(_ item: SharedItem, to project: UUID) async {
        try? shareBox?.move(item.id, to: project)
        await syncNow()
    }

    func discardShared(_ item: SharedItem) {
        shareBox?.remove(item.id)
        refreshShareQueue()
    }
}
