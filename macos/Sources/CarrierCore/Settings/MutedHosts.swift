import Foundation

// The hosts whose notifications the person turned off (docs/adr/server/0078). A mute is not a hide: hiding a host only takes it out of the sidebar and its sessions keep notifying; a muted host
// stays in the sidebar and in the status menu's list and says nothing: no banner, no reminder, nothing in the Dock badge, no dot on the menu bar icon. It is a preference of this app by host id
// (`notify.mutedHosts`, stored like `sidebar.hiddenHosts`), and This Mac cannot be muted, as it cannot be hidden.

/// The hosts that are really muted: the stored ids that are still a host the app has (a removed host's id is dropped when read) and are not This Mac.
public func mutedHosts(_ stored: Set<String>, among hosts: [HostLabel]) -> Set<String> {
    Set(hosts.filter { $0.isLocal == false && stored.contains($0.id) }.map(\.id))
}

/// The sessions that need a person and whose host may say so: `SessionRow.needsPerson` (listed, waiting, not the last row of a host that does not answer) on a host that is not muted. The one place the
/// Dock badge, the reminders, the status menu's header and the menu bar icon's dot take their count from; hiding a host in the sidebar does not change it.
public func sessionsNeedingYou(_ rows: [SessionRow], hosts: [HostLabel], mutedStored: Set<String>) -> [SessionRow] {
    let muted = mutedHosts(mutedStored, among: hosts)
    return rows.filter { $0.needsPerson && muted.contains($0.host) == false }
}

/// The label of the Dock icon: the count while something needs a person, and otherwise "DEV" in a development build, which would else lose it the first time the count is zero (a release build shows none).
public func dockBadgeLabel(count: Int, devBuild: Bool) -> String? {
    if count > 0 { return "\(count)" }
    return devBuild ? "DEV" : nil
}

extension AppPreferences {
    /// The ids of the hosts that were muted, as stored: it may still hold a host that was removed or This Mac, so what acts on it goes through `mutedHosts(_:among:)`.
    public var mutedHostIds: Set<String> { hostIds(value(Preference.notifyMutedHosts)) }

    /// Whether `host` is muted among `hosts`.
    public func isMuted(_ host: String, among hosts: [HostLabel]) -> Bool { mutedHosts(mutedHostIds, among: hosts).contains(host) }

    /// Mutes or unmutes a host of `hosts`. What is kept is the muted hosts that still exist, so the ids of removed hosts leave with it; This Mac and a host `hosts` does not list cannot be muted.
    public func setMuted(_ muted: Bool, host: String, among hosts: [HostLabel]) {
        var ids = mutedHosts(mutedHostIds, among: hosts)
        if muted, hosts.contains(where: { $0.id == host && $0.isLocal == false }) { ids.insert(host) } else { ids.remove(host) }
        store(storedHostIds(ids), for: Preference.notifyMutedHosts)
    }
}
