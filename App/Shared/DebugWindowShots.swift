#if DEBUG && os(macOS)
import AppKit
import SwiftUI
import TodoCore

/// `TODO_DEBUG_WINDOW_SHOTS=<dir>` (macOS, Debug only; card A6B0D5E3): looks at the REAL main window without showing it.
/// The app runs with activation policy `.prohibited` (`AppDelegate`), so nothing is activated and nothing appears on the
/// desktop. The window is a real `NSWindow` (titled, resizable, unified toolbar) with `NSHostingController(rootView: RootView())`,
/// the same root as the `WindowGroup`, but never ordered front. Sidebar rows are selected through the real AppKit outline view
/// (`selectRowIndexes`, the path a mouse click takes), then the window frame view is rendered to a PNG per screen and colour
/// scheme. `report.json` records what the run proves (policy, not active, not on screen) and what each shot shows.
/// Driven by `scripts/mac-window-e2e.sh`, checked by `scripts/verify-mac-window.py`.
/// A normal `NSWindow` that AppKit may not move back onto a screen when it is ordered in.
private final class OffscreenWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor
enum DebugWindowShots {
    static var dir: String? { ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SHOTS"] }

    private struct Step {
        let key: String
        /// Sidebar entry and its row offset from "Für dich" in the outline view; nil = not a sidebar row (reached through the model).
        let item: SidebarItem?
        let offset: Int?
        let prepare: (AppModel) async -> Void
    }

    private static let steps: [Step] = [
        // Offsets follow the sidebar of the rebuild (step 1): Für dich, Aufgaben, Projekte, Suche.
        Step(key: "feed", item: .feed, offset: 0) { $0.selection = .feed },
        Step(key: "tasks", item: .tasks, offset: 1) { $0.selection = .tasks },
        Step(key: "projects", item: .projects, offset: 2) { $0.selection = .projects },
        Step(key: "search", item: .search, offset: 3) { $0.selection = .search },
        Step(key: "commandcenter", item: nil, offset: nil) { $0.selection = .commandCenter },
        Step(key: "upnext", item: nil, offset: nil) { m in m.planMode = .list; m.planSection = .upNext; m.selection = .tasks },
        Step(key: "calendar", item: nil, offset: nil) { m in m.selection = .calendar },
        Step(key: "project", item: nil, offset: nil) { m in
            if let p = m.tree.first?.project { m.selectedProjectID = p.id }
        },
        Step(key: "task", item: nil, offset: nil) { m in
            if let p = m.tree.first?.project { m.selectedProjectID = p.id }
            try? await Task.sleep(for: .milliseconds(500))
            if let t = m.tasks.first(where: { $0.projectID == m.selectedProjectID }) ?? m.tasks.first { m.path = [t] }
        },
        // Card BE8064D1 (review files on the Mac): the task "Angebot Küche" of LiveReviewFilesTests.testSeedReviewFiles; run with
        // TODO_DEBUG_WINDOW_ONLY=reviewfiles and VERIFY_SCREENS=reviewfiles (scripts/mac-window-e2e.sh --review-files).
        Step(key: "reviewfiles", item: nil, offset: nil) { m in
            m.path = []; m.selection = .search
            try? await Task.sleep(for: .milliseconds(500))
            if let p = m.projects.first(where: { $0.name == "Küche" }) { m.selectedProjectID = p.id }
            try? await Task.sleep(for: .seconds(1))
            if let t = m.tasks.first(where: { $0.title == "Angebot Küche" }) { m.path = [t] }
            try? await Task.sleep(for: .seconds(3))
        },
        // Card 9D7426AB (tab Chat); seed TODO_LIVE_SEED_CHAT, run with TODO_DEBUG_WINDOW_ONLY=chat and TODO_DEBUG_PROJECT_TAB=chat
        Step(key: "chat", item: nil, offset: nil) { m in
            m.path = []; m.selection = .search
            try? await Task.sleep(for: .milliseconds(500))
            if let p = m.projects.first(where: { $0.name == "Todolino" }) { m.selectedProjectID = p.id }
            try? await Task.sleep(for: .seconds(2))
        },
        // Chat 10b App: the assistant as right column; run with TODO_DEBUG_WINDOW_ONLY=assistant and E2E_ASSISTANT_RUNNER.
        Step(key: "assistant", item: nil, offset: nil) { m in
            m.path = []; m.selection = .search
            try? await Task.sleep(for: .milliseconds(500))
            if let p = m.projects.first(where: { $0.name == "Todolino" }) { m.selectedProjectID = p.id }
            try? await Task.sleep(for: .seconds(1))
            m.assistant.open()
            for _ in 0..<100 where !m.assistant.started { try? await Task.sleep(for: .milliseconds(100)) }
            if m.assistant.messages?.isEmpty == true { m.assistant.send("Was ist bei diesem Projekt noch offen?", context: m.assistantViewContext, m) }
            for _ in 0..<300 where m.assistant.messages?.contains(where: { $0.role == .assistant }) != true { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .seconds(1))
        },
        // Card F5347950: a Markdown answer of the runner.
        Step(key: "assistant-markdown", item: nil, offset: nil) { m in
            await openAssistant(m, ask: "Zeig mir die Woche als Markdown", until: { $0.role == .assistant })
        },
        // The other states of the column; "assistant-aus" needs E2E_ASSISTANT_RUNNER_OFF=1.
        Step(key: "assistant-leer", item: nil, offset: nil) { m in await openAssistant(m) },
        Step(key: "assistant-fehler", item: nil, offset: nil) { m in
            await openAssistant(m, ask: "Das geht nie", until: { if case .failed = $0.notice { true } else { false } })
        },
        // Chat 10c: comment (proposed, changed, lost send, discarded), order (wrong card, corrected, sent, withdrawn), no right.
        Step(key: "assistant-kommentar", item: nil, offset: nil) { m in await openAssistant(m, ask: commentQuestion, until: { $0.action?.state == .proposed }) },
        Step(key: "assistant-aendern", item: nil, offset: nil) { m in
            await onProposal(m) { m.assistant.actionDrafts[$0.id] = "Ich prüfe die Farben am Montag ab 14 Uhr." }
        },
        // The picture of the lost send: the message the model sets on a transport error (the real way is covered by the iOS UI test).
        Step(key: "assistant-sendefehler", item: nil, offset: nil) { m in
            await onProposal(m) { m.assistant.actionErrors[$0.id] = String(localized: "assistant.action.failed") }
        },
        Step(key: "assistant-verworfen", item: nil, offset: nil) { m in
            await onProposal(m) { m.assistant.actionDrafts[$0.id] = nil; m.assistant.actionErrors[$0.id] = nil; await m.assistant.perform(.discard, on: $0, m) }
        },
        Step(key: "assistant-andere-karte", item: nil, offset: nil) { m in
            await openAssistant(m, ask: orderQuestion, until: { $0.action?.state == .proposed })
            await onProposal(m) { m.assistant.pickingAction = $0.id }
        },
        Step(key: "assistant-auftrag", item: nil, offset: nil) { m in
            await onProposal(m) { proposal in
                guard let projectID = proposal.action?.projectID,
                      let card = try? await m.client?.tasks(projectID: projectID).first(where: { $0.title == "Chat sichtbar machen" }) else { return }
                await m.assistant.retarget(proposal, to: card.id, m)
            }
        },
        Step(key: "assistant-auftrag-gesendet", item: nil, offset: nil) { m in await onProposal(m) { await m.assistant.perform(.send, on: $0, m) } },
        Step(key: "assistant-zurueckgezogen", item: nil, offset: nil) { m in
            if let sent = m.assistant.messages?.last(where: { $0.action?.state == .sent }) { await m.assistant.perform(.withdraw, on: sent, m) }
            try? await Task.sleep(for: .seconds(1))
        },
        // The picture of an account that may only read: the same proposal with `canSend` false (server and iOS UI test cover the right).
        Step(key: "assistant-ohne-recht", item: nil, offset: nil) { m in
            await openAssistant(m, ask: commentQuestion, until: { $0.action?.state == .proposed })
            await onProposal(m) { proposal in
                guard let a = proposal.action, let projectID = a.projectID,
                      let data = try? JSONSerialization.data(withJSONObject: ["kind": a.kind.rawValue, "state": "proposed", "text": a.text,
                          "taskID": a.taskID.uuidString, "taskTitle": a.taskTitle, "projectID": projectID.uuidString,
                          "projectName": a.projectName ?? "", "canSend": false]),
                      let denied = try? JSONDecoder().decode(AssistantAction.self, from: data) else { return }
                m.assistant.debugFrozen = true
                m.assistant.messages = m.assistant.messages?.map { x in
                    x.id != proposal.id ? x : AssistantMessage(id: x.id, conversationID: x.conversationID, role: x.role, text: x.text, createdAt: x.createdAt,
                        state: x.state, waitReason: x.waitReason, retryAt: x.retryAt, progress: x.progress, error: x.error, sources: x.sources, action: denied)
                }
            }
        },
        Step(key: "assistant-gespraeche", item: nil, offset: nil) { m in
            await openAssistant(m)
            m.assistant.showsHistory = true
            await m.assistant.loadConversations(m)
            try? await Task.sleep(for: .seconds(1))
        },
        Step(key: "assistant-arbeitet", item: nil, offset: nil) { m in
            await openAssistant(m, ask: "Bitte langsam alles prüfen", until: { if case .working = $0.notice { true } else { false } })
        },
        Step(key: "assistant-aus", item: nil, offset: nil) { m in
            await openAssistant(m, ask: "Was ist bei diesem Projekt noch offen?", until: { $0.notice == .runnerOffline })
        },
        Step(key: "account", item: nil, offset: nil) { $0.selection = .account },
        // Card 5483B935 (filter of the project overview); run with TODO_DEBUG_WINDOW_ONLY=ueberblick,ueberblick-leer
        Step(key: "ueberblick", item: nil, offset: nil) { m in await overview(m, OverviewFilter(status: "open")) },
        Step(key: "ueberblick-leer", item: nil, offset: nil) { m in await overview(m, OverviewFilter(due: .today, text: "gibt es nicht")) },
    ]

    private static func overview(_ m: AppModel, _ filter: OverviewFilter) async {
        guard let p = m.projects.first(where: { $0.name == "Website-Relaunch" }) ?? m.tree.first?.project else { return }
        m.path = []; m.overviewFilters[p.id] = filter; m.selection = .projectCommandCenter(p.id)
        try? await Task.sleep(for: .seconds(2))
    }

    /// A new conversation in the column of the project "Todolino"; with a question it waits until its message matches.
    private static func openAssistant(_ m: AppModel, ask: String? = nil, until: ((AssistantMessage) -> Bool)? = nil) async {
        m.path = []; m.selection = .search
        try? await Task.sleep(for: .milliseconds(500))
        if let p = m.projects.first(where: { $0.name == "Todolino" }) { m.selectedProjectID = p.id }
        try? await Task.sleep(for: .seconds(1))
        if !m.assistant.isOpen { m.assistant.open() }
        for _ in 0..<100 where !m.assistant.started { try? await Task.sleep(for: .milliseconds(100)) }
        m.assistant.show(nil)
        if let ask, let until {
            m.assistant.send(ask, context: m.assistantViewContext, m)
            for _ in 0..<600 where m.assistant.messages?.contains(where: until) != true { try? await Task.sleep(for: .milliseconds(100)) }
        }
        try? await Task.sleep(for: .seconds(1))
    }

    private static let commentQuestion = "Schreib an die Karte, dass ich die Farben am Montag prüfe."
    private static let orderQuestion = "Gib dem Brain den Auftrag, die Mockups fürs Handy zu ergänzen."

    /// The newest open proposal of the conversation, then a moment to draw.
    private static func onProposal(_ m: AppModel, _ body: (AssistantMessage) async -> Void) async {
        if let proposal = m.assistant.messages?.last(where: { $0.action?.state == .proposed }) { await body(proposal) }
        try? await Task.sleep(for: .seconds(1))
    }

    /// `TODO_DEBUG_WINDOW_ONLY=a,b`: only these steps.
    private static var activeSteps: [Step] {
        guard let only = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_ONLY"] else { return steps.filter { !$0.key.hasPrefix("assistant") && !$0.key.hasPrefix("ueberblick") && $0.key != "reviewfiles" } }
        let keys = only.split(separator: ",").map(String.init)
        return steps.filter { keys.contains($0.key) }
    }

    private static var started = false

    static func run(model: AppModel) async {
        // The harness window hosts its own `RootView`, whose `.task` calls `start()` again: only the first run drives the window.
        guard let dir, !started else { return }
        started = true
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        // Card 5B57CF02: the link todolino://frage/<id>. COLD=1 hands it over before sign-in (app started by the link).
        let link = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_LINK"].flatMap(URL.init(string:))
        let cold = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_LINK_COLD"] == "1"
        if let link, cold { model.openExternal(link) }
        // A cold start by a notification tap: the window is there from the start, as the `WindowGroup`'s is.
        let coldPush = ProcessInfo.processInfo.environment["TODO_DEBUG_COLD_PUSH"] != nil
        if !coldPush {
            for _ in 0..<150 where model.phase != .signedIn { try? await Task.sleep(for: .milliseconds(100)) }
            guard model.phase == .signedIn else { fputs("window shots: not signed in\n", stderr); exit(3) }
            await model.reload()
            await model.reloadTeams()
        }

        let size = CGSize(width: 1280, height: 820)
        // TODO_DEBUG_WINDOW_ACTIVE=1: draw the controls as in a window the user works in. The never-key offscreen window otherwise
        // renders them in the inactive style (grey "Wählen", "Fertig", "Assistent"), which is not what the running app looks like.
        let active = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_ACTIVE"] == "1"
        let root = RootView().environment(model).environment(\.controlActiveState, active ? .key : .inactive).frame(width: size.width, height: size.height)
        let controller = NSHostingController(rootView: root)
        let window = OffscreenWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.contentViewController = controller
        window.isReleasedWhenClosed = false
        window.alphaValue = CGFloat(Double(ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_ALPHA"] ?? "") ?? 1)
        window.ignoresMouseEvents = true
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000)) // belt and braces: even if shown it would be off every screen
        // AppKit lays out and renders a window's views only while the window is in the window list. Ordered back, fully transparent,
        // mouse-transparent, far outside every screen (see `OffscreenWindow`), in an app that cannot be activated or show windows.
        window.orderBack(nil)
        window.makeKey()

        if let link {
            await runLink(link, cold: cold, model: model, window: window, out: out)
            exit(0)
        }

        if coldPush {
            await runColdPush(model: model, window: window, out: out)
            exit(0)
        }

        if let file = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_PUSHES"] {
            await runPushes(file: file, model: model, window: window, out: out)
            exit(0)
        }

        if ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_FORYOU"] == "1" {
            await runForYou(model: model, window: window, out: out)
            exit(0)
        }

