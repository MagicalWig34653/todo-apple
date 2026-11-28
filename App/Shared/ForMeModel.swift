import SwiftUI
import TodoCore

/// State of "Für mich" at the top of "Für dich" (card E9300901). STUB: tests first.
@MainActor @Observable
final class ForMeModel {
    enum Phase: Equatable { case hidden, loading, failed, empty, content }
    private(set) var data: ForMe?
    private(set) var loading = false
    private(set) var failed = false
    private(set) var unsupported = false
    var errorKey: String?
    var phase: Phase { .hidden }
    func load(_ app: AppModel) async {}
    func remaining(_ needs: [FeedNeedsYou]) -> [FeedNeedsYou] { needs }
}
