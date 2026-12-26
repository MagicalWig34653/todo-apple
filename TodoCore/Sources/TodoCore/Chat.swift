import Foundation

// MARK: Tab "Chat" in a project (Baukarte 10a; contract contracts/chat.yaml of the backend repo, concept §10)
// Same rules as the web app (`web/src/lib/chat.ts`, `chatRefs.ts`). No new message table: the project chat is the project
// comments, a card conversation is the comments of the card; only list, read state and notification setting are new.

public struct ChatMessagePreview: Codable, Sendable, Equatable {
    public let authorName: String?
    /// `person` or `agent`.
    public let authorKind: String?
    public let body: String
    public let createdAt: Date

    public init(authorName: String?, authorKind: String?, body: String, createdAt: Date) {
        self.authorName = authorName; self.authorKind = authorKind; self.body = body; self.createdAt = createdAt
    }
}

public struct ChatThread: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case project, card }
    /// `project` or `task:<taskID>`.
    public let key: String
    public let kind: Kind
    public let taskID: UUID?
    /// Project name for the project chat, else the card title.
    public let title: String
    public let lastMessage: ChatMessagePreview?
    /// Foreign messages after the read state; own ones never count.
    public let unread: Int
    public let openQuestions: Int
    /// An open question is addressed to the person (or to nobody).
    public let openQuestionForMe: Bool
    /// False = "nur mitlesen".
    public let canWrite: Bool

    public var id: String { key }

    public init(key: String, kind: Kind, taskID: UUID?, title: String, lastMessage: ChatMessagePreview?, unread: Int,
                openQuestions: Int, openQuestionForMe: Bool, canWrite: Bool) {
        self.key = key; self.kind = kind; self.taskID = taskID; self.title = title; self.lastMessage = lastMessage
        self.unread = unread; self.openQuestions = openQuestions; self.openQuestionForMe = openQuestionForMe; self.canWrite = canWrite
    }

    public static let projectKey = "project"
    public static func cardKey(_ taskID: UUID) -> String { "task:\(taskID.uuidString)" }
    public var taskIDFromKey: UUID? { key.hasPrefix("task:") ? UUID(uuidString: String(key.dropFirst(5))) : nil }
}

public struct ChatThreads: Codable, Sendable, Equatable {
    public let projectID: UUID
    public let role: ShareRole
    public let canWriteProjectChat: Bool
    public let canWriteCards: Bool
    public let unreadTotal: Int
    public let notifyProjectChat: Bool?
    /// The role the account has asked for and not yet received (`comment` or `edit`); nil without an open request.
    public let roleRequest: ShareRole?
    public let threads: [ChatThread]

    public init(projectID: UUID, role: ShareRole, canWriteProjectChat: Bool, canWriteCards: Bool, unreadTotal: Int, notifyProjectChat: Bool?,
                roleRequest: ShareRole? = nil, threads: [ChatThread]) {
        self.projectID = projectID; self.role = role; self.canWriteProjectChat = canWriteProjectChat; self.canWriteCards = canWriteCards
        self.unreadTotal = unreadTotal; self.notifyProjectChat = notifyProjectChat; self.roleRequest = roleRequest; self.threads = threads
    }
}

/// Answer of `chat/role-request`: the role asked for, missing without an open request.
public struct ChatRoleRequest: Codable, Sendable, Equatable {
    public let role: ShareRole?
    public init(role: ShareRole?) { self.role = role }
}

public struct ChatPrefs: Codable, Sendable, Equatable {
    public var notifyProjectChat: Bool
    public init(notifyProjectChat: Bool) { self.notifyProjectChat = notifyProjectChat }
}

public struct ChatForYouEntry: Codable, Sendable, Equatable, Identifiable {
    public enum Reason: String, Codable, Sendable { case mention, reply }
    public let projectID: UUID
    public let projectName: String
    public let key: String
    public let taskID: UUID?
    public let title: String
    public let unread: Int
    public let reason: Reason
    public let lastMessage: ChatMessagePreview?
    public var id: String { "\(projectID.uuidString)/\(key)" }
}