        if ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_CMDN"] == "1" {
            await runCmdN(model: model, window: window, out: out)
            exit(0)
        }

        // Baseline: where the outline view puts "Für dich" (the model drives this one selection).
        model.selection = .feed
        try? await Task.sleep(for: .seconds(2))
        window.displayIfNeeded()
        let base = firstTable(in: window.contentView)?.selectedRowIndexes.first ?? -1

        var shots: [[String: Any]] = []
        for dark in (ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SCHEME"].map { [$0 == "dark"] } ?? [false, true]) {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            // Switching appearance inside one run leaves the sidebar's cells and selection as drawn before (never-key window): one scheme per run.
            for step in activeSteps {
                var clicked = false
                if let item = step.item, let offset = step.offset, base >= 0, let table = firstTable(in: window.contentView) {
                    // The real click path: the outline view selects the row; SwiftUI turns that into model.selection.
                    if model.selection == item { model.selection = .search; try? await Task.sleep(for: .milliseconds(600)) }
                    table.selectRowIndexes(IndexSet(integer: base + offset), byExtendingSelection: false)
                    clicked = true
                } else {
                    await step.prepare(model)
                }
                try? await Task.sleep(for: .seconds(Double(ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SETTLE"] ?? "") ?? 3))
                window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                let name = "mac-\(step.key)-\(dark ? "dark" : "light").png"
                var shot = capture(window: window, name: name, to: out, step: step, scheme: dark ? "dark" : "light")
                shot["clickPath"] = clicked
                shot["modelSelection"] = String(describing: model.selection)
                shot["selectionOK"] = step.item.map { model.selection == $0 } ?? true
                shots.append(shot)
            }
        }
        let control = await controlProbe(size: size)
        let report: [String: Any] = [
            "control": control,
            "sidebarRows": (firstTable(in: window.contentView)).map { t in (0..<t.numberOfRows).map { rowLabel(t, $0) } } ?? [],
            "environment": [
                "activationPolicy": NSApp.activationPolicy() == .prohibited ? "prohibited" : "other",
                "appActive": NSApp.isActive,
                "windowOnScreen": NSScreen.screens.contains { $0.frame.intersects(window.frame) } || (window.alphaValue > 0 && NSScreen.screens.contains { $0.frame.intersects(window.frame) }),
                "windowClass": window.isKind(of: NSWindow.self) ? "NSWindow" : String(describing: type(of: window)),
                "hostingController": window.contentViewController is NSHostingController<AnyView> || String(describing: type(of: window.contentViewController!)).contains("NSHostingController"),
                "frame": NSStringFromRect(window.frame),
            ],
            "shots": shots,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: out.appendingPathComponent("report.json"))
        }
        exit(0)
    }

    /// Card 60774370: ⌘N through the real main menu, a typed title and Return, in a project, in its overview and outside
    /// any project. `cmdn.json` says where each task landed; one picture of the open sheet per case.
    private static func runCmdN(model: AppModel, window: NSWindow, out: URL) async {
        let scheme = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SCHEME"] == "dark" ? "dark" : "light"
        window.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        for _ in 0..<150 where !model.projects.contains(where: { $0.name == "Website-Relaunch" }) { try? await Task.sleep(for: .milliseconds(100)) }
        guard let project = model.projects.first(where: { $0.name == "Website-Relaunch" }) else { fputs("cmd-n: no project\n", stderr); exit(3) }
        let cases: [(key: String, selection: SidebarItem, title: String)] = [
            ("projekt", .project(project.id), "Impressum aktualisieren"),
            ("ueberblick", .projectCommandCenter(project.id), "Kontaktformular testen"),
            ("heute", .today, "Blumen giessen"),
        ]
        var results: [[String: Any]] = []
        for c in cases {
            // Both schemes share one database: a title of its own, so the dark run cannot pass on the light run's task.
            let title = "\(c.title) (\(scheme))"
            model.selection = c.selection
            try? await Task.sleep(for: .seconds(3))
            var result: [String: Any] = ["case": c.key, "menu": false, "sheet": false, "project": ""]
            // AppKit refreshes a menu when it opens or a key equivalent looks into it; nothing opens here, so ask for it.
            for top in NSApp.mainMenu?.items ?? [] {
                if let submenu = top.submenu { submenu.delegate?.menuNeedsUpdate?(submenu); submenu.update() }
            }
            try? await Task.sleep(for: .milliseconds(500))
            if let n = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber,
                                        context: nil, characters: "n", charactersIgnoringModifiers: "n", isARepeat: false, keyCode: 45) {
                result["menu"] = NSApp.mainMenu?.performKeyEquivalent(with: n) ?? false
            }
            for _ in 0..<50 where window.attachedSheet == nil { try? await Task.sleep(for: .milliseconds(100)) }
            if let sheet = window.attachedSheet {
                result["sheet"] = true
                try? await Task.sleep(for: .seconds(2))
                if let field = sheet.firstResponder as? NSTextView {
                    field.insertText(title, replacementRange: field.selectedRange())
                    try? await Task.sleep(for: .seconds(1))
                    window.layoutIfNeeded(); sheet.contentView?.layoutSubtreeIfNeeded(); sheet.displayIfNeeded()
                    composite(window: window, name: "cmdn-\(c.key)-\(scheme).png", out: out, scheme: scheme)
                    field.insertNewline(nil)
                }
                for _ in 0..<100 where !model.tasks.contains(where: { $0.title == title }) { try? await Task.sleep(for: .milliseconds(100)) }
                if let task = model.tasks.first(where: { $0.title == title }) {
                    result["project"] = model.projects.first { $0.id == task.projectID }?.name ?? ""
                }
                for _ in 0..<50 where window.attachedSheet != nil { try? await Task.sleep(for: .milliseconds(100)) }
                if let left = window.attachedSheet { window.endSheet(left) }
            }
            try? await Task.sleep(for: .seconds(2))
            window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            composite(window: window, name: "cmdn-\(c.key)-danach-\(scheme).png", out: out, scheme: scheme)
            results.append(result)
        }
        let report: [String: Any] = ["cases": results, "appActive": NSApp.isActive,
                                     "policyProhibited": NSApp.activationPolicy() == .prohibited]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: out.appendingPathComponent("cmdn.json"))
        }
    }

    /// The window with its attached sheet drawn onto it.
    private static func composite(window: NSWindow, name: String, out: URL, scheme: String) {
        func picture(_ w: NSWindow, _ file: String) -> NSImage? {
            _ = capture(window: w, name: file, to: out, step: Step(key: "composite", item: nil, offset: nil) { _ in }, scheme: scheme)
            return NSImage(contentsOf: out.appendingPathComponent(file)) ?? NSImage(contentsOf: out.appendingPathComponent("cd-" + file))
        }
        guard let base = picture(window, "raw-\(name)"), let cg = base.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cg.width, pixelsHigh: cg.height, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { fputs("composite: no picture \(name)\n", stderr); return }
        let top = window.attachedSheet.flatMap { sheet in picture(sheet, "raw-sheet-\(name)").map { (sheet.frame, $0) } }
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
        let scale = CGFloat(cg.width) / window.frame.width
        base.draw(in: NSRect(x: 0, y: 0, width: cg.width, height: cg.height))
        if let (frame, image) = top {
            image.draw(in: NSRect(x: (frame.minX - window.frame.minX) * scale, y: (frame.minY - window.frame.minY) * scale,
                                  width: frame.width * scale, height: frame.height * scale))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name))
    }

    /// The window before and after the link (only after it for a cold start); an alert sheet is drawn onto the picture.
    private static func runLink(_ link: URL, cold: Bool, model: AppModel, window: NSWindow, out: URL) async {
        let scheme = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SCHEME"] == "dark" ? "dark" : "light"
        window.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        // `capture` writes the window server's picture, or `cd-<name>` (AppKit's own render) where that gives none.
        func picture(_ w: NSWindow, _ name: String) -> NSImage? {
            _ = capture(window: w, name: name, to: out, step: Step(key: "link", item: nil, offset: nil) { _ in }, scheme: scheme)
            return NSImage(contentsOf: out.appendingPathComponent(name)) ?? NSImage(contentsOf: out.appendingPathComponent("cd-" + name))
        }
        func shoot(_ stage: String) {
            window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            guard let base = picture(window, "raw-\(stage).png"), let cg = base.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cg.width, pixelsHigh: cg.height, bitsPerSample: 8, samplesPerPixel: 4,
                                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let ctx = NSGraphicsContext(bitmapImageRep: rep) else { fputs("window link: no picture \(stage)\n", stderr); return }
            let top = window.attachedSheet.flatMap { sheet in picture(sheet, "raw-sheet-\(stage).png").map { (sheet.frame, $0) } }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
            let scale = CGFloat(cg.width) / window.frame.width
            base.draw(in: NSRect(x: 0, y: 0, width: cg.width, height: cg.height))
            if let (frame, image) = top {
                image.draw(in: NSRect(x: (frame.minX - window.frame.minX) * scale, y: (frame.minY - window.frame.minY) * scale,
                                      width: frame.width * scale, height: frame.height * scale))
            }
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("\(stage)-\(scheme).png"))
        }
        if !cold {
            model.selection = .search
            try? await Task.sleep(for: .seconds(3))
            shoot("vorher")
            model.openExternal(link)
        }
        try? await Task.sleep(for: .seconds(6))
        shoot("nachher")
        print("window link: task=\(model.path.last?.title ?? "-") notice=\(model.noticeKey ?? "-") sheet=\(window.attachedSheet != nil)")
    }

    /// `TODO_DEBUG_LINK_PROBE=<dir>` (card 5B57CF02): the normal app (its real scene and `onOpenURL`), started hidden by
    /// LaunchServices; twice a second it writes how many windows it has and where the model is to `<dir>/probe.json`, and
    /// keeps a picture of each window (`cd-window<n>.png`). Windows stay transparent, so nothing shows up.
    static func startLinkProbe(model: AppModel) {
        guard let dir = ProcessInfo.processInfo.environment["TODO_DEBUG_LINK_PROBE"] else { return }
        let out = URL(fileURLWithPath: dir)
        Task { @MainActor in
            while true {
                try? await Task.sleep(for: .milliseconds(500))
                let windows = NSApp.windows.filter { $0.styleMask.contains(.titled) && !$0.isSheet }
                for (i, w) in windows.enumerated() {
                    w.alphaValue = 0
                    _ = capture(window: w, name: "window\(i + 1).png", to: out, step: Step(key: "link", item: nil, offset: nil) { _ in }, scheme: "light")
                }
                let state: [String: Any] = ["windows": windows.count, "task": model.path.last?.title ?? "", "notice": model.noticeKey ?? "",
                                            "pid": ProcessInfo.processInfo.processIdentifier, "hidden": NSApp.isHidden]
                var more = state
                more["selection"] = String(describing: model.selection); more["focus"] = model.cardFocus != nil; more["phase"] = String(describing: model.phase)
                more["pending"] = PushCoordinator.shared.pendingLink != nil; more["loaded"] = model.initialDataLoaded; more["links"] = model.debugLinks
                try? JSONSerialization.data(withJSONObject: more, options: [.sortedKeys]).write(to: out.appendingPathComponent("probe.json"), options: .atomic)
            }
        }
    }

    /// The app was started by the tap (`DebugLaunch.deliverLaunchPushIfRequested`): wait until the chat is open, record it.
    private static func runColdPush(model: AppModel, window: NSWindow, out: URL) async {
        let scheme = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SCHEME"] == "dark" ? "dark" : "light"
        window.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        for _ in 0..<300 where model.debugOpenedConversation == nil { try? await Task.sleep(for: .milliseconds(100)) }
        // The test delays the chat messages: one picture while they are still loading, one when they are there.
        try? await Task.sleep(for: .seconds(1))
        window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        _ = capture(window: window, name: "mac-push-chat-kalt-laden-\(scheme).png", to: out, step: Step(key: "chat-kalt-laden", item: nil, offset: nil) { _ in }, scheme: scheme)
        try? await Task.sleep(for: .seconds(12))
        window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        let png = "mac-push-chat-kalt-\(scheme).png"
        _ = capture(window: window, name: png, to: out, step: Step(key: "chat-kalt", item: nil, offset: nil) { _ in }, scheme: scheme)
        let report: [String: Any] = [
            "policyProhibited": NSApp.activationPolicy() == .prohibited, "appActive": NSApp.isActive,
            "windowOnScreen": NSScreen.screens.contains { $0.frame.intersects(window.frame) },
            "delegateInstalled": DebugLaunch.launchPushState?.delegateInstalled ?? false,
            "phaseAtDelivery": DebugLaunch.launchPushState?.phase ?? "not delivered",
            "selection": String(describing: model.selection), "openedConversation": model.debugOpenedConversation?.uuidString ?? "",
            "notice": model.noticeKey ?? "", "file": png,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: out.appendingPathComponent("report-cold-\(scheme).json"))
        }
    }

    /// `TODO_DEBUG_WINDOW_PUSHES=<json file>` (card D97C4918): `[{"name":..,"payload":{server push payload}}]`. Each push is
    /// handed to the real `NotificationDelegate` while the window shows the search screen; `report.json` records where the
    /// model ended up and the window is captured once per push and colour scheme.
    private static func runPushes(file: String, model: AppModel, window: NSWindow, out: URL) async {
        guard let data = FileManager.default.contents(atPath: file),
              let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { fputs("window pushes: unreadable \(file)\n", stderr); exit(4) }
        var results: [[String: Any]] = []
        for dark in [false, true] {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            for entry in list {
                guard let name = entry["name"] as? String, let payload = entry["payload"] as? [String: Any],
                      let json = try? JSONSerialization.data(withJSONObject: payload) else { continue }
                model.path = []; model.confirmationFocus = nil; model.selection = .search
                model.debugOpenedConversation = nil
                try? await Task.sleep(for: .seconds(1))
                if name == "chat" {   // card 14B4D9C5: the state before the tap, for the before/after pair
                    window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                    _ = capture(window: window, name: "mac-push-chat-vorher-\(dark ? "dark" : "light").png", to: out, step: Step(key: "chat-vorher", item: nil, offset: nil) { _ in }, scheme: dark ? "dark" : "light")
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    guard let info = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return }
                    DebugLaunch.deliver(info, only: "didReceive")
                }
                try? await Task.sleep(for: .seconds(4))
                window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
                let png = "mac-push-\(name)-\(dark ? "dark" : "light").png"
                _ = capture(window: window, name: png, to: out, step: Step(key: name, item: nil, offset: nil) { _ in }, scheme: dark ? "dark" : "light")
                results.append([
                    "name": name, "file": png, "selection": String(describing: model.selection),
                    "task": model.path.last?.title ?? "", "taskID": model.path.last?.id.uuidString ?? "",
                    "conversationRequestConsumed": model.chatConversationRequest == nil,
                    "openedConversation": model.debugOpenedConversation != nil,
                ])
            }
        }
        let report: [String: Any] = [
            "policyProhibited": NSApp.activationPolicy() == .prohibited, "appActive": NSApp.isActive,
            "windowOnScreen": NSScreen.screens.contains { $0.frame.intersects(window.frame) },
            "pushes": results,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: out.appendingPathComponent("report.json"))
        }
    }

    /// `TODO_DEBUG_WINDOW_FORYOU=1` (card 08ACA0F2, scripts/mac-foryou-e2e.sh): "Gespräch öffnen" of "Neue Nachrichten an dich" is
    /// pressed in the real main window, twice (card conversation, project chat); `report.json` records after each press what the
    /// window shows and what is left on "Für dich". One colour scheme per run, because the first run reads the messages.
    private static func runForYou(model: AppModel, window: NSWindow, out: URL) async {
        let scheme = ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_SCHEME"] == "dark" ? "dark" : "light"
        window.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
        // SwiftUI builds its accessibility tree only for an assistive client.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        var stages: [[String: Any]] = []

        func record(_ stage: String, pressed: Bool = true) {
            window.layoutIfNeeded(); window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded()
            let png = "mac-foryou-\(stage)-\(scheme).png"
            _ = capture(window: window, name: png, to: out, step: Step(key: stage, item: nil, offset: nil) { _ in }, scheme: scheme)
            stages.append([
                "stage": stage, "file": png, "pressed": pressed, "texts": window.contentView.map { allText($0) } ?? [],
                "selection": String(describing: model.selection), "requestConsumed": model.chatConversationRequest == nil,
                "forYou": (model.chatUnread?.forYou ?? []).map(\.key),
            ])
        }
        func show(_ item: SidebarItem) async {
            model.path = []; model.selection = item
            try? await Task.sleep(for: .seconds(4))
        }
        func press(_ label: String) async -> Bool {
            var seen: Set<ObjectIdentifier> = []
            func find(_ any: Any, _ depth: Int) -> NSObject? {
                guard depth < 60, let node = any as? NSObject, seen.insert(ObjectIdentifier(node)).inserted else { return nil }
                func get(_ name: String) -> Any? { node.responds(to: Selector(name)) ? node.perform(Selector(name))?.takeUnretainedValue() : nil }
                if get("accessibilityRole") as? String == "AXButton",
                   get("accessibilityLabel") as? String == label || get("accessibilityTitle") as? String == label { return node }
                let children = (get("accessibilityChildren") as? [Any]) ?? []
                for child in children + ((node as? NSView)?.subviews ?? []) { if let found = find(child, depth + 1) { return found } }
                return nil
            }
            guard let button = window.contentView.flatMap({ find($0, 0) }) else { return false }
            _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
            try? await Task.sleep(for: .seconds(5))
            return true
        }

        await show(.feed)
        record("1-fuer-dich")
        let card = await press("Gespräch öffnen: Kuchen bestellen in Gartenfest")
        record("2-gespraech-karte", pressed: card)
        await show(.feed)
        record("3-fuer-dich-gelesen")
        let project = await press("Gespräch öffnen: Projekt-Chat in Gartenfest")
        record("4-projekt-chat", pressed: project)
        await show(.feed)
        record("5-fuer-dich-leer")

        let report: [String: Any] = [
            "policyProhibited": NSApp.activationPolicy() == .prohibited, "appActive": NSApp.isActive,
            "windowOnScreen": NSScreen.screens.contains { $0.frame.intersects(window.frame) },
            "stages": stages,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: out.appendingPathComponent("report.json"))
        }
    }

    /// Control: a plain SwiftUI `List(selection:)` with the sidebar style, nothing of the app, captured the same way. Shows what a
    /// native selected row looks like in this offscreen harness (the window is never key, the app never active).
    private static func controlProbe(size: CGSize) async -> [String: Any] {
        struct Control: View {
            @State var selection: String? = "Beta"
            var body: some View {
                List(selection: $selection) { ForEach(["Alpha", "Beta", "Gamma", "Delta", "Epsilon"], id: \.self) { Text($0).tag($0) } }.listStyle(.sidebar)
            }
        }
        var result: [String: Any] = [:]
        for dark in [false, true] {
            let controller = NSHostingController(rootView: Control().frame(width: 280, height: 400))
            let window = OffscreenWindow(contentRect: NSRect(x: 0, y: 0, width: 280, height: 400), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.contentViewController = controller
            window.isReleasedWhenClosed = false
        window.alphaValue = 0; window.ignoresMouseEvents = true
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.orderBack(nil)
            try? await Task.sleep(for: .seconds(1.5))
            if let table = firstTableAny(in: window.contentView), let rep = table.bitmapImageRepForCachingDisplay(in: table.bounds) {
                table.cacheDisplay(in: table.bounds, to: rep)
                let row = table.selectedRowIndexes.first ?? 1
                let r = table.rect(ofRow: row)
                let scale = CGFloat(rep.pixelsWide) / table.bounds.width
                if let c = rep.colorAt(x: Int((r.minX + 6) * scale), y: Int(r.midY * scale))?.usingColorSpace(.sRGB) {
                    result[dark ? "dark" : "light"] = String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
                }
            }
            window.close()
        }
        return result
    }

    private static func firstTableAny(in view: NSView?) -> NSTableView? {
        guard let view else { return nil }
        if let t = view as? NSTableView { return t }
        for sub in view.subviews { if let t = firstTableAny(in: sub) { return t } }
        return nil
    }

    private static func capture(window: NSWindow, name: String, to out: URL, step: Step, scheme: String) -> [String: Any] {
        guard let frame = window.contentView?.superview ?? window.contentView else { return ["screen": step.key, "scheme": scheme, "file": name] }
        frame.layoutSubtreeIfNeeded()
        var info: [String: Any] = ["screen": step.key, "scheme": scheme, "file": name]
        if let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
            // A real window has an opaque backing; without it transparent regions (inspector column) come out white.
            if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
                window.effectiveAppearance.performAsCurrentDrawingAppearance { NSColor.windowBackgroundColor.setFill(); NSRect(origin: .zero, size: frame.bounds.size).fill() }
                NSGraphicsContext.restoreGraphicsState()
            }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            // `cacheDisplay` of the whole window leaves the sidebar's rows out (platform-backed outline view); draw them in separately.
            if let table = firstTable(in: window.contentView), let tr = table.bitmapImageRepForCachingDisplay(in: table.bounds) {
                // `cacheDisplay` draws with the *current drawing appearance*, not the window's: without this the dark sidebar came out white
                // with dark text (a capture artefact, not the app; the real window is dark, see the layer render).
                table.appearance = window.appearance
                window.effectiveAppearance.performAsCurrentDrawingAppearance {
                    table.enclosingScrollView?.appearance = window.appearance
                    table.cacheDisplay(in: table.bounds, to: tr)
                }
                let visible = table.convert(table.visibleRect, to: frame)
                NSGraphicsContext.saveGraphicsState()
                if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                    NSGraphicsContext.current = ctx // points, origin bottom left
                    let target = NSRect(x: visible.minX, y: frame.isFlipped ? frame.bounds.height - visible.maxY : visible.minY, width: visible.width, height: visible.height)
                    let source = NSRect(x: 0, y: table.isFlipped ? table.bounds.height - table.visibleRect.maxY : table.visibleRect.minY, width: table.visibleRect.width, height: table.visibleRect.height)
                    NSImage(size: table.bounds.size, flipped: false) { r in tr.draw(in: r); return true }
                        .draw(in: target, from: source, operation: .sourceOver, fraction: 1)
                }
                NSGraphicsContext.restoreGraphicsState()
                if ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_DUMP"] != nil, let row = table.selectedRowIndexes.first, let rv = table.rowView(atRow: row, makeIfNecessary: false) {
                    fputs("sel row \(row) emphasized=\(rv.isEmphasized) selected=\(rv.isSelected) key=\(window.isKeyWindow) style=\(table.selectionHighlightStyle.rawValue) accent=\(NSColor.controlAccentColor)\n", stderr)
                }
            }
            // The picture of the window is the window server's own (what a screenshot of the real window shows); it needs alpha 1, still far off
            // every screen. `cacheDisplay` draws AppKit-hosted sidebar cells with the wrong appearance (white sidebar in dark mode, card 1B8D2CE0 B2),
            // so that render is only kept as `cd-<name>` for comparison and as the fallback when the window server gives no image.
            var shotRep = rep
            try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("cd-" + name))
            if let img = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(window.windowNumber), [.boundsIgnoreFraming, .bestResolution]) {
                let ws = NSBitmapImageRep(cgImage: img)
                shotRep = ws
                try? ws.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name))
                info["source"] = "windowserver"
                let sx = CGFloat(ws.pixelsWide) / frame.bounds.width
                if let c = ws.colorAt(x: Int(20 * sx), y: Int(ws.pixelsHigh) - Int(60 * sx))?.usingColorSpace(.sRGB) {
                    info["sidebarBackground"] = String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
                }
            } else {
                try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name))
                info["source"] = "cacheDisplay"
            }
            if ProcessInfo.processInfo.environment["TODO_DEBUG_WINDOW_VARIANTS"] != nil, let layer = frame.layer {
                let scale = 2
                let w = Int(frame.bounds.width) * scale, h = Int(frame.bounds.height) * scale
                if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                    layer.render(in: ctx)
                    if let img = ctx.makeImage() { try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("layer-" + name)) }
                }
                if let table = firstTable(in: frame), let tr = table.bitmapImageRepForCachingDisplay(in: table.bounds) {
                    table.cacheDisplay(in: table.bounds, to: tr)
                    try? tr.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("table-" + name))
                }
            }
            if let table = firstTable(in: window.contentView) {
                let selected = table.selectedRowIndexes.first
                let label = selected.map { rowLabel(table, $0) } ?? ""
                _ = label
                info["selectedRowIndex"] = selected ?? -1
                if let row = selected {
                    let r = table.rect(ofRow: row)
                    let probe = frame.convert(NSPoint(x: r.minX + 16, y: r.midY), from: table)
                    let px = pixel(shotRep, frame: frame, at: probe)
                    info["selectionColor"] = px.map { String(format: "#%02X%02X%02X", $0.0, $0.1, $0.2) } ?? "?"
                    // Legible = WCAG contrast between the selected row's background and its label: the pixel of the row's width that differs most
                    // from the background (the label's glyphs) is the text colour.
                    func lum(_ c: (Int, Int, Int)) -> Double {
                        func f(_ v: Int) -> Double { let x = Double(v) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
                        return 0.2126 * f(c.0) + 0.7152 * f(c.1) + 0.0722 * f(c.2)
                    }
                    if let bg = px {
                        var best = 1.0
                        var x = r.minX + 62
                        while x < r.minX + 120 {
                            var y = r.minY + 4
                            while y < r.maxY - 4 {
                                if let t = pixel(shotRep, frame: frame, at: frame.convert(NSPoint(x: x, y: y), from: table)) {
                                    let a = lum(bg), b = lum(t)
                                    best = max(best, (max(a, b) + 0.05) / (min(a, b) + 0.05))
                                }
                                y += 2
                            }
                            x += 2
                        }
                        info["selectionContrast"] = (best * 100).rounded() / 100
                        info["sidebarSelectionLegible"] = best >= 4.5
                    } else { info["sidebarSelectionLegible"] = false }
                } else {
                    info["sidebarSelectionLegible"] = step.item == nil
                }
            } else {
                info["selectedRowIndex"] = -1; info["sidebarSelectionLegible"] = false
            }
        }
        info["contentHasText"] = hasText(in: window.contentView)
        info["textFields"] = editableTextFields(in: window.contentView)
        return info
    }

    // MARK: AppKit introspection

    /// Every editable text field with its placeholder and size: the verifier checks that the empty chat field is one line high.
    private static func editableTextFields(in view: NSView?) -> [[String: Any]] {
        guard let view else { return [] }
        var found: [[String: Any]] = []
        if let field = view as? NSTextField, field.isEditable {
            found.append(["placeholder": field.placeholderAttributedString?.string ?? field.placeholderString ?? "",
                          "width": Double(field.frame.width), "height": Double(field.frame.height)])
        }
        return view.subviews.reduce(found) { $0 + editableTextFields(in: $1) }
    }

    private static func dump(_ view: NSView?, _ depth: Int) {
        guard let view, depth < 40 else { return }
        let extra = (view as? NSTableView).map { " rows=\($0.numberOfRows) sel=\($0.selectedRowIndexes.count)" } ?? ""
        let cls = String(describing: type(of: view))
        if cls.contains("Table") || cls.contains("Outline") || cls.contains("Scroll") || cls.contains("Split") || depth < 5 {
            fputs(String(repeating: " ", count: depth) + cls + " " + NSStringFromRect(view.frame) + extra + "\n", stderr)
        }
        for s in view.subviews { dump(s, depth + 1) }
    }

    /// The sidebar's outline view: the leftmost table of the window that has rows.
    private static func firstTable(in view: NSView?) -> NSTableView? {
        var found: [NSTableView] = []
        func walk(_ v: NSView) { if let t = v as? NSTableView, t.numberOfRows > 3 { found.append(t) }; v.subviews.forEach(walk) }
        if let view { walk(view) }
        return found.min { $0.convert($0.bounds.origin, to: nil).x < $1.convert($1.bounds.origin, to: nil).x }
    }

    /// Accessibility text of a sidebar row (what VoiceOver reads).
    private static func rowLabel(_ table: NSTableView, _ row: Int) -> String {
        if let rows = table.perform(Selector("accessibilityRows"))?.takeUnretainedValue() as? NSArray, row < rows.count { return allText(rows[row]).joined(separator: " | ") }
        guard let cell = table.view(atColumn: 0, row: row, makeIfNecessary: true) else { return "" }
        return allText(cell).joined(separator: " | ")
    }

    /// Every label/title/value reachable through the accessibility tree (views and SwiftUI's accessibility nodes) and subviews.
    private static func allText(_ element: Any) -> [String] {
        var texts: [String] = []
        func add(_ s: String?) { if let s, !s.isEmpty { texts.append(s) } }
        func walk(_ any: Any, _ depth: Int) {
            guard depth < 14 else { return }
            if let a = any as? NSObject {
                func get(_ name: String) -> Any? { a.responds(to: Selector(name)) ? a.perform(Selector(name))?.takeUnretainedValue() : nil }
                add(get("accessibilityLabel") as? String); add(get("accessibilityTitle") as? String); add(get("accessibilityValue") as? String)
                for c in (get("accessibilityChildren") as? NSArray) ?? [] { walk(c, depth + 1) }
            }
            if let v = any as? NSView {
                if let t = v as? NSTextField { add(t.stringValue) }
                for s in v.subviews { walk(s, depth + 1) }
            }
        }
        walk(element, 0)
        return Array(NSOrderedSet(array: texts)) as? [String] ?? texts
    }

    private static func hasText(in view: NSView?) -> Bool {
        guard let view else { return false }
        return allText(view).count > 8
    }

    private static func pixel(_ rep: NSBitmapImageRep, frame: NSView, at point: NSPoint) -> (Int, Int, Int)? {
        let scale = CGFloat(rep.pixelsWide) / max(frame.bounds.width, 1)
        let x = Int(point.x * scale)
        let y = frame.isFlipped ? Int(point.y * scale) : Int((frame.bounds.height - point.y) * scale)
        guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh, let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return nil }
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}
#endif
