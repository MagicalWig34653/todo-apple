import AppKit
import SwiftUI
import TodoCore
import XCTest
@testable import TodoApp

@MainActor
final class ThisMacPageMacTests: XCTestCase {
    private final class Menu {
        var actions: [ThisMacAction] = []
        var answer: ThisMacSnapshot?
        /// An action stays unanswered while this is set.
        var hold = false

        func exchange(_ action: ThisMacAction?) async throws -> ThisMacSnapshot {
            if let action { actions.append(action) }
            while action != nil, hold { try await Task.sleep(for: .milliseconds(20)) }
            guard let answer else { throw WatchdogConnection.ConnectionError.unavailable }
            return answer
        }
    }

    private func model(_ menu: Menu, agents: AgentsModel? = nil, installation: WatchdogInstallation = .running) -> ThisMacModel {
        ThisMacModel(agents: agents ?? ThisMacPreviewData.agents(), installation: { installation },
                     exchange: { try await menu.exchange($0) })
    }

    func testOnlyMenuBarsWithTheNewProtocolCount() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        func bundle(_ version: Int) throws -> URL {
            let url = root.appendingPathComponent("\(version).app")
            try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
            let info: [String: Any] = ["CFBundleIdentifier": "de.linolaske.waechter", "WatchdogProtocolVersion": version]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: url.appendingPathComponent("Contents/Info.plist"))
            return url
        }
        let old = try bundle(3), new = try bundle(4)
        XCTAssertEqual(WatchdogInstallation.classify(url: nil, running: false), .missing)
        XCTAssertEqual(WatchdogInstallation.classify(url: old, running: true), .outdated)
        XCTAssertEqual(WatchdogInstallation.classify(url: new, running: false), .stopped(new))
        XCTAssertEqual(WatchdogInstallation.classify(url: new, running: true), .running)
    }

    // MARK: Einrichten ohne Terminal (Paket 4)

    private static let key = UUID(uuidString: "99999999-9999-9999-9999-999999999999")!

    private func approvedSnapshot() -> ThisMacSnapshot {
        ThisMacPreviewData.snapshot(runs: false) {
            $0["approved"] = ["folder": "/Users/x/Projekte/weather", "repositoryKey": Self.key.uuidString.lowercased()]
            $0["bindings"] = [Any]()
        }
    }

    func testPairingHandsTheCodeStraightToTheMenuBar() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot(runs: false) { $0["bindings"] = [Any]() }
        let model = model(menu)
        var labels: [String] = []
        let ok = await model.pair(server: "https://todo.example", name: "MacBook Pro", issue: {
            XCTAssertTrue(model.busy, "der Drehkreis läuft, solange gekoppelt wird")
            labels.append($0)
            return RunnerPairing(deviceID: ThisMacPreviewData.device, code: "code-123456", expiresAt: Date())
        }, discard: { _ in XCTFail("nichts zu verwerfen") })
        XCTAssertTrue(ok)
        XCTAssertEqual(labels, ["MacBook Pro"])
        XCTAssertEqual(menu.actions, [.pair(server: "https://todo.example", code: "code-123456")])
        XCTAssertTrue(model.showsSetup, "Schritt 2 steht noch aus")
        XCTAssertFalse(model.busy, "der Drehkreis ist weg")
    }

    func testAFailedPairingForgetsTheNewDeviceAndSaysWhy() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot { $0["error"] = "Server nicht erreichbar." }
        let model = model(menu)
        var discarded: [UUID] = []
        let device = UUID()
        let ok = await model.pair(server: "https://todo.example", name: "Mac", issue: { _ in
            RunnerPairing(deviceID: device, code: "code-123456", expiresAt: Date())
        }, discard: { discarded.append($0) })
        XCTAssertFalse(ok)
        XCTAssertEqual(discarded, [device])
        XCTAssertEqual(model.errorKey, "thismac.actionFailed")
        XCTAssertEqual(model.errorDetail, "Server nicht erreichbar.")
        XCTAssertFalse(model.busy, "der Drehkreis ist weg")
    }

    func testAPairingWithoutACodeStopsTheSpinnerAndSaysWhy() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot(runs: false) { $0["runner"] = ["paired": false, "runs": [Any]()] }
        let model = model(menu)
        let ok = await model.pair(server: "https://todo.example", name: "Mac", issue: { _ in throw APIError.transport("offline") },
                                  discard: { _ in XCTFail("es gibt kein Gerät") })
        XCTAssertFalse(ok)
        XCTAssertFalse(model.busy, "der Drehkreis ist weg")
        XCTAssertNotNil(model.errorKey)
        XCTAssertEqual(menu.actions, [])
    }

    func testAPairingThatChangesNothingStillStopsTheSpinner() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot(runs: false) {
            $0["runner"] = ["paired": false, "runs": [Any]()]
            $0["bindings"] = [Any]()
        }
        let model = model(menu)
        await model.pair(server: "https://todo.example", name: "Mac", issue: { _ in
            RunnerPairing(deviceID: ThisMacPreviewData.device, code: "code-123456", expiresAt: Date())
        }, discard: { _ in })
        XCTAssertFalse(model.busy, "der Drehkreis ist weg")
        XCTAssertEqual(model.snapshot?.runner?.paired, false)
        XCTAssertTrue(model.showsSetup, "die zwei Schritte bleiben stehen")
    }

    func testAddingAFolderApprovesItHereAndConnectsTheProject() async throws {
        let menu = Menu()
        menu.answer = approvedSnapshot()
        let model = model(menu)
        await model.loadMac()
        var bound: [String] = []
        let ok = await model.addFolder("/Users/x/Projekte/weather", projectID: ThisMacPreviewData.project, command: ["swift", "test"]) {
            bound = [$0.uuidString, $1.uuidString, $2.uuidString, $3]
        }
        XCTAssertTrue(ok)
        XCTAssertEqual(bound, [ThisMacPreviewData.project.uuidString, ThisMacPreviewData.device.uuidString, Self.key.uuidString, "weather"])
        XCTAssertEqual(menu.actions, [.approve("/Users/x/Projekte/weather"), .validation(Self.key.uuidString.lowercased(), ["swift", "test"])])
        XCTAssertEqual(model.added?.folder, "weather")
        XCTAssertFalse(model.showsSetup)
        XCTAssertFalse(model.busy)
    }

    func testAFolderTheServerRefusesIsTakenBackOnThisMac() async throws {
        let menu = Menu()
        menu.answer = approvedSnapshot()
        let model = model(menu)
        await model.loadMac()
        let ok = await model.addFolder("/Users/x/Projekte/weather", projectID: ThisMacPreviewData.project, command: []) { _, _, _, _ in
            throw APIError.forbidden(reason: nil)
        }
        XCTAssertFalse(ok)
        XCTAssertEqual(menu.actions, [.approve("/Users/x/Projekte/weather"), .revoke(Self.key.uuidString.lowercased())])
        XCTAssertNotNil(model.errorKey)
        XCTAssertNil(model.added)
        XCTAssertFalse(model.busy)
    }

    func testRemovingAFolderRevokesItOnTheServerAndOnThisMac() async throws {
        let other = UUID()
        let snapshot = ThisMacPreviewData.snapshot {
            let folder: [String: Any] = ["id": ThisMacPreviewData.binding.uuidString, "projectID": ThisMacPreviewData.project.uuidString,
                                         "label": "weather", "repositoryKey": Self.key.uuidString.lowercased()]
            $0["bindings"] = [folder]
        }
        let menu = Menu()
        menu.answer = snapshot
        let model = model(menu)
        await model.loadMac()
        let folder = try XCTUnwrap(snapshot.bindings?.first)
        var revoked: [UUID] = []
        let ok = await model.removeFolder(folder) { revoked.append($0) }
        XCTAssertTrue(ok)
        XCTAssertEqual(revoked, [ThisMacPreviewData.binding])
        XCTAssertEqual(menu.actions, [.revoke(Self.key.uuidString.lowercased())])

        // The same folder serves a second project: this Mac keeps the approval.
        menu.actions = []
        menu.answer = ThisMacPreviewData.snapshot {
            $0["bindings"] = [ThisMacPreviewData.binding, other].map { id -> [String: Any] in
                ["id": id.uuidString, "projectID": ThisMacPreviewData.project.uuidString, "label": "weather",
                 "repositoryKey": Self.key.uuidString.lowercased()]
            }
        }
        await model.loadMac()
        _ = await model.removeFolder(folder) { _ in }
        XCTAssertEqual(menu.actions, [])

        // Without the server nothing is removed.
        let failed = await model.removeFolder(folder) { _ in throw APIError.transport("offline") }
        XCTAssertFalse(failed)
        XCTAssertEqual(menu.actions, [])
        XCTAssertFalse(model.busy)
    }

    func testUnpairingRevokesTheDeviceAndClearsThisMac() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let failed = await model.unpair { _ in throw APIError.transport("offline") }
        XCTAssertFalse(failed)
        XCTAssertEqual(menu.actions, [])
        var revoked: [UUID] = []
        let ok = await model.unpair { revoked.append($0) }
        XCTAssertTrue(ok)
        XCTAssertEqual(revoked, [ThisMacPreviewData.device])
        XCTAssertEqual(menu.actions, [.unpair])
    }

    func testUnpairingWarnsThatRunningAgentsKeepGoing() throws {
        // konzept.md: unpairing ends no running agent, so the question says to cancel first.
        for (language, warning) in [("de", "brich sie vorher ab"), ("en", "cancel them first")] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let text = try XCTUnwrap(Bundle(path: path)).localizedString(forKey: "thismac.unpair.text", value: nil, table: nil)
            XCTAssertTrue(text.contains(warning), "\(language): \(text)")
        }
    }

    func testActionsMatchTheMenuBarsFormat() throws {
        func json(_ action: ThisMacAction) throws -> [String: String] {
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(action))
            return (try XCTUnwrap(object as? [String: Any])).mapValues { "\($0)" }
        }
        XCTAssertEqual(try json(.pause), ["action": "pause"])
        XCTAssertEqual(try json(.check), ["action": "check"])
        XCTAssertEqual(try json(.installRunner), ["action": "installRunner"])
        XCTAssertEqual(try json(.cancel(ThisMacPreviewData.run)), ["action": "cancel", "runID": ThisMacPreviewData.run.uuidString])
        XCTAssertEqual(try json(.pCores(4)), ["action": "pCores", "value": "4"])
        XCTAssertEqual(try json(.signIn("https://example.test")), ["action": "signIn", "server": "https://example.test"])
    }

    func testCancelStopsTheJobAndEndsTheRunOnThisMac() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let row = try XCTUnwrap(model.board.row(ThisMacPreviewData.running))
        XCTAssertTrue(row.canCancel)

        var stopped: [UUID] = []
        await model.cancel(row) { stopped.append($0) }

        XCTAssertEqual(stopped, [ThisMacPreviewData.running])
        XCTAssertEqual(menu.actions, [.cancel(ThisMacPreviewData.run)])
        XCTAssertEqual(model.board.row(row.id)?.cancel, .cancelling)
    }

    func testCancelWithoutServerStillEndsTheLocalRun() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let row = try XCTUnwrap(model.board.row(ThisMacPreviewData.running))

        await model.cancel(row) { _ in throw APIError.transport("offline") }

        XCTAssertEqual(menu.actions, [.cancel(ThisMacPreviewData.run)])
        XCTAssertNil(model.errorKey)
        XCTAssertEqual(model.board.row(row.id)?.cancel, .cancelling)
    }

    func testMenuBarThatDoesNotAnswerIsNamed() async {
        let model = model(Menu(), installation: .missing)
        await model.loadMac()
        XCTAssertEqual(model.menu, .unavailable(.missing))
        XCTAssertNil(model.snapshot)
    }

    func testPauseGoesToTheMenuBarAndShowsItsAnswer() async {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot { $0["pausedSince"] = "2026-12-14T03:33:00Z" }
        let model = model(menu)
        await model.perform(.pause)
        XCTAssertEqual(menu.actions, [.pause])
        guard case .paused = model.status.headline else { return XCTFail("\(model.status.headline)") }
    }

    func testAnUnreachedCancelIsSaidInsteadOfWaitingForever() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let row = try XCTUnwrap(model.board.row(ThisMacPreviewData.running))
        menu.answer = nil  // neither the menu bar nor the server answers
        await model.cancel(row) { _ in throw APIError.transport("offline") }
        XCTAssertEqual(model.cancelRequested, [])
        XCTAssertEqual(model.cancelUnreached, [row.id])
        XCTAssertEqual(model.board.row(row.id)?.cancel, ThisMacBoard.Cancel.none)
    }

    /// The clicks a person makes: „Ansehen“, „Auftrag abbrechen …“, confirm. Nothing happens before the confirmation.
    func testClickPathCancelsOnlyAfterTheConfirmation() async throws {
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let model = model(menu)
        await model.loadMac()
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        keepSavedServer()
        app.serverURL = "http://127.0.0.1:9"
        // SwiftUI builds its accessibility tree only for an assistive client; say we are one.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        defer { NSApp.accessibilitySetValue(false, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")) }
        let window = offscreen(NavigationStack { ThisMacView(model: model, live: false) }.environment(app),
                               size: NSSize(width: 900, height: 660), dark: false)
        defer { window.close() }

        try await press("thismac.row.\(ThisMacPreviewData.running.uuidString)", in: window)
        try await press("thismac.cancel", in: window)
        XCTAssertEqual(menu.actions, [], "die Rückfrage kommt zuerst")
        var sheet: NSWindow?
        for _ in 0..<40 where sheet == nil { sheet = window.attachedSheet; try await Task.sleep(for: .milliseconds(100)) }
        try await press("thismac.confirm", in: try XCTUnwrap(sheet, "keine Rückfrage"))
        for _ in 0..<50 where menu.actions.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(menu.actions, [.cancel(ThisMacPreviewData.run)])
    }

    /// A banner about something that is missing on this Mac leads to the instructions (konzept.md, Zustände „Fehler“).
    private let guidePage = "https://github.com/MagicalWig34653/todo-apple/blob/main/docs/DIESER-MAC-EINRICHTEN.md"

    func testAnOutdatedMenuBarAndAMissingRunnerOfferTheGuide() async throws {
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        defer { NSApp.accessibilitySetValue(false, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")) }
        let missing = Menu()
        missing.answer = ThisMacPreviewData.snapshot(runs: false) {
            $0.removeValue(forKey: "runner")
            $0["runnerError"] = "Der Runner fehlt auf diesem Mac"
        }
        let cases = [(model(Menu(), installation: .outdated),
                      "\(guidePage)#todolino-w%C3%A4chter-installieren"),
                     (model(missing), "\(guidePage)#runner-installieren")]
        for (model, guide) in cases {
            await model.loadMac()
            var opened: [URL] = []
            let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
            let window = offscreen(NavigationStack { ThisMacView(model: model, live: false) }.environment(app)
                .environment(\.openURL, OpenURLAction { opened.append($0); return .handled }),
                                   size: NSSize(width: 900, height: 660), dark: false)
            defer { window.close() }
            try await press("thismac.banner.action", in: window)
            XCTAssertEqual(opened.map(\.absoluteString), [guide])
            // The header must not name another state than the banner below it ("nicht erreichbar" over "veraltet").
            let header = try XCTUnwrap(window.contentView.flatMap { find("thismac.subtitle", in: $0) })
            let said = try XCTUnwrap((header as? NSObject)?.value(forKey: "accessibilityValue") as? String)
            XCTAssertTrue(said.hasPrefix(String(localized: "thismac.head.needsYou")), said)
        }
    }

    /// Lino, 18.12.: installing the runner belongs on the page, not into Terminal. The menu bar brings it along.
    func testAMissingRunnerIsInstalledByOneClickAndTheBannerGoesAway() async throws {
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        defer { NSApp.accessibilitySetValue(false, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")) }
        func missing(_ change: @escaping (inout [String: Any]) -> Void = { _ in }) -> ThisMacSnapshot {
            ThisMacPreviewData.snapshot(runs: false) {
                $0.removeValue(forKey: "runner")
                $0["runnerError"] = "Der Runner fehlt auf diesem Mac"
                $0["runnerMissing"] = true
                $0["runnerInstallable"] = true
                $0["bindings"] = [Any]()
                change(&$0)
            }
        }
        let installed = ThisMacPreviewData.snapshot(runs: false) {
            $0["runner"] = ["paired": false, "runs": [Any]()] as [String: Any]
            $0["bindings"] = [Any]()
        }
        XCTAssertEqual(ThisMacStatus(snapshot: missing(), offline: false).banner, .installRunner)
        XCTAssertEqual(ThisMacStatus(snapshot: missing { $0["runnerInstallable"] = false }, offline: false).banner,
                       .runner("Der Runner fehlt auf diesem Mac"), "without a runner to bring along, the guide stays")

        for dark in [false, true] {
            let menu = Menu()
            menu.answer = missing()
            let model = model(menu)
            await model.loadMac()
            let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
            let window = offscreen(NavigationStack { ThisMacView(model: model, live: false) }.environment(app),
                                   size: NSSize(width: 900, height: 660), dark: dark)
            defer { window.close() }
            let view = try XCTUnwrap(window.contentView)
            func button() -> AnyObject? { find("thismac.banner.action", in: view) }
            try await waitForBanner(true, in: window)
            try await capture("runner-installieren-vorher", window, dark: dark)
            XCTAssertNil(find("thismac.pause", in: view), "nothing runs without a runner, so nothing to pause")
            XCTAssertNil(find("thismac.tabs", in: view), "installing is the only thing to do here")

            // Without the right to install there is no click to lead to, so the page stays.
            model.agents.forbidden = true
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertNotNil(find("thismac.tabs", in: view), "view only: nothing to install, still something to view")
            try await capture("ohne-runner-nur-ansehen", window, dark: dark)
            menu.answer = installed
            await model.loadMac()
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertNil(find("thismac.banner.action", in: view), "the runner arrived, nothing left to install")
            try await capture("ohne-runner-nur-ansehen-danach", window, dark: dark)
            menu.answer = missing()
            await model.loadMac()
            model.agents.forbidden = false
            try await Task.sleep(for: .milliseconds(300))

            // While the menu bar installs, the button waits; it is free again when the answer names a failure.
            menu.answer = missing { $0["error"] = "Der Runner ließ sich nicht installieren: kein Platz" }
            menu.hold = true
            try await press("thismac.banner.action", in: window)
            XCTAssertEqual(menu.actions, [.installRunner])
            XCTAssertTrue(model.busy)
            XCTAssertEqual(button()?.isAccessibilityEnabled?(), false, "no second click while it installs")
            try await capture("runner-installieren-waehrend", window, dark: dark)
            menu.hold = false
            for _ in 0..<40 where model.busy { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(model.errorDetail, "Der Runner ließ sich nicht installieren: kein Platz")
            XCTAssertEqual(button()?.isAccessibilityEnabled?(), true, "the spinner is gone, the click can be repeated")
            model.errorKey = nil
            model.errorDetail = nil

            // Nothing new: the runner is still missing, the banner stays.
            await model.loadMac()
            try await waitForBanner(true, in: window)

            // The menu bar stops answering during the install: no waiting button stays behind.
            menu.answer = nil
            await model.perform(.installRunner)
            XCTAssertFalse(model.busy)
            XCTAssertEqual(model.menu, .unavailable(.running))

            menu.answer = installed
            await model.loadMac()
            try await waitForBanner(false, in: window)
            XCTAssertTrue(model.showsSetup, "the next step is „Mac koppeln“")
            XCTAssertNotNil(find("thismac.setup.pair", in: view))
            try await capture("runner-installieren-nachher", window, dark: dark)

            // With a runner the page is back.
            menu.answer = ThisMacPreviewData.snapshot()
            await model.loadMac()
            try await waitForBanner(false, in: window)
            XCTAssertNotNil(find("thismac.pause", in: view))
            XCTAssertNotNil(find("thismac.tabs", in: view))
        }
    }

    func testTheRunnerBannersTitleFitsEveryProblemTheMenuBarReports() throws {
        // The text below is the menu bar's own sentence ("fehlt", "antwortet nicht", a runner error), so the title names no cause.
        for (language, title) in [("de", "Der Runner hat ein Problem"), ("en", "The runner has a problem")] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let text = try XCTUnwrap(Bundle(path: path)).localizedString(forKey: "thismac.runnerProblem", value: nil, table: nil)
            XCTAssertEqual(text, title, language)
        }
    }

    /// The page asks the menu bar every 5 s: a banner stays while nothing new comes and goes without a click once the
    /// runner, or the new menu bar, answers.
    func testTheGuideBannersGoAwayOnceTheRunnerOrTheNewMenuBarAnswers() async throws {
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        defer { NSApp.accessibilitySetValue(false, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")) }
        keepSavedServer()
        let noRunner = ThisMacPreviewData.snapshot(runs: false) {
            $0.removeValue(forKey: "runner")
            $0["runnerError"] = "Der Runner fehlt auf diesem Mac"
        }
        // nil is a menu bar that does not answer: with the old protocol installed, that is the outdated one.
        let cases: [(name: String, installation: WatchdogInstallation, broken: ThisMacSnapshot?)] =
            [("runner", .running, noRunner), ("menueleiste", .outdated, nil)]
        for dark in [false, true] {
            for one in cases {
                let menu = Menu()
                menu.answer = ThisMacPreviewData.snapshot(now: Date(timeIntervalSinceNow: -420))
                let model = model(menu, installation: one.installation)
                let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
                app.serverURL = "" // no server: the page only talks to the menu bar
                let window = offscreen(NavigationStack { ThisMacView(model: model) }.environment(app),
                                       size: NSSize(width: 900, height: 660), dark: dark)
                defer { window.close() }

                try await waitForBanner(false, in: window)
                try await capture("\(one.name)-vorher", window, dark: dark)

                menu.answer = one.broken
                try await waitForBanner(true, in: window)
                try await capture("\(one.name)-waehrend", window, dark: dark)

                // Nothing new: the same answer again leaves the banner where it is.
                await model.loadMac()
                try await waitForBanner(true, in: window)

                if one.broken != nil {
                    // A failed reload: the menu bar is silent now, the page says that instead and keeps the last answer.
                    menu.answer = nil
                    await model.loadMac()
                    XCTAssertEqual(model.menu, .unavailable(.running))
                    XCTAssertEqual(model.snapshot?.runnerError, "Der Runner fehlt auf diesem Mac")
                    try await waitForBanner(true, in: window)
                } else {
                    XCTAssertEqual(model.menu, .unavailable(.outdated))
                }

                // Recovered; no click and no call from the test, only the page's own next round.
                menu.answer = ThisMacPreviewData.snapshot()
                try await waitForBanner(false, in: window)
                XCTAssertEqual(model.menu, .ready)
                XCTAssertNil(model.status.banner)
                try await capture("\(one.name)-nachher", window, dark: dark)
            }
        }
    }

    /// Waits through at least one round of the page's 5 s loop.
    private func waitForBanner(_ shown: Bool, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) async throws {
        let view = try XCTUnwrap(window.contentView)
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(100))
            if (find("thismac.banner.action", in: view) != nil) == shown { return }
        }
        XCTFail(shown ? "das Band fehlt" : "das Band bleibt stehen", file: file, line: line)
    }

    private func find(_ identifier: String, in element: AnyObject, depth: Int = 0) -> AnyObject? {
        if (element.accessibilityIdentifier?() ?? "") == identifier { return element }
        guard depth < 40 else { return nil }
        for child in element.accessibilityChildren?() ?? [] {
            if let hit = find(identifier, in: child as AnyObject, depth: depth + 1) { return hit }
        }
        return nil
    }

    private func press(_ identifier: String, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<40 {
            if let view = window.contentView, let element = find(identifier, in: view) {
                _ = element.accessibilityPerformPress?()
                try await Task.sleep(for: .milliseconds(200))
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("nicht gefunden: \(identifier)", file: file, line: line)
    }

    // MARK: Rendered states

    func testRenderLight() async throws { try await renderAll(dark: false) }
    func testRenderDark() async throws { try await renderAll(dark: true) }

    private func renderAll(dark: Bool) async throws {
        let running = ThisMacPreviewData.running
        try await render("auftraege", ThisMacPreviewData.model(), dark: dark)
        try await render("detail", ThisMacPreviewData.model(), selected: running, dark: dark)

        let cancelling = ThisMacPreviewData.model()
        await cancelling.cancel(try XCTUnwrap(cancelling.board.row(running))) { _ in }
        try await render("abbruch-laeuft", cancelling, selected: running, dark: dark)

        // The server and the runner confirmed: the job is cancelled and no run is open any more.
        let menu = Menu()
        menu.answer = ThisMacPreviewData.snapshot()
        let agents = ThisMacPreviewData.agents()
        let done = model(menu, agents: agents)
        await done.loadMac()
        await done.cancel(try XCTUnwrap(done.board.row(running))) { _ in }
        menu.answer = ThisMacPreviewData.snapshot(runs: false)
        agents.jobs = [ThisMacPreviewData.job(running, 0, "cancelled", "Anmeldung: Lesebreite für Formulare")]
        await done.loadMac()
        XCTAssertEqual(done.board.row(running)?.cancel, .confirmed)
        try await render("abgebrochen", done, selected: running, dark: dark)

        try await render("angehalten", ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["pausedSince"] = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-600))
        }), dark: dark)
        for (name, level, free) in [("speicher-voll", "rot", 9), ("speicher-knapp", "gelb", 38)] {
            let queued = ThisMacPreviewData.job(UUID(), 3, "queued", "Statistik: Ladezeit prüfen", project: "Dashboard")
            let model = ThisMacPreviewData.model(ThisMacPreviewData.snapshot(runs: false) {
                $0["diskLevel"] = level; $0["diskFreeGB"] = free
            }, agents: ThisMacPreviewData.agents([queued]))
            model.planned = [queued.job.taskID: Calendar.current.date(bySettingHour: 4, minute: 15, second: 0, of: Date())!]
            try await render(name, model, dark: dark)
        }

        // Cancelled and failed jobs: their own group, never under „Fertig“.
        let ended = ThisMacPreviewData.agents([
            ThisMacPreviewData.job(ThisMacPreviewData.finished, 2, "awaiting_review", "Kalender: Woche beginnt am Montag"),
            ThisMacPreviewData.job(UUID(), 0, "cancelled", "Anmeldung: Lesebreite für Formulare"),
            ThisMacPreviewData.job(UUID(), 1, "failed", "Export: CSV mit Umlauten"),
        ])
        try await render("nicht-fertig", ThisMacPreviewData.model(agents: ended), dark: dark)
        try await render("fertig-detail", ThisMacPreviewData.model(agents: ended), selected: ThisMacPreviewData.finished, dark: dark)

        let silentRun = ThisMacPreviewData.snapshot {
            guard var runner = $0["runner"] as? [String: Any], var runs = runner["runs"] as? [[String: Any]] else { return }
            runs[0]["phase"] = "needsReconciliation"
            let format = ISO8601DateFormatter()
            runs[0]["steps"] = [(64.0, "Gestartet"), (58, "Dateien geändert"), (49, "Tests laufen")].map {
                ["at": format.string(from: Date().addingTimeInterval(-$0.0 * 60)), "text": $0.1]
            }
            runner["runs"] = runs; $0["runner"] = runner
        }
        try await render("unklar", ThisMacPreviewData.model(silentRun), selected: running, dark: dark)

        try await render("veraltet", ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["statusProblem"] = "Statusdatei ist 42 min alt"
            $0["checkedAt"] = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-42 * 60))
        }), dark: dark)

        let lost = Menu()
        lost.answer = ThisMacPreviewData.snapshot()
        let unreached = model(lost)
        await unreached.loadMac()
        let target = try XCTUnwrap(unreached.board.row(running))
        lost.answer = nil
        await unreached.cancel(target) { _ in throw APIError.transport("offline") }
        try await render("abbruch-nicht-angekommen", unreached, selected: running, dark: dark)

        try await renderSidebar(dark: dark)

        let offline = ThisMacPreviewData.agents()
        offline.offline = true
        try await render("offline", ThisMacPreviewData.model(agents: offline), dark: dark)

        try await render("einrichten", ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["runner"] = ["paired": false, "runs": [Any]()]
        }, agents: ThisMacPreviewData.agents([])), dark: dark)
        // While pairing: the button waits and a spinner says so.
        let pairingModel = ThisMacPreviewData.model(ThisMacPreviewData.snapshot {
            $0["runner"] = ["paired": false, "runs": [Any]()]
        }, agents: ThisMacPreviewData.agents([]))
        let slow = Task {
            await pairingModel.pair(server: "https://todo.linolaske.de", name: "MacBook Pro",
                                    issue: { _ in try await Task.sleep(for: .seconds(600)); throw CancellationError() },
                                    discard: { _ in })
        }
        while !pairingModel.busy { await Task.yield() }
        try await render("einrichten-koppelt", pairingModel, dark: dark)
        slow.cancel()
        _ = await slow.value
        // Setup without Terminal (package 4): after pairing, the empty folder list, after approving, the sheets.
        let weather: (inout [String: Any]) -> Void = {
            $0["bindings"] = [["id": ThisMacPreviewData.binding.uuidString, "projectID": ThisMacPreviewData.project.uuidString,
                               "label": "weather", "repositoryKey": Self.key.uuidString.lowercased(),
                               "folder": ThisMacPath.home + "/Projekte/weather"]]
        }
        let pairing = Menu()
        pairing.answer = ThisMacPreviewData.snapshot(runs: false) { $0["bindings"] = [Any]() }
        let paired = model(pairing, agents: ThisMacPreviewData.agents([]))
        await paired.pair(server: "https://todo.linolaske.de", name: "MacBook Pro", issue: { _ in
            RunnerPairing(deviceID: ThisMacPreviewData.device, code: "code-123456", expiresAt: Date())
        }, discard: { _ in })
        try await render("einrichten-gekoppelt", paired, dark: dark, project: "Wetter")
        try await render("ordner-leer", ThisMacPreviewData.model(ThisMacPreviewData.snapshot(runs: false) { $0["bindings"] = [Any]() },
                                                                 agents: ThisMacPreviewData.agents([])),
                         tab: .folders, dark: dark, project: "Wetter")
        let approving = Menu()
        approving.answer = approvedSnapshot()
        let added = model(approving, agents: ThisMacPreviewData.agents([]))
        await added.loadMac()
        await added.addFolder("/Users/x/Projekte/weather", projectID: ThisMacPreviewData.project, command: []) { _, _, _, _ in
            approving.answer = ThisMacPreviewData.snapshot(runs: false, weather)
        }
        await added.loadMac()
        try await render("ordner-freigegeben", added, tab: .folders, dark: dark, project: "Wetter")
        let choices = [ThisMacProjectChoice(id: ThisMacPreviewData.project, name: "Wetter")]
        let folder = ThisMacPath.home + "/Projekte/weather"
        try await snapshot("blatt-freigeben", ThisMacFolderSheet(mode: .approve(projects: choices), path: folder, cancel: {}) { _, _ in },
                           size: NSSize(width: 400, height: 260), dark: dark)
        try await snapshot("blatt-aendern", ThisMacFolderSheet(mode: .change(project: "Wetter"), path: folder, command: "swift test",
                                                              cancel: {}, remove: {}) { _, _ in },
                           size: NSSize(width: 400, height: 230), dark: dark)
        try await snapshot("freigabe-entfernen", ThisMacRemoveConfirm(folder: "weather", project: "Wetter", back: {}, confirm: {}),
                           size: NSSize(width: 400, height: 160), dark: dark)
        try await render("leer", ThisMacPreviewData.model(ThisMacPreviewData.snapshot(runs: false), agents: ThisMacPreviewData.agents([])), dark: dark)
        let loading = ThisMacPreviewData.agents([])
        loading.loaded = false
        try await render("laedt", ThisMacPreviewData.model(agents: loading), dark: dark)

        let silent = model(Menu(), installation: .stopped(URL(fileURLWithPath: "/Applications/Todolino Waechter.app")))
        await silent.loadMac()
        try await render("menueleiste-laeuft-nicht", silent, dark: dark)
        let outdated = model(Menu(), installation: .outdated)
        await outdated.loadMac()
        try await render("menueleiste-veraltet", outdated, dark: dark)
        let without = Menu()
        without.answer = ThisMacPreviewData.snapshot(runs: false) {
            $0.removeValue(forKey: "runner")
            $0["runnerError"] = "Der Runner fehlt auf diesem Mac"
        }
        let noRunner = model(without, agents: ThisMacPreviewData.agents([]))
        await noRunner.loadMac()
        try await render("runner-fehlt", noRunner, dark: dark)

        // The right was taken away while the page was open: the jobs stay, nothing can be changed.
        let restricted = ThisMacPreviewData.agents()
        restricted.forbidden = true
        try await render("nur-ansehen", ThisMacPreviewData.model(agents: restricted), dark: dark)
        try await render("nur-ansehen-auftrag", ThisMacPreviewData.model(agents: restricted), selected: running, dark: dark)
        try await render("nur-ansehen-einstellungen", ThisMacPreviewData.model(agents: restricted), tab: .settings, dark: dark)

        try await render("ordner", ThisMacPreviewData.model(), tab: .folders, dark: dark)
        try await render("verlauf", ThisMacPreviewData.model(), tab: .history, dark: dark)
        try await render("einstellungen", ThisMacPreviewData.model(), tab: .settings, dark: dark)
        try await render("schmal", ThisMacPreviewData.model(), dark: dark, width: 390)
        try await snapshot("abbrechen-frage", ThisMacCancelConfirm(back: {}, confirm: {}), size: NSSize(width: 360, height: 142), dark: dark)
    }

    /// Setting `serverURL` is persisted; put the previous value back after the test.
    private func keepSavedServer() {
        let before = UserDefaults.standard.string(forKey: "serverBaseURL")
        addTeardownBlock { UserDefaults.standard.set(before, forKey: "serverBaseURL") }
    }

    private func render(_ name: String, _ model: ThisMacModel, tab: ThisMacTab = .jobs, selected: UUID? = nil,
                        dark: Bool, width: CGFloat = 900, project: String = "Todolino") async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.projects = ServerPreviewData.decode(#"[{"id":"\#(ServerPreviewData.project)","name":"\#(project)","version":1}]"#)
        // The first start prints the server in a command; other tests leave their fake address saved.
        keepSavedServer()
        app.serverURL = "https://todo.linolaske.de"
        let view = NavigationStack { ThisMacView(model: model, tab: tab, selected: selected, live: false) }
            .environment(app)
        try await snapshot(name, view, size: NSSize(width: width, height: 660), dark: dark)
    }

    /// The real sidebar next to the page, to show where „Dieser Mac“ is entered.
    private func renderSidebar(dark: Bool) async throws {
        let app = AppModel(tokenStoreForServer: { _ in InMemoryTokenStore() })
        app.selection = .runner
        let view = HStack(spacing: 0) {
            SidebarList(linking: false).frame(width: 250)
            Divider()
            NavigationStack { ThisMacView(model: ThisMacPreviewData.model(), live: false) }
        }
        .environment(app).environment(TaskMeta())
        try await snapshot("seitenleiste", view, size: NSSize(width: 1100, height: 660), dark: dark)
    }

    /// Never on screen, but tells SwiftUI it is the frontmost window. AppKit switches stay grey here anyway.
    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    private func offscreen(_ content: some View, size: NSSize, dark: Bool) -> NSWindow {
        let view = content
            .environment(\.locale, Locale(identifier: "de_DE"))
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
            .frame(width: size.width, height: size.height)
        let window = KeyWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = NSHostingView(rootView: view)
        window.orderBack(nil)
        return window
    }

    private func snapshot(_ name: String, _ content: some View, size: NSSize, dark: Bool) async throws {
        let window = offscreen(content, size: size, dark: dark)
        defer { window.close() }
        try await capture(name, window, dark: dark)
    }

    private func capture(_ name: String, _ window: NSWindow, dark: Bool) async throws {
        try await Task.sleep(for: .milliseconds(350))
        let host = try XCTUnwrap(window.contentView)
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = "\(dark ? "dunkel" : "hell")-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
