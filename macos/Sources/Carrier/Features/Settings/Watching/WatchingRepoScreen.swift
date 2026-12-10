import CarrierCore
import CarrierUI
import SwiftUI

/// A repository's screen, a group for each thing it says or does, in the order of what a person comes here for: how it stands (Status), who works there (the rail of Roles, each role opening its own screen, then the extra reviewers it runs, chosen and edited here when the engine can write them), what it is (the project, the clone, GitHub) and, last and apart,
/// Stop watching. Open on GitHub is the toolbar's.
struct RepoScreen: View {
    let row: RepoRow
    let status: RepoStatus
    /// The name of the project whose origin is this repository; nil when none is.
    let project: String?
    /// The repository's roles as it has them, the ones it has settings of its own for, and its extra reviewers (which list, and who runs); nil while the file does not read.
    let roles: (page: RolesPage, own: Set<RoleSlot>, extras: RepoExtraReviewers, reviewers: [RoleRow])?
    let icons: [String: String]
    /// What changes the repo's extra reviewers; nil while the file does not read.
    let editor: ExtrasEditor?
    let openProject: () -> Void
    let openRole: (RoleSlot) -> Void
    let stop: () -> Void

    var body: some View {
        SettingsGroup(id: "status", title: Copy.watchingGroupStatus()) {
            if let note = status.note {
                SettingsTabRow(id: "epics", title: Copy.watchingEpics(), detail: note, first: true) { EmptyView() }
            } else {
                SettingsTabRow(id: "epics", title: Copy.watchingEpics(), detail: epics, first: true) { EmptyView() }
                SettingsTabRow(id: "last-check", title: Copy.watchingLastCheck(), detail: row.health == .error ? "" : status.lastCheck ?? "", problem: row.health == .error ? status.lastCheck : nil) { EmptyView() }
            }
        }
        if let roles {
            SettingsGroup(id: "who-works-here", title: Copy.watchingGroupWho(), footer: Copy.watchingWhoFooter()) {
                EpicRail(page: roles.page, readiness: rolesReadiness(roles.page), icons: icons, own: roles.own, open: openRole)
            }
            if let editor {
                RepoMoreReviewers(repo: row.name, extras: roles.extras, reviewers: roles.reviewers, page: roles.page, icons: icons, editor: editor)
            }
        }
        SettingsGroup(id: "repository", title: Copy.watchingGroupRepository()) {
            SettingsTabRow(id: "project", title: Copy.watchingProject(), detail: project ?? Copy.watchingNotAProject(), first: true) {
                Button(project == nil ? Copy.watchingAddProject() : Copy.watchingOpenProject(), action: openProject)
            }
            if let clonePath = status.clonePath {
                SettingsTabRow(id: "clone", title: Copy.watchingClone(), detail: tildePath(clonePath), mono: true) {
                    if status.canRevealClone {
                        Button(Copy.watchingReveal()) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: clonePath)]) }
                    }
                }
            }
            SettingsTabRow(id: "on-github", title: Copy.watchingOnGitHub(), detail: status.gitHubURL.map { "github.com\($0.path)" } ?? "", mono: true) { EmptyView() }
        }
        SettingsGroup(title: "") {
            SettingsTabRow(id: "stop-watching", title: Copy.watchingStopTitle(), detail: Copy.watchingStopDetail(), first: true) {
                Button(role: .destructive, action: stop) { Text(Copy.watchingStopButton()) }
            }
        }
    }

    /// What the repository has in flight, with a word for none.
    private var epics: String {
        guard let epics = row.epics, epics.isNone == false else { return Copy.watchingNone() }
        return epics.line(separator: ", ")
    }
}
