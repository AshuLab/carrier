import CarrierCore
import SwiftUI

/// Under a linked host in Remote Hosts: the servers that may use it, each to be removed (docs/adr/server/0120). The screen reads `users` (`readUsers`), so it reads them again each time it shows.
public struct HostUsersGroup: View {
    let record: ServerRecord
    @Binding var users: HostUsers?
    @State private var removing: Set<String> = []
    @State private var problem: String?
    private let connections = HostConnections.shared

    public init(record: ServerRecord, users: Binding<HostUsers?>) {
        self.record = record
        _users = users
    }

    public var body: some View {
        // a host that never said its id was never given to a server
        if let serverId = connections.serverId(of: record) {
            SettingsGroup(title: Copy.hostUsersTitle(), footer: users?.unaskedWords()) {
                if let users {
                    if users.allowed.isEmpty {
                        let all = users.unasked.isEmpty
                        SettingsTabRow(title: all ? Copy.hostUsersNone() : Copy.hostUsersNoneAnswered(), detail: all ? Copy.hostUsersNoneDetail() : "", first: true, wrapsDetail: true) {}
                    }
                    ForEach(users.allowed) { server in
                        SettingsTabRow(title: server.name, detail: "", first: server.id == users.allowed.first?.id) {
                            Button { remove(server, of: serverId) } label: { Text(Copy.serversRemove()) }
                                .buttonStyle(CarrierButtonStyle()).disabled(removing.contains(server.id)).accessibilityLabel(Copy.hostUsersRemoveLabel(server: server.name))
                        }
                    }
                } else {
                    SettingsTabRow(title: Copy.hostUsersAsking(), detail: "", first: true) { ProgressView().controlSize(.small) }
                }
            }
            .problem(problem)
        }
    }

    private func remove(_ server: HostUsers.Server, of serverId: String) {
        removing.insert(server.id)
        problem = nil
        Task {
            if await connections.disallow(server, using: serverId) { users?.allowed.removeAll { $0.id == server.id } } else { problem = Copy.hostUsersStillUses(server: server.name, host: record.name) }
            removing.remove(server.id)
        }
    }
}

extension View {
    /// Reads who may use `record` into `users`, each time the view shows.
    public func readUsers(of record: ServerRecord, into users: Binding<HostUsers?>) -> some View {
        let serverId = HostConnections.shared.serverId(of: record)
        return task(id: serverId) {
            users.wrappedValue = nil // rows of an earlier read could be removed while this one is on its way, and come back with it
            guard let serverId else { return }
            let read = await HostConnections.shared.users(of: serverId)
            // a screen that went, or a host that says another id now, has its own read
            if Task.isCancelled == false { users.wrappedValue = read }
        }
    }

    /// Says which servers kept the permission to use a host that was removed.
    public func keptPermissionsAlert() -> some View {
        let connections = HostConnections.shared
        let kept = connections.keptPermissions
        return alert(kept?.title() ?? "", isPresented: Binding(get: { kept != nil }, set: { if $0 == false { connections.toldKeptPermissions() } }), presenting: kept) { _ in
            Button(Copy.chatHostFailedOk()) {}
        } message: { kept in
            Text(kept.words())
        }
    }
}
