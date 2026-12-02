import Foundation

/// What `ssh` says each host named by a remote reaches (`git@github.com-work:o/n.git` reaches `github.com` when the person's ssh config says so), asked once for each host and
/// kept, as the chat host does (`sshHost` in `src/chat/git.ts`). The Projects list is read synchronously, so `known` only answers from what is kept and notes the host
/// it did not know; `resolvePending` asks `ssh -G` for those, off the caller's thread, and says whether it learned anything. ponytail: asked once per host for the life of the
/// app, so a change in the ssh config needs a restart, as in the host.
public final class SSHHostAliases: @unchecked Sendable {
    private let runner: (any ProcessRunner)?
    private let lock = NSLock()
    private var reached: [String: String] = [:]
    private var pending: Set<String> = []
    private var asking: Set<String> = []

    /// `runner` is what starts `ssh`; nil asks nothing, and every alias stays unknown.
    public init(runner: (any ProcessRunner)?) {
        self.runner = runner
    }

    /// The host `ssh` reaches for `host` when it was asked already; nil otherwise, and the host is noted to be asked for by `resolvePending`.
    public func known(_ host: String) -> String? {
        lock.withLock {
            if let answer = reached[host] { return answer }
            if runner != nil, asking.contains(host) == false { pending.insert(host) }
            return nil
        }
    }

    public var hasPending: Bool { lock.withLock { pending.isEmpty == false } }

    /// Asks `ssh -G` for each host noted by `known`; true when it asked for any. A host `ssh` cannot say (it fails, is not there or takes too long) stands for itself, as in the chat host, and is not asked again.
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
                reached[host] = answer ?? host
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

extension ProjectsModel {
    /// Asks `ssh` for the hosts of remotes that `reload` did not know, off the main thread, and reads the list again when it learned any. One at a time.
    func resolveAliases() {
        guard resolving == nil, aliases.hasPending else { return }
        resolving = Task { [aliases] in
            if await aliases.resolvePending() { reload() }
            resolving = nil
        }
    }

    /// Waits for the `ssh` question the last reading started, if any, and for the reading that follows its answer.
    func settleAliases() async {
        await resolving?.value
    }
}