public struct ChatUnread: Codable, Sendable, Equatable {
    public struct Project: Codable, Sendable, Equatable { public let projectID: UUID; public let unread: Int }
    public let total: Int
    public let projects: [Project]
    public let forYou: [ChatForYouEntry]

    public func unread(forProject id: UUID) -> Int { projects.first { $0.projectID == id }?.unread ?? 0 }
}

public enum ChatThreadFilter: Sendable, Equatable {
    case all, unread
    /// "Nur neue": conversations with "n neu"; the project chat stays in the list.
    public func apply(_ threads: [ChatThread]) -> [ChatThread] {
        switch self {
        case .all: threads
        case .unread: threads.filter { $0.kind == .project || $0.unread > 0 }
        }
    }
}

/// One message in a conversation, whether it comes from a project comment or from a card comment.
public struct ChatMessage: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let authorID: UUID
    public let authorName: String?
    public let isAgent: Bool
    public let agentName: String?
    public let body: String
    public let createdAt: Date?
    /// Not nil: the entry of an upload (only on cards); `body` is the file name then, shown when the file is gone.
    public let files: [CommentAttachment]?

    public init(id: UUID, authorID: UUID, authorName: String?, isAgent: Bool, agentName: String?, body: String, createdAt: Date?,
                files: [CommentAttachment]? = nil) {
        self.id = id; self.authorID = authorID; self.authorName = authorName; self.isAgent = isAgent
        self.agentName = agentName; self.body = body; self.createdAt = createdAt; self.files = files
    }

    public init(_ c: ProjectComment) {
        self.init(id: c.id, authorID: c.authorID, authorName: c.authorName, isAgent: false, agentName: nil, body: c.body, createdAt: c.createdAt)
    }

    public init(_ c: Comment) {
        let label = c.authorLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(id: c.id, authorID: c.authorID, authorName: c.authorName, isAgent: c.isAgent,
                  agentName: label?.isEmpty == false ? label : nil, body: c.body, createdAt: c.createdAt,
                  files: c.isAttachment ? c.attachments ?? [] : nil)
    }

    /// An agent may write with the person's own token: the same `authorID` alone does not make it "you".
    public func sender(me: UUID?) -> CommentAuthor {
        if isAgent { return .agent(agentName) }
        return authorID == me ? .me : .person(authorName)
    }
}

// MARK: Wording (German, as in `de-chat.ts`)

public enum ChatWording {
    public static func newLabel(_ count: Int) -> String? { count > 0 ? "\(count) neu" : nil }

    public static func questionLabel(_ count: Int) -> String? {
        count <= 0 ? nil : count == 1 ? "1 Rückfrage offen" : "\(count) Rückfragen offen"
    }

    /// "Vaty: Danke, passt." / "Claude (Agent): …"; references are shown as `#Titel`.
    public static func lastLine(_ last: ChatMessagePreview?) -> String? {
        guard let last else { return nil }
        let who: String
        if last.authorKind == "agent" {
            let name = last.authorName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            who = name.isEmpty ? "Agent" : "\(name) (Agent)"
        } else {
            let name = last.authorName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            who = name.isEmpty ? "Jemand" : name
        }
        return "\(who): \(ChatRefs.plainText(last.body))"
    }

    /// What VoiceOver says for messages that arrived in an open conversation (`announceNew` of the PWA); nil for none
    /// or only own ones. An agent writing with the person's token is not the person and is announced.
    public static func announceNew(known: [ChatMessage], next: [ChatMessage], me: UUID?) -> String? {
        let seen = Set(known.map(\.id))
        let fresh = next.filter { !seen.contains($0.id) && $0.sender(me: me) != .me }
        guard let first = fresh.first else { return nil }
        if fresh.count > 1 { return "\(fresh.count) neue Nachrichten" }
        return "Neue Nachricht von \(askerName(type: first.isAgent ? "Agent" : "Person", label: first.agentName, name: first.isAgent ? nil : first.authorName))"
    }

    /// Who asked: people by name, everything else (run, integration) as "Name (Agent)".
    public static func askerName(type: String, label: String?, name: String?) -> String {
        let clean = { (v: String?) -> String? in
            let t = v?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return t.isEmpty ? nil : t
        }
        if type == "Person" { return clean(name) ?? clean(label) ?? "Jemand" }
        guard let n = clean(label) ?? clean(name) else { return "Agent" }
        return n.hasSuffix("(Agent)") ? n : "\(n) (Agent)"
    }

