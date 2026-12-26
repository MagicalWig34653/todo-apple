#if DEBUG && os(iOS)
import Foundation

/// Records every stretch in which the main thread does not answer for more than 100 ms (card C7C51871). With
/// `TODO_DEBUG_HANG_FILE` set, each one appends "<step> <wall ms> <main thread CPU ms>" to that host file; the step is what
/// `<file>.step` says at that moment (the UI test writes it). The CPU time tells a busy app from a busy machine.
enum HangMonitor {
    @MainActor static func startIfRequested() {
        guard let file = ProcessInfo.processInfo.environment["TODO_DEBUG_HANG_FILE"] else { return }
        let main = pthread_mach_thread_np(pthread_self())
        let thread = Thread {
            let answered = DispatchSemaphore(value: 0)
            while true {
                let started = DispatchTime.now(), cpu = cpuTime(main)
                DispatchQueue.main.async { answered.signal() }
                answered.wait()
                let wall = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
                if wall > 100 {
                    let step = (try? String(contentsOfFile: file + ".step", encoding: .utf8)) ?? "start"
                    let line = String(format: "%@|%.0f|%.0f\n", step, wall, (cpuTime(main) - cpu) * 1000)
                    let old = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
                    try? (old + line).write(toFile: file, atomically: true, encoding: .utf8)
                }
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        thread.qualityOfService = .userInteractive
        thread.start()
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
