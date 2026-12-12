import Foundation

/// `todolino://frage/<id>`: the link from outside (the Wächter's "In Todolino antworten", card 5B57CF02) that opens one
/// open question. Parsing and resolving are pure; the app does the opening (`AppModel.open(_:)`).
public enum QuestionLink {
    public static let scheme = "todolino"
    static let host = "frage"

    /// The question id of a well-formed question link, nil for any other URL. Query and fragment are ignored.
    public static func parse(_ url: URL) -> UUID? {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.scheme?.lowercased() == scheme, c.host?.lowercased() == host,
              c.user == nil, c.password == nil, c.port == nil else { return nil }
        let parts = c.path.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count == 1 else { return nil }
        return UUID(uuidString: String(parts[0]))
    }

    public static func url(for id: UUID) -> URL {
        URL(string: "\(scheme)://\(host)/\(id.uuidString.lowercased())")!
    }

    public enum Target: Equatable, Sendable {
        /// The card of the question. One answered meanwhile opens it too: the card itself says "nicht mehr offen".
        case card(taskID: UUID, projectID: UUID?, questionID: UUID)
        /// Unknown, withdrawn or not visible to this account.
        case missing
    }

    public static func resolve(_ id: UUID, in questions: [Question]) -> Target {
        guard let q = questions.first(where: { $0.id == id }), q.state != "withdrawn" else { return .missing }
        return .card(taskID: q.taskID, projectID: q.projectID, questionID: q.id)
    }
}
