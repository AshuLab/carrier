import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The groups of a project's page that are not its worktrees: where it is, what a new session there starts with, whether Carrier watches it, and Remove.

extension ProjectDetailView {
    /// Where the folder is, and the repository when it has one. Finder shows the folders of this Mac only, so another host's folder is copied, not revealed.
    var locationGroup: some View {
        SettingsGroup(title: Copy.projectsLocation()) {
            SettingsTabRow(title: Copy.projectsFolder(), detail: row.path, first: true, mono: true) {
                if model.hostIsHere {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: hostFolder(row.path, home: model.home))])
                    } label: { Label(Copy.projectsReveal(), icon: .folder).labelStyle(.titleAndIcon) }
                        .buttonStyle(SecondaryCapsuleButtonStyle()).disabled(row.status != .ready)
                } else {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(hostFolder(row.path, home: model.home), forType: .string)
                    } label: { Label(Copy.projectsCopyPath(), icon: .copy).labelStyle(.titleAndIcon) }
                        .buttonStyle(SecondaryCapsuleButtonStyle())
                }
            }
            if let repo = row.repo, let url = URL(string: "https://github.com/\(repo)") {
                SettingsTabRow(title: Copy.projectsGitHub(), detail: repo, mono: true) {
                    Button { NSWorkspace.shared.open(url) } label: { Label(Copy.projectsOpenGitHub(), icon: .externalLink).labelStyle(.titleAndIcon) }
                        .buttonStyle(SecondaryCapsuleButtonStyle())
                }
            }
        }
    }

    /// What a session started in the project begins with. A folder that is gone changes nothing of it, so the card is dimmed.
    func newSessionsGroup(_ page: ProjectPage) -> some View {
        SettingsGroup(title: Copy.projectsNewSessionsHere()) {
            SettingsTabRow(title: Copy.projectsOffer(), detail: Copy.projectsOfferDetail(name: row.name), first: true) {
                Toggle(Copy.projectsOffer(), isOn: Binding(get: { row.hidden == false }, set: { shown in Task { await model.setHidden(shown == false, path: row.path) } }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini).disabled(writes.canChange == false).help(writes.reason() ?? "")
            }
            SettingsTabRow(id: "starts-with", title: Copy.projectsStartsWith(), detail: Copy.projectsStartsWithDetail()) {
                startPicker.disabled(writes.canChange == false).help(writes.reason() ?? "")
            }
            if page.git {
                SettingsTabRow(id: "work-in", title: Copy.projectsWorkIn(), detail: Copy.projectsWorkInDetail()) {
                    ChoicePopUp(label: Copy.projectsWorkIn(), options: workInOptions, selection: defaultBinding(.workIn, row.defaults.workIn?.projectValue))
                        .disabled(writes.canChange == false).help(writes.reason() ?? "")
                }
                SettingsTabRow(title: Copy.projectsBaseBranch(), detail: Copy.projectsBaseBranchDetail()) {
                    ChoicePopUp(label: Copy.projectsBaseBranch(), options: branchOptions, selection: defaultBinding(.baseBranch, row.defaults.baseBranch))
                        .disabled(writes.canChange == false).help(writes.reason() ?? "")
                }
            }
            // the last row opens the screen of the commands that run for a new worktree or after a clone
            NavigationRow(title: Copy.projectsActionsTitle(), detail: Copy.projectsActionsDetail(), action: openActions) {
                Text(projectActionsSummary(row.actions.count)).scaledFont(12).foregroundStyle(.secondary)
            }
        }
        // the Actions row only opens a screen; the screen is read-only for another host's project
        .opacity(row.status == .ready ? 1 : 0.55).allowsHitTesting(row.status == .ready)
    }

    /// The one switch that makes Carrier watch the project's repository on the project's host (its `owner/name` in that host's engine config), as the host says.
    var watchingGroup: some View {
        let watch = model.watchRow(repo: row.repo)
        return SettingsGroup(title: Copy.projectsWatchingGroup()) {
            SettingsTabRow(title: Copy.projectsLetWatch(), detail: watch.detail, first: true, problem: watch.problem) {
                Toggle(Copy.projectsLetWatch(), isOn: Binding(get: { watch.isOn }, set: { $0 ? setWatching(true) : (confirmingStop = true) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini).disabled(watch.canChange == false || writes.canChange == false).help(writes.reason() ?? "")
            }
        }
    }

    /// Takes the project out of Carrier, asking first; a project Carrier made also offers its files.
    var removeGroup: some View {
        let offersDisk = canDeleteFromDisk(origin: row.origin)
        let detail = offersDisk ? Copy.projectsRemoveDetailDisk(name: row.name) : Copy.projectsRemoveDetail()
        return SettingsGroup(title: Copy.projectsRemoveGroup()) {
            SettingsTabRow(title: Copy.projectsRemoveFromCarrier(), detail: detail, first: true) {
                Button(role: .destructive) { offersDisk ? (choosingRemove = true) : (confirmingRemove = true) } label: { Text(Copy.projectsRemoveEllipsis()) }
                    .buttonStyle(SecondaryCapsuleButtonStyle()).disabled(deleting || writes.canChange == false).help(writes.reason() ?? "")
            }
        }
    }
}
