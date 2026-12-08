import Foundation

/// What the keep-awake of this Mac takes from a change of one host's sessions (docs/macos/keep-awake.md, "Whose work counts"). Keep-awake is the app's, per Mac, so only This Mac's own sessions can hold it:
/// the count of working ones when This Mac's host changed, 0 when it did not answer (its last rows are not work happening now), and nil, for a change that is none of its business, for any other host.
/// Nothing here reads which server is in use, and nothing counts rows across hosts, so two hosts that hold the same session id never meet.
public func keepAwakeWorking(for change: HostSessions) -> Int? {
    guard change.host == ServerChoice.thisMacID else { return nil }
    guard change.stale == false else { return 0 }
    return change.active.filter(\.isWorking).count
}
