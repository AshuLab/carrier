import Darwin
import Foundation

/// Collects shells' exit statuses, so none is left a zombie.
/// A session that closes hangs up its shell and hands the pid here; the reaper waits for the exit without blocking.
final class ChildReaper {
    static let shared = ChildReaper()
    private var waiting: [pid_t: DispatchSourceProcess] = [:]

    func reap(_ pid: pid_t) {
        guard pid > 0, waiting[pid] == nil else { return }
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in
            self?.waiting[pid]?.cancel()
            self?.waiting[pid] = nil
            Self.collect(pid) { _ in }
        }
        waiting[pid] = source
        source.resume()
        // It may have exited before the source started watching: try now as well.
        if Self.tryCollect(pid) != nil {
            source.cancel()
            waiting[pid] = nil
        }
    }

    func isWaiting(for pid: pid_t) -> Bool { waiting[pid] != nil }

    /// Collects an exited child and hands its exit code (128 + signal when one ended it) to `done` on the main thread;
    /// nil when it is not ours. The exit notice can come a moment before the child can be collected, so this retries
    /// for a short while instead of leaving a zombie or reporting a wrong status.
    static func collect(_ pid: pid_t, attempts: Int = 50, done: @escaping (Int32?) -> Void) {
        if let result = tryCollect(pid) {
            done(result.status)
            return
        }
        guard attempts > 0 else {
            NSLog("CarrierTerminal: shell \(pid) reported its exit but could not be collected")
            done(nil)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(10)) { collect(pid, attempts: attempts - 1, done: done) }
    }

    /// nil while the child has not exited yet; `status` nil when it is not ours to collect.
    private static func tryCollect(_ pid: pid_t) -> (status: Int32?, Void)? {
        var status: Int32 = 0
        let result = waitpid(pid, &status, WNOHANG)
        if result == pid { return (exitCode(status), ()) }
        if result < 0, errno == ECHILD { return (nil, ()) }
        return nil
    }

    /// The exit code, or 128 + the signal that ended it, as shells report it.
    static func exitCode(_ status: Int32) -> Int32 {
        (status & 0x7F) == 0 ? (status >> 8) & 0xFF : 128 + (status & 0x7F)
    }
}
