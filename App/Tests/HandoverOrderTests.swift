import SwiftUI
import XCTest
import TodoCore
@testable import TodoApp

/// Card 8D1C2B07: the visible gap above that line equals the gap below it.
/// Card 5541A382: in "Für mich" and on the card, "Weitergeben" sits between the text of a question or review and its
/// answer controls (like the PWA's `QuestionAnswer.svelte` and `ReviewDecision.svelte`). The real SwiftUI views are laid
/// out in a window off screen; the positions come from the accessibility tree. Pictures are attached to the result.
@MainActor
final class HandoverOrderTests: XCTestCase {
    private var app: AppModel!
    private let me = UUID(), anna = UUID(), pid = UUID(), tid = UUID(), qid = UUID(), rid = UUID()

    override func setUp() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ForMeProtocol.self]
        app = AppModel(session: URLSession(configuration: config), tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.serverURL = "https://order.invalid"
        app.user = try decode(User.self, #"{"id":"\#(me)","displayName":"Bert","isAdmin":false}"#)
        let visibility = #"{"projectID":"\#(pid)","role":"edit","canTransferOwnership":false,"canDelete":false,"canManageTeam":false,"canStartAgent":false,"inherits":false,"userID":"\#(me)"}"#
        let people = #"[{"userID":"\#(me)","displayName":"Bert","assignableTo":["task","question","review"],"isMe":true},{"userID":"\#(anna)","displayName":"Anna","assignableTo":["task","question","review"],"isMe":false}]"#
        let forMe = #"{"generatedAt":"2026-11-29T00:00:00Z","tasks":[],"questions":[\#(question)],"reviews":[\#(review)],"truncated":false}"#
        ForMeProtocol.handler = { request in
            let path = request.url!.path
            if path.hasSuffix("/for-me") { return (200, forMe) }
            if path.hasSuffix("/visibility") { return (200, visibility) }
            if path.hasSuffix("/assignees") { return (200, people) }
            return (404, "{}")
        }
        await app.directory.load(pid, app)
        XCTAssertTrue(app.directory.mayAssign(pid), "the people to hand over to are loaded")
    }

    override func tearDown() async throws { ForMeProtocol.handler = nil }

    private var question: String {
        #"{"id":"\#(qid)","taskID":"\#(tid)","projectID":"\#(pid)","askedByType":"Person","askedByLabel":"Anna","createdAt":"2026-11-29T00:00:00Z","prompt":"Soll Lavendel ins Beet?","options":["Ja","Nein"],"blocking":false,"state":"open","version":1,"assigneeID":"\#(me)","assigneeName":"Bert"}"#
    }
    private var review: String {
        #"{"id":"\#(rid)","taskID":"\#(tid)","projectID":"\#(pid)","requestedByType":"Person","requestedByLabel":"Anna","createdAt":"2026-11-29T00:00:00Z","summary":"Der Zaun ist gestrichen.","state":"pending","version":1,"reviewerID":"\#(me)","assigneeName":"Bert","variants":[]}"#
    }

    func testForMePutsHandoverBetweenTextAndAnswerControls() async throws {
        let model = ForMeModel()
        await model.load(app)
        XCTAssertEqual(model.phase, .content)
        try await check("fuer-mich", ForMeSection(model: model, roleAsks: RoleAskModel(), changed: {}))
    }

    func testCardPutsHandoverBetweenTextAndAnswerControls() async throws {
        let context = try decode(TaskContext.self, """
        {"task":{"id":"\(tid)","projectID":"\(pid)","title":"Beet planen","description":"","status":"open","version":1},"projectID":"\(pid)",
         "workflow":{"taskID":"\(tid)","kind":"task","isFeature":false},
         "progress":{"percent":0,"source":"none","subtasksDone":0,"subtasksTotal":0,"criteriaDone":0,"criteriaTotal":0},
         "progressNotes":[],"criteria":[],"subtasks":[],"comments":[],"questions":[\(question)],"review":\(review),"builds":[]}
        """)
        try await check("karte", AgentContextCard(context: context, busy: false, onAnswer: { _, _ in }, onDecide: { _, _ in }))
    }

    // MARK: Helpers

    private func check(_ name: String, _ view: some View) async throws {
        for dark in [false, true] {
            let host = NSHostingView(rootView: ScrollView { view.padding(Space.l) }.background(Color.canvas)
                .environment(app).frame(width: 520, height: 1100))
            let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 520, height: 1100),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            // SwiftUI builds its accessibility tree only for an assistive client and a window that is in the window list
            // (this one stays off screen, behind everything).
            NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
            window.orderBack(nil)
            var elements: [Element] = []
            for _ in 0..<50 {
                host.layoutSubtreeIfNeeded()
                elements = Self.elements(host)
                if elements.contains(where: { $0.identifier == "assign.handover.\(rid.uuidString)" }) { break }
                try await Task.sleep(for: .milliseconds(100))
            }
            try await Task.sleep(for: .milliseconds(300))
            host.layoutSubtreeIfNeeded()
            elements = Self.elements(host)
            let rep = try attach(host, "\(name)-\(dark ? "dunkel" : "hell")")

            let accept = String(localized: "cc.review.accept")
            for (id, text, control) in [(qid, "Soll Lavendel ins Beet?", "Ja"), (rid, "Der Zaun ist gestrichen.", accept)] {
                let prompt = try find(elements, "text \(text)") { $0.texts.contains(text) }
                let handover = try find(elements, "Weitergeben of \(text)") { $0.identifier == "assign.handover.\(id.uuidString)" }
                let answer = try find(elements, "control \(control)") { $0.texts.contains(control) }
                // AppKit screen coordinates grow upwards.
                XCTAssertLessThanOrEqual(handover.frame.maxY, prompt.frame.minY + 1, "\(name) \(text): Weitergeben below the text \(handover.frame) \(prompt.frame)")
                XCTAssertGreaterThanOrEqual(handover.frame.minY, answer.frame.maxY - 1, "\(name) \(text): Weitergeben above \(control) \(handover.frame) \(answer.frame)")
                let line = try find(elements, "line of \(text)") { $0.identifier == "assign.line.\(id.uuidString)" }
                // The same frames inside the picture, y downwards.
                func inPicture(_ f: NSRect) -> CGRect { CGRect(x: f.minX - window.frame.minX, y: window.frame.maxY - f.maxY, width: f.width, height: f.height) }
                let person = inPicture(line.frame), menu = inPicture(handover.frame), button = inPicture(answer.frame)
                let image = try XCTUnwrap(rep.cgImage)
                let gaps = try XCTUnwrap(inkGaps(in: image, scale: CGFloat(image.width) / host.bounds.width, columns: person.minX...menu.maxX,
                                                 textColumns: person.minX...(host.bounds.width - person.minX), background: person.minX - 6, row: min(person.minY, menu.minY)...max(person.maxY, menu.maxY),
                                                 controlTop: button.minY), "\(name) \(text): ink found")
                print("GAP mac \(name) \(text) \(dark ? "dunkel" : "hell"): above \(gaps.above) below \(gaps.below)")
                XCTAssertEqual(gaps.above, gaps.below, accuracy: 1.5, "\(name) \(text): gap above \(gaps.above), below \(gaps.below)")
            }
            window.close()
        }
    }

    private struct Element { let identifier: String; let texts: [String]; let frame: NSRect }

    private func find(_ elements: [Element], _ what: String, _ match: (Element) -> Bool) throws -> Element {
        try XCTUnwrap(elements.first { !$0.frame.isEmpty && match($0) },
                      "\(what) not found in \(elements.map { "\($0.identifier)|\($0.texts)" })")
    }

    private static func elements(_ root: NSObject) -> [Element] {
        var found: [Element] = []
        func walk(_ object: NSObject, _ depth: Int) {
            guard depth < 30 else { return }
            func get(_ name: String) -> Any? { object.responds(to: Selector((name))) ? object.perform(Selector((name)))?.takeUnretainedValue() : nil }
            if let element = object as? NSAccessibilityElementProtocol {
                let texts = ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { get($0) as? String }
                found.append(Element(identifier: get("accessibilityIdentifier") as? String ?? "", texts: texts, frame: element.accessibilityFrame()))
            }
            for child in (get("accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found
    }

    private func attach(_ view: NSView, _ name: String) throws -> NSBitmapImageRep {
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds), "no picture")
        view.cacheDisplay(in: view.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]), "no picture")
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return rep
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(json.utf8))
    }
}
