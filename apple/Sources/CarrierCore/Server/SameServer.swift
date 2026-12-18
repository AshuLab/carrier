import Foundation

/// Which registered hosts are a server that an earlier host already is (docs/specs/server-front-door.md): This Mac added by its Tailscale address, or one server added twice, say the same `serverId`.
/// `hosts` is in the order the app lists them (This Mac first, then the registry's order) and the earlier host of an id is the one that stays; the result maps each later host to the host it repeats.
/// A host that does not say its id (nil or empty) is never the same as another. This is the one place that decides it: every list that draws or counts hosts goes through `HostConnections.duplicates`.
public func sameServerHosts(_ hosts: [(id: String, serverId: String?)]) -> [String: String] {
    var first: [String: String] = [:]
    var repeated: [String: String] = [:]
    for host in hosts {
        guard let serverId = host.serverId, serverId.isEmpty == false else { continue }
        if let kept = first[serverId] { repeated[host.id] = kept } else { first[serverId] = host.id }
    }
    return repeated
}
