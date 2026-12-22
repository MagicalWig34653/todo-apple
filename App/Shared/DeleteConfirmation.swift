import SwiftUI
import TodoCore

/// What a delete action is about to remove. Every delete path for tasks and projects only sets this; nothing is deleted
/// before the question of `deleteConfirmation` is answered (card 0149A439). Wording as in the web app.
enum PendingDelete {
    case task(TodoTask)
    case project(Project)

    var question: String {
        switch self {
        case .task(let task): String(localized: "delete.confirm.task \(task.title)")
        case .project(let project): String(localized: "delete.confirm.project \(project.name)")
        }
    }
}

extension View {
    /// The one delete question of the app. An alert, not a confirmation dialog: it shows "Abbrechen" on iPhone and iPad too.
    func deleteConfirmation(_ pending: Binding<PendingDelete?>, afterDelete: @escaping () -> Void = {}) -> some View {
        modifier(DeleteConfirmation(pending: pending, afterDelete: afterDelete))
    }
}

private struct DeleteConfirmation: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var pending: PendingDelete?
    let afterDelete: () -> Void

    func body(content: Content) -> some View {
        content.alert(Text(verbatim: pending?.question ?? ""),
                      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                      presenting: pending) { item in
            Button("delete.confirm.button", role: .destructive) {
                Haptics.warning()
                Task {
                    switch item {
                    case .task(let task): await model.deleteTask(task)
                    case .project(let project): await model.deleteProject(project)
                    }
                    afterDelete()
                }
            }
            Button("cancel", role: .cancel) {}
        }
    }
}