    /// "19:42" today, otherwise "04.12. 09:05".
    public static func clock(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.day, .month, .hour, .minute], from: date)
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        if calendar.isDate(date, inSameDayAs: now) { return hm }
        return String(format: "%02d.%02d. ", c.day ?? 0, c.month ?? 0) + hm
    }

    /// "Heute, 18:52", "Gestern, 16:05", "Mo., 30.11.": the web app's `chatTime`, shown on the iPhone.
    public static func webTime(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.day, .month, .hour, .minute, .weekday], from: date)
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day
        if days == 0 { return "Heute, " + hm }
        if days == 1 { return "Gestern, " + hm }
        return "\(["So.", "Mo.", "Di.", "Mi.", "Do.", "Fr.", "Sa."][(c.weekday ?? 1) - 1]), \(c.day ?? 0).\(c.month ?? 0)."
    }

    public static func sentHint(kind: ChatThread.Kind, time: String) -> String {
        kind == .card ? "Gesendet \(time) · Der Agent liest das bei seinem nächsten Schritt." : "Gesendet \(time)"
    }

    public static let questionNeedsRole = "Beantworten kann, wer die Rolle ‚Kommentieren‘ hat."
    public static let waiting = "Wartet auf Verbindung · wird von selbst gesendet"
    public static let offline = "Keine Verbindung. Du kannst weiterschreiben. Nachrichten werden gesendet, sobald du wieder online bist."

    /// Asking for a role (wording of the web app, `chat.roleRequest.*`).
    public static func roleAskLabel(_ role: ShareRole) -> String { "Rolle ‚\(roleName(role))‘ anfragen" }
    public static func roleAsked(_ role: ShareRole) -> String { "Angefragt: Rolle ‚\(roleName(role))‘. Die Verwaltung des Projekts sieht deine Anfrage." }
    public static let roleAskFailed = "Die Anfrage konnte nicht gesendet werden."
    /// 409 `role_already_granted`: nothing failed, the person has the role; the list is reloaded.
    public static let roleAlreadyGranted = "Diese Rolle hast du schon. Die Ansicht wird aktualisiert."
    private static func roleName(_ role: ShareRole) -> String { role == .edit ? "Bearbeiten" : "Kommentieren" }

    /// The role a blocked conversation asks for: "Kommentieren" at cards, "Bearbeiten" in the project chat; nil where writing is allowed.
    public static func roleAsk(_ thread: ChatThread) -> ShareRole? {
        if thread.canWrite { return nil }
        return thread.kind == .card ? .comment : .edit
    }

    /// "wartet auf deine Entscheidung" only for someone who may answer (role Kommentieren and up).
    public static func questionIsForMe(addressedToMe: Bool, canAnswer: Bool) -> Bool { addressedToMe && canAnswer }

    /// Why the field is not offered; nil = the person may write here.
    public static func readOnlyHint(role: ShareRole, thread: ChatThread) -> String? {
        if thread.canWrite { return nil }
        if thread.kind == .card { return "Du kannst hier mitlesen. Zum Schreiben an Karten brauchst du die Rolle ‚Kommentieren‘." }
        return role >= .comment
            ? "Im Projekt-Chat liest du mit. Hier schreibt, wer die Rolle ‚Bearbeiten‘ hat. In den Gesprächen an Karten kannst du weiterschreiben."
            : "Du kannst hier mitlesen. Zum Schreiben brauchst du die Rolle ‚Bearbeiten‘."
    }
}

// MARK: References `#[Titel](task:id)` and `@[Name](user:id)` in the plain message text

public enum ChatRefSegment: Sendable, Equatable {
    case text(String)
    case card(title: String, id: String)
    case user(name: String, id: String)
}

public struct ChatTrigger: Sendable, Equatable {
    public enum Kind: Sendable { case card, user }
    public let kind: Kind
    public let query: String
    /// Character offset of the `#` or `@`; the typed query runs to the end of the text.
    public let start: Int
}

