import SwiftUI

/// The one question before a sign-out that would discard unsent changes (card 0B4637C0); attached once per window.
struct LogoutQuestion: ViewModifier {
    @Environment(AppModel.self) private var model
    var surface = LogoutSurface.main

    func body(content: Content) -> some View {
        content.alert(Text("logout.unsent.title \(model.logoutPrompt?.unsent ?? 0)"),
                      isPresented: Binding(get: { model.logoutPrompt?.surface == surface }, set: { if !$0 { model.logoutPrompt = nil } })) {
            Button("logout.unsent.confirm", role: .destructive) { Task { await model.logout() } }
            Button("cancel", role: .cancel) {}
        } message: {
            Text("logout.unsent.message")
        }
    }
}
