import Foundation

/// What `ssh` says each host named by a remote reaches (`git@github.com-work:o/n.git` reaches `github.com` when the person's ssh config says so), asked once for each host and
/// kept, as the sessions service does (`sshHost` in `src/sessions/git.ts`). The Projects list is read synchronously, so `known` only answers from what is kept and notes the host
/// it did not know; `resolvePending` asks `ssh -G` for those, off the caller's thread, and says whether it learned anything. ponytail: asked once per host for the life of the
/// app, so a change in the ssh config needs a restart, as in the host.
public final class SSHHostAliases: @unchecked Sendable {
    private let runner: (any ProcessRunner)?
    /// How long a caller that needs the answer (Add, Locate…) waits for `ssh` before it decides with what it knows.
    public let patience: Duration
    private let failureLifetime: TimeInterval
    private let now: @Sendable () -> Date
    private let lock = NSLock()
    /// What each host reaches; `failedAt` is set when `ssh` could not say and the host stands for itself, until `failureLifetime` has passed.
    private var reached: [String: (host: String, failedAt: Date?)] = [:]
    private var pending: Set<String> = []
    private var asking: Set<String> = []

    /// `runner` is what starts `ssh`; nil asks nothing, and every alias stays unknown.
    public init(runner: (any ProcessRunner)?, patience: Duration = .seconds(6), failureLifetime: TimeInterval = 60, now: @escaping @Sendable () -> Date = { Date() }) {
        self.runner = runner
        self.patience = patience
        self.failureLifetime = failureLifetime
        self.now = now
    }

    /// The host `ssh` reaches for `host` when it was asked already; nil otherwise, and the host is noted to be asked for by `resolvePending`.
    public func known(_ host: String) -> String? {
        lock.withLock {
            // an answer stands; so does a failure, until its lifetime is over
            if let answer = reached[host], answer.failedAt.map({ now().timeIntervalSince($0) < failureLifetime }) ?? true { return answer.host }
            if runner != nil, asking.contains(host) == false { pending.insert(host) }
            return nil
        }
    }

    public var hasPending: Bool { lock.withLock { pending.isEmpty == false } }

    /// Asks `ssh -G` for each host noted by `known`; true when it asked for any. A host `ssh` cannot say (it fails, is not there or takes too long) stands for itself, as in the sessions service, and is asked again only after `failureLifetime`: otherwise one slow answer would keep a project from being recognised until the app restarts. An answer is kept.
    public func resolvePending() async -> Bool {
        let hosts = lock.withLock { () -> [String] in
            let taken = pending.sorted()
            asking.formUnion(taken)
            pending = []
            return taken
        }
        guard let runner, hosts.isEmpty == false else { return false }
        for host in hosts {
            // `--` keeps the host an argument and not an option; `known` is only asked of hosts that start with a letter or a digit
            let command = ProcessCommand(program: "/usr/bin/ssh", arguments: ["-G", "--", host], environment: ProcessInfo.processInfo.environment, limit: 5)
            let answer = (try? await runner.run(command)).flatMap { $0.status == 0 && $0.timedOut == false ? hostname(in: $0.output) : nil }
            lock.withLock {
                reached[host] = (answer ?? host, answer == nil ? now() : nil)
                asking.remove(host)
            }
        }
        return true
    }

    private func hostname(in output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) where line.hasPrefix("hostname ") {
            let name = line.dropFirst("hostname ".count).trimmingCharacters(in: .whitespaces)
            if name.isEmpty == false, name.contains(" ") == false { return name }
        }
        return nil
    }
}
