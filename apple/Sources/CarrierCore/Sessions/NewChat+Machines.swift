import Foundation

// The first row of the phone's empty chat: the server the draft is on and, when there is a choice, the ones it could move to with what was written (docs/ios/new-session.md).

/// A server the draft of a new session could run on.
public struct NewChatMachine: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let icon: HostIcon
    /// The project's folder there, short of the home folder; nil for a Scratch session.
    public let path: String?
    /// What picking it chooses (`NewChat.choose`).
    public let choice: NewChatChoice
}

extension NewChat {
    /// The draft's server is down: the connection capsule says so, and the screen does not say it again.
    public var serverDown: Bool { draft.flatMap { picker.connections.connection(for: $0.hostId)?.downSince } != nil }

    /// The icon of the draft's server.
    public var machineIcon: HostIcon { draft.flatMap { picker.connections.connection(for: $0.hostId)?.icon } ?? .carrier }

    /// Where the draft could run instead, its own server among them: the servers that have its project (the latest used first), for a Scratch session those that can start one; empty when there is no choice.
    public var machines: [NewChatMachine] {
        guard let draft else { return [] }
        let found: [NewChatMachine] =
            if let project {
                picker.places(of: project).map {
                    NewChatMachine(id: $0.host, name: $0.hostName, icon: $0.hostIcon, path: abbreviatedSheetPath($0.row.path, home: $0.home), choice: .project($0))
                }
            } else if scratch {
                picker.scratchHosts.map { NewChatMachine(id: $0.id, name: $0.name, icon: $0.icon, path: nil, choice: .scratch(host: $0.id)) }
            } else {
                []
            }
        // a list without the server the draft is on would have nothing ticked: it is not a choice about this draft
        return found.count > 1 && found.contains { $0.id == draft.hostId } ? found : []
    }
}
