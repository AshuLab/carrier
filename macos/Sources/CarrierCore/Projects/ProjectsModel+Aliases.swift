import Foundation

extension ProjectsModel {
    /// Asks `ssh` for the hosts of remotes that `reload` did not know, off the main thread, and reads the list again when it learned any. One question at a time: a host met
    /// while one runs is asked by the next, which that reading starts once this one has let go.
    func resolveAliases() {
        guard resolving == nil, aliases.hasPending else { return }
        resolving = Task { [aliases] in
            let learned = await aliases.resolvePending()
            resolving = nil
            if learned { reload() }
        }
    }

    /// Waits for the `ssh` questions the last reading started, if any, and for the readings that follow their answers.
    func settleAliases() async {
        while let asking = resolving { await asking.value }
    }

    /// Reads the list and waits until `ssh` has said where the host of `folder`'s origin goes, and those of the projects', when it was not asked before: what Add and Locate
    /// decide from (the same repository, a worktree folder that is another project's) is then what the person has, not what the cache knew a moment ago.
    /// It waits at most `aliases.patience`: an `ssh` that hangs (a `Match exec` in the config) must not hold Add, and the row catches up when it answers.
    func settleRemote(of folder: String) async {
        _ = remote(folder)
        reload()
        let deadline = ContinuousClock.now + aliases.patience
        while resolving != nil, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
    }
}
