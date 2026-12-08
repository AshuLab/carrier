import Foundation

/// What a click on a session's banner (or its row in the status menu) selects once the window is open: the session, or nothing.
///
/// A session is selected only when it can be shown: its host is registered (`hosts`, `AllSessions.labels`) and either lists it (`rows`, the last good ones of a host that does not answer too) or has not
/// answered yet (`.reading`: the app was just opened, so nothing says the session is gone). A host that was removed after the banner was posted, or one that answers and no longer lists the session, selects nothing:
/// the window opens as it was, with no selection on a session that has no row. A bare id from before sessions had a host is This Mac's (`SessionKey(stored:)`).
public func sessionToSelect(_ key: SessionKey, hosts: [HostLabel], rows: [SessionRow]) -> SessionKey? {
    guard let host = hosts.first(where: { $0.id == key.host }) else { return nil }
    if rows.contains(where: { $0.key == key }) { return key }
    return host.status == .reading ? key : nil
}
