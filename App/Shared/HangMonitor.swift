#if DEBUG && os(iOS)
import SwiftUI
import TodoCore
import os
import UIKit

/// Records every stretch in which the main thread does not answer for more than 100 ms (card C7C51871). With
/// `TODO_DEBUG_HANG_FILE` set, each one appends "<step> <wall ms> <main thread CPU ms>" to that host file. The CPU time
/// tells a busy app from a busy machine. With `TODO_DEBUG_HANG_WALK` set, the app walks the measured steps itself: a UI
/// test that looks for elements makes the app build its whole accessibility tree, which would be recorded as a hang.
enum HangMonitor {
    private static let current = OSAllocatedUnfairLock(initialState: "start")
    private static var step: String {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    @MainActor static func startIfRequested(_ model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard let file = env["TODO_DEBUG_HANG_FILE"] else { return }
        if env["TODO_DEBUG_HANG_WALK"] != nil { Task { await walk(model, file: file) } }
        let main = pthread_mach_thread_np(pthread_self())
        let thread = Thread {
            let answered = DispatchSemaphore(value: 0)
            while true {
                let started = DispatchTime.now(), cpu = cpuTime(main), name = step
                DispatchQueue.main.async { answered.signal() }
                answered.wait()
                let wall = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
                if wall > 100 { append(String(format: "%@|%.0f|%.0f", name, wall, (cpuTime(main) - cpu) * 1000), to: file) }
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private static let fileLock = NSLock()
    private static func append(_ line: String, to file: String) {
        fileLock.withLock {
            let old = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
            try? (old + line + "\n").write(toFile: file, atomically: true, encoding: .utf8)
        }
    }

    /// Start, tab switches, the list with 1,500 cards, scrolling it, opening cards and one sync while idle.
    @MainActor private static func walk(_ model: AppModel, file: String) async {
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        for _ in 0..<240 where !model.initialDataLoaded { await wait(0.5) }
        await wait(8)
        step = "tabs"
        for _ in 0..<3 {
            for item in [SidebarItem.tasks, .projects, .feed] { model.selection = item; await wait(1.5) }
        }
        guard let project = model.projects.first(where: { $0.name == "Langliste" }) else { return append("error: no list", to: file) }
        step = "open list"
        model.selection = .projects
        await wait(1.5)
        model.selection = .project(project.id)
        await wait(5)
        step = "scroll"
        guard let list = longestScrollView() else { return append("error: no scroll view", to: file) }
        let page = list.bounds.height * 0.8
        for offset in Array(1...12) + [11, 9, 7, 5] {
            list.setContentOffset(CGPoint(x: 0, y: CGFloat(offset) * page), animated: true)
            await wait(0.5)
        }
        append("scrolled to \(Int(list.contentOffset.y)) of \(Int(list.contentSize.height))", to: file)
        step = "open card"
        for task in model.tasks.filter({ $0.projectID == project.id }).prefix(3) {
            model.path = [task]
            await wait(3)
            model.path = []
            await wait(2)
        }
        step = "idle"  // the sync every 30 s publishes all lists again
        await wait(65)
        append("done", to: file)
    }

    @MainActor private static func longestScrollView() -> UIScrollView? {
        var found: [UIScrollView] = []
        func collect(_ view: UIView) {
            if let scroll = view as? UIScrollView, view.window != nil { found.append(scroll) }
            view.subviews.forEach(collect)
        }
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).forEach(collect)
        return found.max { $0.contentSize.height < $1.contentSize.height }
    }

    private static func cpuTime(_ thread: mach_port_t) -> Double {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count) }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds + info.system_time.seconds) + Double(info.user_time.microseconds + info.system_time.microseconds) / 1_000_000
    }
}
#endif
