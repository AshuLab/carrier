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
}
