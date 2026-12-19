import CarrierCore

/// The ways into a scratch session that a view draws (the sidebar's Sessions row, the Sessions page's header and the Scratch group's +): whether a host can start one and how.
/// Each is shown only while a host offers scratch sessions, so a host without them shows none of them.
struct ScratchStart {
    /// Whether some host answers and has scratch sessions. Worked out when the value is made (`PanelView`'s body, which follows the hosts' offers), not read by a page: a page that
    /// published its header items from a read of the hosts left them on the header after it went.
    var available = false
    /// Whether `host` answers and has scratch sessions.
    var offered: (String) -> Bool = { _ in false }
    /// Opens New session with Scratch chosen, on `host` (nil: the host the rule picks).
    var start: (String?) -> Void = { _ in }

    /// The tooltip's key: ⌥⌘N, or whatever the person gave the action.
    static var shortcut: String? { ShortcutTable().combo(for: .newScratch)?.text }
}
