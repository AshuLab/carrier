import Foundation

/// The rows of the Mac's Settings the iPhone draws too, by page. What is not named here is the Mac's alone, or comes from the iPhone itself (the text size).
public let phoneSettingsRows: [SettingsPage: Set<String>] = [
    .appearance: ["theme", "color-scheme", "accent-color", "icon-set", "icon-weight", "font", "size", "line-height", "ligatures", "wrap-long-lines", "line-numbers"],
    .chat: ["line-spacing", "message-spacing", "show-reasoning", "while-the-agent-works"],
    .general: ["time-format", "clock", "ask-before-deleting-a-session", "offline-cache"],
    .sidebar: ["project-icon", "branch", "pull-request", "lines-changed", "providers", "age"],
    .about: [],
]

/// A page's name on the iPhone, which has a list of sessions and no sidebar.
public func phonePageTitle(_ page: SettingsPage, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    page == .sidebar ? Copy.phoneSettingsSessionsList(bundle: bundle, locale: locale) : page.title(bundle: bundle, locale: locale)
}

/// The index of the iPhone: the Mac's entries it draws, and the cache, which only the phone has. Asking before a session is deleted is on General here, not on Chat.
public func phoneSettingsIndex(_ entries: [SettingsEntry] = settingsIndex) -> [SettingsEntry] {
    let cache = SettingsEntry(page: .general, groupID: "storage", group: Copy.phoneStorageTitle(), rowID: "offline-cache", title: Copy.phoneStorageCache(), keywords: "cache storage space")
    return (entries + [cache]).compactMap { entry in
        if entry.rowID == "ask-before-deleting-a-session" {
            return SettingsEntry(page: .general, groupID: entry.groupID, group: entry.group, rowID: entry.rowID, title: entry.title, detail: entry.detail, keywords: entry.keywords)
        }
        if entry.isPage, entry.page == .sidebar { return SettingsEntry(page: .sidebar, title: phonePageTitle(.sidebar), isPage: true) }
        let listed = entry.isPage ? phoneSettingsRows[entry.page] != nil : phoneSettingsRows[entry.page]?.contains(entry.rowID) == true
        return listed ? entry : nil
    }
}

/// Sessions of the preview of what a row shows: each has a branch, two providers and an age, so each switch has something to hide; one is finished
/// and one waits, which is where "Done" and "Needs you" take the age's place, and one has a pull request and one only the lines it changed.
public func sessionRowSamples(now: Date = Date()) -> [SessionRow] {
    [
        ("preview-idle", Copy.sidebarSettingsSampleIdle(), SessionState.idle, false, -11, SessionPullRequest?.none),
        ("preview-done", Copy.sidebarSettingsSampleDone(), .idle, true, -3, SessionPullRequest(number: 412, url: "https://github.com/AshuLab/carrier/pull/412", state: .open, checks: .passing)),
        ("preview-waiting", Copy.sidebarSettingsSampleWaiting(), .waiting, false, -26, nil),
    ].map { id, title, state, unread, minutes, pullRequest in
        SessionRow(
            id: id, title: title, workspace: "carrier", agent: "claude", state: state, updatedAt: now.addingTimeInterval(Double(minutes) * 60),
            branch: "fix/login-flake", folder: "/preview", providers: ["claude", "codex"], unread: unread,
            diff: pullRequest == nil ? (state == .idle && unread == false ? SessionDiff(added: 12, removed: 3) : nil) : SessionDiff(added: 86, removed: 12), pullRequest: pullRequest
        )
    }
}