public enum ChatRefs {
    private static let maxLabel = 120
    private static let maxQuery = 40
    // Label without brackets or line breaks: a broken or nested token never swallows the text around it.
    private static let token = try! NSRegularExpression(pattern: #"([#@])\[([^\[\]\n]{1,200})\]\((task|user):([A-Za-z0-9-]{8,64})\)"#)

    public static func parse(_ body: String) -> [ChatRefSegment] {
        let ns = body as NSString
        var out: [ChatRefSegment] = []
        var last = 0
        func text(to end: Int) { if end > last { out.append(.text(ns.substring(with: NSRange(location: last, length: end - last)))) } }
        for m in token.matches(in: body, range: NSRange(location: 0, length: ns.length)) {
            let mark = ns.substring(with: m.range(at: 1))
            let label = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            let type = ns.substring(with: m.range(at: 3))
            let id = ns.substring(with: m.range(at: 4))
            // `#` belongs to `task`, `@` to `user`; anything else stays text.
            if label.isEmpty || (mark == "#") != (type == "task") { continue }
            text(to: m.range.location)
            out.append(type == "task" ? .card(title: label, id: id) : .user(name: label, id: id))
            last = m.range.location + m.range.length
        }
        text(to: ns.length)
        return out
    }

    public static func hasReferences(_ body: String) -> Bool {
        parse(body).contains { if case .text = $0 { false } else { true } }
    }

    /// One line without tokens, for previews: `#Titel`, `@Name`.
    public static func plainText(_ body: String) -> String {
        parse(body).map { seg in
            switch seg {
            case .text(let t): t
            case .card(let title, _): "#\(title)"
            case .user(let name, _): "@\(name)"
            }
        }.joined()
    }

    private static func clean(_ label: String, fallback: String) -> String {
        let flat = label.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let cut = String(flat.prefix(maxLabel)).trimmingCharacters(in: .whitespaces)
        return cut.isEmpty ? fallback : cut
    }
    public static func cardToken(title: String, id: UUID) -> String { "#[\(clean(title, fallback: "Karte"))](task:\(id.uuidString))" }
    public static func userToken(name: String, id: UUID) -> String { "@[\(clean(name, fallback: "Person"))](user:\(id.uuidString))" }

    /// The `#` or `@` the end of the text is typing behind (at the start or after a blank, same line), or nil.
    /// `picked` are the shown forms of references already chosen (`shown`): a mark inside one of them is no trigger.
    public static func activeTrigger(in text: String, picked: Set<String> = []) -> ChatTrigger? {
        let chars = Array(text)
        let done = picked.isEmpty ? [] : pickedRanges(in: text, keys: picked)
        var i = chars.count - 1
        while i >= 0, chars.count - i <= maxQuery + 1 {
            let c = chars[i]
            if c == "\n" || "[]()".contains(c) { return nil }
            if c == "#" || c == "@" {
                if done.contains(where: { $0.contains(text.index(text.startIndex, offsetBy: i)) }) { return nil }
                if i > 0, !chars[i - 1].isWhitespace { return nil }
                return ChatTrigger(kind: c == "#" ? .card : .user, query: String(chars[(i + 1)...]), start: i)
            }
            i -= 1
        }
        return nil
    }

    // A picked reference is shown by its title only (`#Titel`, `@Name`); the composer keeps `shown -> token` and sends the token.

    /// How a picked reference reads in the field.
    public static func shown(_ kind: ChatTrigger.Kind, label: String) -> String {
        kind == .card ? "#" + clean(label, fallback: "Karte") : "@" + clean(label, fallback: "Person")
    }

    /// `shown`, or "… (2)", "… (3)" when another card with the same title is already in `picks`: the text decides the target.
    public static func uniqueShown(_ shown: String, token: String, in picks: [String: String]) -> String {
        var candidate = shown
        var n = 1
        while let other = picks[candidate], other != token { n += 1; candidate = "\(shown) (\(n))" }
        return candidate
    }

    /// The shown forms in `text` that stand alone (no letter or digit directly before or after); the longest win.
    private static func pickedRanges(in text: String, keys: Set<String>) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = []
        for key in keys.sorted(by: { $0.count > $1.count }) where !key.isEmpty {
            var from = text.startIndex
            while from < text.endIndex, let r = text.range(of: key, range: from..<text.endIndex) {
                from = text.index(after: r.lowerBound)
                // Standing alone: no letter or digit touches it, so "#Titel?", "(#Titel)" and "„#Titel“" still count.
                func joins(_ c: Character) -> Bool { c.isLetter || c.isNumber }
                let startsClean = r.lowerBound == text.startIndex || !joins(text[text.index(before: r.lowerBound)])
                let endsClean = r.upperBound == text.endIndex || !joins(text[r.upperBound])
                if startsClean, endsClean, !found.contains(where: { $0.overlaps(r) }) { found.append(r) }
            }
        }
        return found
    }

