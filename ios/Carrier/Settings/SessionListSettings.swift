import CarrierCore
import CarrierUI
import SwiftUI

/// What each row of the sessions list shows: the Mac's Sidebar page, the part that is about its rows. The order and the groups are the list's own filter.
/// The switches have no screen of their own, so the one sample row stays above them.
struct SessionListSettings: View {
    @AppStorage(Preference.sidebarRowIcon) private var showsIcon
    @AppStorage(Preference.sidebarRowBranch) private var showsBranch
    @AppStorage(Preference.sidebarRowPullRequest) private var showsPullRequest
    @AppStorage(Preference.sidebarRowDiff) private var showsDiff
    @AppStorage(Preference.sidebarRowProviders) private var showsProviders
    @AppStorage(Preference.sidebarRowAge) private var showsAge

    var body: some View {
        // the list's own row, with everything it can show: the sample stays in sight while the switches under it are used
        SettingsGroup(id: "preview", title: "") {
            SessionRowView(row: sample, now: Date()).allowsHitTesting(false)
        }
        SettingsGroup(id: "session-rows", title: Copy.sidebarSettingsSessionRows(), footer: Copy.phoneSettingsStatesShow()) {
            row("project-icon", Copy.sidebarSettingsProjectIcon(), $showsIcon)
            row("branch", Copy.sidebarSettingsBranch(), $showsBranch)
            row("pull-request", Copy.sidebarSettingsPullRequest(), $showsPullRequest)
            row("lines-changed", Copy.sidebarSettingsLinesChanged(), $showsDiff)
            row("providers", Copy.sidebarSettingsProviders(), $showsProviders)
            row("age", Copy.sidebarSettingsAge(), $showsAge)
        }
    }

    /// The idle sample with the pull request and the lines of the finished one: it is the row that shows its age.
    private var sample: SessionRow {
        let samples = sessionRowSamples()
        var row = samples[0]
        row.pullRequest = samples[1].pullRequest
        row.diff = samples[1].diff
        return row
    }

    private func row(_ id: String, _ title: String, _ isOn: Binding<Bool>) -> some View {
        SettingsTabRow(id: id, title: title, detail: "") { Toggle(title, isOn: isOn).labelsHidden() }
    }
}
