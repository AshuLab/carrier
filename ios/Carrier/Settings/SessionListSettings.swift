import CarrierCore
import CarrierUI
import SwiftUI

/// What each row of the sessions list shows: the Mac's Sidebar page, the part that is about its rows. The order and the groups are the list's own filter.
struct SessionListSettings: View {
    @AppStorage(Preference.sidebarRowIcon) private var showsIcon
    @AppStorage(Preference.sidebarRowBranch) private var showsBranch
    @AppStorage(Preference.sidebarRowPullRequest) private var showsPullRequest
    @AppStorage(Preference.sidebarRowDiff) private var showsDiff
    @AppStorage(Preference.sidebarRowProviders) private var showsProviders
    @AppStorage(Preference.sidebarRowAge) private var showsAge

    var body: some View {
        // the sample first: it stays in sight while the switches under it are used
        SettingsGroup(id: "preview", title: "") {
            SettingsPreview {
                VStack(spacing: Tokens.Space.s8) {
                    ForEach(sessionRowSamples(), id: \.id) { SessionRowView(row: $0, now: Date()).allowsHitTesting(false) }
                }
            }
        }
        SettingsGroup(id: "session-rows", title: Copy.sidebarSettingsSessionRows()) {
            row("project-icon", Copy.sidebarSettingsProjectIcon(), Copy.sidebarSettingsProjectIconDetail(), $showsIcon)
            row("branch", Copy.sidebarSettingsBranch(), Copy.sidebarSettingsBranchDetail(), $showsBranch)
            row("pull-request", Copy.sidebarSettingsPullRequest(), Copy.sidebarSettingsPullRequestDetail(), $showsPullRequest)
            row("lines-changed", Copy.sidebarSettingsLinesChanged(), Copy.sidebarSettingsLinesChangedDetail(), $showsDiff)
            row("providers", Copy.sidebarSettingsProviders(), Copy.sidebarSettingsProvidersDetail(), $showsProviders)
            row("age", Copy.sidebarSettingsAge(), Copy.phoneSettingsAgeDetail(), $showsAge)
        }
    }

    private func row(_ id: String, _ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        SettingsTabRow(id: id, title: title, detail: detail) { Toggle(title, isOn: isOn).labelsHidden() }
    }
}
