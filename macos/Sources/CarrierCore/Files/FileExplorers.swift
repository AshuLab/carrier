import Foundation

/// The explorer of each session, made the first time it is asked for and kept while the app runs.
@MainActor public final class FileExplorers {
    private let hosts: SessionHosts
    private let memory: OptionsMemory
    private var models: [SessionKey: FileExplorerModel] = [:]

    public init(memory: OptionsMemory = .none, hosts: @escaping SessionHosts) { (self.memory, self.hosts) = (memory, hosts) }

    public func model(for key: SessionKey) -> FileExplorerModel {
        if let known = models[key] { return known }
        let made = FileExplorerModel(hosts: hosts, key: key, memory: memory)
        models[key] = made
        return made
    }

    /// The session left the list, archived or deleted: its model goes, and a deleted one is not kept again (the record is removed by `OptionsMemory.forget`).
    public func forget(_ key: SessionKey) {
        models[key]?.discard()
        models[key] = nil
    }
}
