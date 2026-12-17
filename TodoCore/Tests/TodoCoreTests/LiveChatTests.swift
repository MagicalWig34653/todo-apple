import XCTest
@testable import TodoCore

/// Baukarte 10a, Apple-Teil, Ende zu Ende gegen einen echten Server (übersprungen ohne `TODO_LIVE_BASE_URL`; Server ab PWA-PR #114,
/// Kopf 1b457533, frische Datenbank). Alice (Admin, Eigentümerin) und Bob teilen ein Projekt; Bob bekommt nacheinander die Rollen
/// `read`, `comment`, `edit`. Geprüft wird, was der Reiter „Chat“ der App tut: Liste, „n neu“, Gelesen-Stand, Rollen, Verweise.
final class LiveChatTests: XCTestCase {
    func testChatTabAgainstTheServer() async throws {
        let f = try await LiveEtappe2Tests().fixture()
        let alice = f.admin, bob = f.bob
        let project = try await alice.createProject(name: "Chat \(f.suffix)")
        let card = try await alice.createTask(projectID: project.id, title: "Akzentfarbe \(f.suffix)")
        _ = try await alice.setGrant(projectID: project.id, principalType: .person, principalID: f.bobUser.id, role: .read)

        // Read role: sees the project chat, may not write; a card conversation is read-only too.
        var seen = try await bob.chatThreads(projectID: project.id)
        XCTAssertEqual(seen.role, .read)
        XCTAssertFalse(seen.canWriteProjectChat)
        XCTAssertEqual(seen.threads.first?.key, ChatThread.projectKey, "the project chat comes first")
        XCTAssertEqual(seen.threads.first?.title, project.name)
        XCTAssertEqual(seen.threads.first?.canWrite, false)
        XCTAssertEqual(seen.unreadTotal, 0)
        do { _ = try await bob.addProjectComment(project.id, body: "darf ich nicht"); XCTFail("read role wrote into the project chat") } catch {}

        // Alice writes: "2 neu" for Bob (project chat + card), none for herself.
        let mention = "Hallo \(ChatRefs.userToken(name: f.bobUser.displayName, id: f.bobUser.id)), siehe \(ChatRefs.cardToken(title: card.title, id: card.id))"
        _ = try await alice.addProjectComment(project.id, body: mention)
        _ = try await alice.addComment(taskID: card.id, body: "Ist angelegt.")
        let aliceView = try await alice.chatThreads(projectID: project.id)
        XCTAssertEqual(aliceView.unreadTotal, 0, "own messages never count")

        // Bob (read): sees both conversations as "n neu", can read the text; the token stays in the plain text for agents.
        seen = try await bob.chatThreads(projectID: project.id)
        XCTAssertEqual(seen.unreadTotal, 2)
        let projectThread = try XCTUnwrap(seen.threads.first { $0.kind == .project })
        let cardThread = try XCTUnwrap(seen.threads.first { $0.taskID == card.id })
        XCTAssertEqual(projectThread.unread, 1)
        XCTAssertEqual(cardThread.unread, 1)
        XCTAssertEqual(cardThread.key, ChatThread.cardKey(card.id))
        XCTAssertEqual(cardThread.title, card.title)
        XCTAssertEqual(ChatWording.lastLine(projectThread.lastMessage), "\(f.adminUser.displayName): Hallo @\(f.bobUser.displayName), siehe #\(card.title)")
        XCTAssertEqual(ChatThreadFilter.unread.apply(seen.threads).count, 2)
        let messages = try await bob.projectComments(project.id).map(ChatMessage.init)
        let named = ChatRefs.parse(try XCTUnwrap(messages.last).body).compactMap { seg -> String? in
            if case .user(_, let id) = seg { return id } else { return nil }
        }
        XCTAssertEqual(named.map { $0.lowercased() }, [f.bobUser.id.uuidString.lowercased()], "the server hands the token back as written")
        let unread = try await bob.chatUnread()
        XCTAssertEqual(unread.unread(forProject: project.id), 2)
        // Card E98B659A: Bob may read the shared card, not one in a project of Alice's alone, and an unknown id neither.
        let hidden = try await alice.createTask(projectID: try await alice.createProject(name: "Nur Alice \(f.suffix)").id, title: "Geheim")
        let readable = await bob.mayReadCard(taskID: card.id), refused = await bob.mayReadCard(taskID: hidden.id)
        let unknown = await bob.mayReadCard(taskID: UUID())
        XCTAssertEqual(readable, true)
        XCTAssertEqual(refused, false)
        XCTAssertEqual(unknown, false)
        // Card BD823DC0: what arrived since Bob looked is what gets announced.
        XCTAssertEqual(ChatWording.announceNew(known: [], next: messages, me: f.bobUser.id), "Neue Nachricht von \(f.adminUser.displayName)")
        XCTAssertNil(ChatWording.announceNew(known: messages, next: messages, me: f.bobUser.id))

        // Reading a conversation sets the read state of Bob's account only.
        try await bob.markChatRead(projectID: project.id, key: cardThread.key)
        seen = try await bob.chatThreads(projectID: project.id)
        XCTAssertEqual(seen.unreadTotal, 1)
        XCTAssertEqual(seen.threads.first { $0.key == cardThread.key }?.unread, 0)
        XCTAssertEqual(seen.threads.first { $0.kind == .project }?.unread, 1)
        XCTAssertEqual(ChatThreadFilter.unread.apply(seen.threads).map(\.key), [ChatThread.projectKey], "only the project chat is left")
        try await bob.markChatRead(projectID: project.id, key: ChatThread.projectKey)
        let v1 = try await bob.chatThreads(projectID: project.id).unreadTotal
        XCTAssertEqual(v1, 0)
        let v2 = try await alice.chatThreads(projectID: project.id).unreadTotal
        XCTAssertEqual(v2, 0)

        // Role request (PWA PR #117): a reader asks, the server reports the open request in the list; asking again replaces it; a granted role is a 409.
        XCTAssertNil(seen.roleRequest)
        let first = try await bob.requestChatRole(projectID: project.id, role: .edit)
        XCTAssertEqual(first.role, .edit)
        seen = try await bob.chatThreads(projectID: project.id)
        XCTAssertEqual(seen.roleRequest, .edit)
        let replaced = try await bob.requestChatRole(projectID: project.id, role: .comment)
        XCTAssertEqual(replaced.role, .comment)
        let afterReplace = try await bob.chatThreads(projectID: project.id).roleRequest
        XCTAssertEqual(afterReplace, .comment)
        do { _ = try await bob.requestChatRole(projectID: project.id, role: .read); XCTFail("read cannot be asked for") } catch {}

        // Role "comment": card conversations yes, project chat only reading (ADR 0050).
        _ = try await alice.setGrant(projectID: project.id, principalType: .person, principalID: f.bobUser.id, role: .comment)
        seen = try await bob.chatThreads(projectID: project.id)
        XCTAssertNil(seen.roleRequest, "granted: the request is answered")
        do { _ = try await bob.requestChatRole(projectID: project.id, role: .comment); XCTFail("role already granted") } catch APIError.conflict {} catch {}
        XCTAssertFalse(seen.canWriteProjectChat)
        XCTAssertTrue(seen.canWriteCards)
        XCTAssertEqual(seen.threads.first { $0.kind == .project }?.canWrite, false)
        XCTAssertEqual(seen.threads.first { $0.kind == .card }?.canWrite, true)
        XCTAssertEqual(ChatWording.readOnlyHint(role: seen.role, thread: seen.threads[0])?.hasPrefix("Im Projekt-Chat liest du mit."), true)
        _ = try await bob.addComment(taskID: card.id, body: "Danke, passt.")
        do { _ = try await bob.addProjectComment(project.id, body: "darf ich noch nicht"); XCTFail("comment role wrote into the project chat") } catch {}

        // Role "edit": writes into the project chat; Alice then sees it as new, Bob does not.
        _ = try await alice.setGrant(projectID: project.id, principalType: .person, principalID: f.bobUser.id, role: .edit)
        seen = try await bob.chatThreads(projectID: project.id)
        XCTAssertTrue(seen.canWriteProjectChat)
        XCTAssertEqual(seen.threads.first { $0.kind == .project }?.canWrite, true)
        XCTAssertNil(ChatWording.readOnlyHint(role: seen.role, thread: seen.threads[0]))
        _ = try await bob.addProjectComment(project.id, body: "Jetzt darf ich.")
        let aliceAfter = try await alice.chatThreads(projectID: project.id)
        XCTAssertEqual(aliceAfter.threads.first { $0.kind == .project }?.unread, 1)
        let v3 = try await bob.chatThreads(projectID: project.id).threads.first { $0.kind == .project }?.unread
        XCTAssertEqual(v3, 0)

        // Notification setting: off by default, own account only.
        let v4 = try await bob.chatPrefs(projectID: project.id).notifyProjectChat
        XCTAssertFalse(v4)
        let v5 = try await bob.setChatPrefs(projectID: project.id, ChatPrefs(notifyProjectChat: true)).notifyProjectChat
        XCTAssertTrue(v5)
        let v6 = try await bob.chatPrefs(projectID: project.id).notifyProjectChat
        XCTAssertTrue(v6)
        let v7 = try await alice.chatPrefs(projectID: project.id).notifyProjectChat
        XCTAssertFalse(v7)

        // A foreign project is invisible.
        let other = try await alice.createProject(name: "Privat \(f.suffix)")
        do { _ = try await bob.chatThreads(projectID: other.id); XCTFail("foreign project chat is visible") } catch APIError.notFound {} catch {}
    }
}
