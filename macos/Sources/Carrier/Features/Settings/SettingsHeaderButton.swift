import CarrierCore

/// An action pill of the toolbar: what a screen with several of them (Watching's list, a repo's screen) puts there.
struct SettingsHeaderButton: Equatable {
    let title: String
    let icon: AppIcon
    var enabled = true
    var spinning = false
    var help = ""
    /// The screen's one main action, on accent glass (a project's New session here).
    var primary = false
    /// A toggle that is on (a project's Pinned): its icon takes the accent.
    var active = false
}