    /// The text to send: every shown reference that is still intact becomes its token.
    public static func expand(_ text: String, picks: [String: String]) -> String {
        var out = text
        for r in pickedRanges(in: text, keys: Set(picks.keys)).sorted(by: { $0.lowerBound > $1.lowerBound }) {
            if let token = picks[String(text[r])] { out.replaceSubrange(r, with: token) }
        }
        return out
    }

    /// The reverse, for a text that comes back into the field (a send that failed): tokens by title, with their picks.
    public static func collapse(_ body: String) -> (text: String, picks: [String: String]) {
        var picks: [String: String] = [:]
        var text = ""
        for seg in parse(body) {
            switch seg {
            case .text(let t): text += t
            case .card(let title, let id):
                let token = "#[\(title)](task:\(id))"
                let shown = uniqueShown(shown(.card, label: title), token: token, in: picks); picks[shown] = token; text += shown
            case .user(let name, let id):
                let token = "@[\(name)](user:\(id))"
                let shown = uniqueShown(shown(.user, label: name), token: token, in: picks); picks[shown] = token; text += shown
            }
        }
        return (text, picks)
    }

    /// Replaces `#query` or `@query` by the token and one blank.
    public static func applyPick(to text: String, trigger: ChatTrigger, token: String) -> String {
        String(text.prefix(trigger.start)) + token + " "
    }

    private static func matches(_ value: String, _ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || value.localizedCaseInsensitiveContains(q)
    }
    public static func filterCards<T>(_ items: [T], query: String, title: (T) -> String, limit: Int = 8) -> [T] {
        Array(items.filter { matches(title($0), query) }.prefix(limit))
    }
}

// MARK: Calls

extension APIClient {
    private func chatPath(_ projectID: UUID, _ tail: String) -> String { "v1/projects/\(projectID.uuidString.lowercased())/chat/\(tail)" }

    /// Project chat first, then card conversations, newest first.
    public func chatThreads(projectID: UUID, unreadOnly: Bool = false) async throws -> ChatThreads {
        try await send("GET", chatPath(projectID, "threads"), query: unreadOnly ? [URLQueryItem(name: "unreadOnly", value: "true")] : [])
    }

    /// Sets the read state of the own account to now.
    public func markChatRead(projectID: UUID, key: String) async throws {
        // The key keeps its colon (`task:<id>`): the server does not decode `%3A` in this path segment (found in the live run).
        try await sendNoContent("POST", chatPath(projectID, "threads/\(key)/read"))
    }

    public func chatPrefs(projectID: UUID) async throws -> ChatPrefs { try await send("GET", chatPath(projectID, "prefs")) }

    public func setChatPrefs(projectID: UUID, _ prefs: ChatPrefs) async throws -> ChatPrefs {
        try await send("PUT", chatPath(projectID, "prefs"), body: prefs)
    }

    /// Asks for the role "Kommentieren" or "Bearbeiten"; the answer names the open request (409 `role_already_granted` when the role is there).
    @discardableResult
    public func requestChatRole(projectID: UUID, role: ShareRole) async throws -> ChatRoleRequest {
        struct Body: Encodable { let role: String }
        return try await send("POST", chatPath(projectID, "role-request"), body: Body(role: role.rawValue))
    }

    /// The own open role request in this project, if any.
    public func chatRoleRequest(projectID: UUID) async throws -> ChatRoleRequest { try await send("GET", chatPath(projectID, "role-request")) }

    /// "n neu" over all readable projects.
    public func chatUnread() async throws -> ChatUnread { try await send("GET", "v1/me/chat/unread") }
}
