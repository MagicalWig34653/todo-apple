import SwiftUI

#if DEBUG

/// Measures "notification tapped" to "question or review on screen" (card C7C51871). With `TODO_DEBUG_TIMING_FILE` set,
/// each tap appends the seconds to that host file.
@MainActor
enum PushTiming {
    private static var tappedAt: Date?

    /// `TODO_DEBUG_DELIVER_DELAY` 0 delivers during launch: that tap started the app, so it counts from the process start.
    static func tapped() {
        let environment = ProcessInfo.processInfo.environment
        tappedAt = environment["TODO_DEBUG_DELIVER_DELAY"] == "0" ? processStart ?? Date() : Date()
    }

    static func readable() {
        guard let tappedAt, let file = ProcessInfo.processInfo.environment["TODO_DEBUG_TIMING_FILE"] else { return }
        self.tappedAt = nil
        let line = String(format: "%.2f\n", -tappedAt.timeIntervalSinceNow)
        let old = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
        try? (old + line).write(toFile: file, atomically: true, encoding: .utf8)
    }

    /// The notification's own text on the card, before the server's question is there; written beside the timing file.
    static func noticeShown() {
        guard let tappedAt, let file = ProcessInfo.processInfo.environment["TODO_DEBUG_TIMING_FILE"] else { return }
        try? String(format: "%.2f\n", -tappedAt.timeIntervalSinceNow).write(toFile: file + ".notice", atomically: true, encoding: .utf8)
    }

    private static var processStart: Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return nil }
        let started = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000)
    }
}
#endif

extension View {
    /// Reports the moment the block a notification asked for stands on screen (debug builds only).
    @ViewBuilder func reportsPushReadable(_ active: Bool) -> some View {
        #if DEBUG && os(iOS)
        onGeometryChange(for: Bool.self) { proxy in
            let top = proxy.frame(in: .global).minY
            return active && top >= 0 && top < UIScreen.main.bounds.height * 0.7
        } action: { visible in if visible { PushTiming.readable() } }
        #else
        self
        #endif
    }
}
