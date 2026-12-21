import CarrierCore
import CarrierUI
import SwiftUI

/// The sidebar's grouping and sorts, which its own menus change too (one preference, two controls), what each session row shows, and how the Terminal list is drawn (`TerminalListGroup`).
struct SidebarTabView: View {
    @AppStorage(Preference.sidebarGroupBy) private var groupBy
    @AppStorage(Preference.sidebarSessionSort) private var sessionSort
    @AppStorage(Preference.sidebarArchiveSort) private var archiveSort
    @AppStorage(Preference.sidebarHostStyle) private var hostStyle
    @AppStorage(Preference.sidebarRowIcon) private var showsIcon
    @AppStorage(Preference.sidebarRowBranch) private var showsBranch
    @AppStorage(Preference.sidebarRowPullRequest) private var showsPullRequest
    @AppStorage(Preference.sidebarRowDiff) private var showsDiff
    @AppStorage(Preference.sidebarRowProviders) private var showsProviders
    @AppStorage(Preference.sidebarRowAge) private var showsAge

    /// By host is offered, and taken while nothing was chosen, only with more than one host.
    private var hostCount: Int { HostConnections.shared.shown.count }

    private var shownSort: Binding<SessionSort> {
        Binding(
            get: { effectiveSessionSort(chosen: AppPreferences().isStored(Preference.sidebarSessionSort) ? sessionSort : nil, hostCount: hostCount) },
            set: { sessionSort = $0 }
        )
    }

    var body: some View {
        SettingsPageBody(reset: { AppPreferences().reset(.sidebar) }) {
            SettingsGroup(id: "order", title: Copy.sidebarSettingsOrder()) {
                SettingsTabRow(id: "group-epics-by", title: Copy.sidebarGroupEpicsBy(), detail: Copy.sidebarSettingsGroupEpicsByDetail(), first: true) {
                    picker(Copy.sidebarGroupEpicsBy(), selection: $groupBy, options: GroupBy.allCases) { $0.title }
                }
                SettingsTabRow(id: "sort-sessions", title: Copy.sessionsSort(), detail: Copy.sidebarSettingsSortSessionsDetail()) {
                    picker(Copy.sessionsSort(), selection: shownSort, options: offeredSessionSorts(hostCount: hostCount)) { $0.title }
                }
                SettingsTabRow(id: "host-color", title: Copy.sidebarSettingsHostStyle(), detail: Copy.sidebarSettingsHostStyleDetail()) {
                    SegmentedChoice(options: HostStyle.allCases.map { (value: $0, title: $0.title(), icon: nil as AppIcon?) }, selection: $hostStyle)
                }
                SettingsTabRow(id: "sort-the-archive", title: Copy.sidebarSettingsSortArchive(), detail: Copy.sidebarSettingsSortArchiveDetail()) {
                    picker(Copy.sidebarSettingsSortArchive(), selection: $archiveSort, options: ArchiveSort.allCases) { $0.title }
                }
            }
            SettingsGroup(id: "session-rows", title: Copy.sidebarSettingsSessionRows()) {
                SettingsTabRow(id: "project-icon", title: Copy.sidebarSettingsProjectIcon(), detail: Copy.sidebarSettingsProjectIconDetail(), first: true) {
                    Toggle(Copy.sidebarSettingsProjectIcon(), isOn: $showsIcon).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "branch", title: Copy.sidebarSettingsBranch(), detail: Copy.sidebarSettingsBranchDetail()) {
                    Toggle(Copy.sidebarSettingsBranch(), isOn: $showsBranch).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "pull-request", title: Copy.sidebarSettingsPullRequest(), detail: Copy.sidebarSettingsPullRequestDetail()) {
                    Toggle(Copy.sidebarSettingsPullRequest(), isOn: $showsPullRequest).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "lines-changed", title: Copy.sidebarSettingsLinesChanged(), detail: Copy.sidebarSettingsLinesChangedDetail()) {
                    Toggle(Copy.sidebarSettingsLinesChanged(), isOn: $showsDiff).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "providers", title: Copy.sidebarSettingsProviders(), detail: Copy.sidebarSettingsProvidersDetail()) {
                    Toggle(Copy.sidebarSettingsProviders(), isOn: $showsProviders).labelsHidden().toggleStyle(.switch)
                }
                SettingsTabRow(id: "age", title: Copy.sidebarSettingsAge(), detail: Copy.sidebarSettingsAgeDetail()) {
                    Toggle(Copy.sidebarSettingsAge(), isOn: $showsAge).labelsHidden().toggleStyle(.switch)
                }
                SettingsPreview {
                    VStack(spacing: Tokens.Space.none) {
                        ForEach(sessionRowSamples(), id: \.id) { SessionRowView(row: $0, showsWorkspace: true, roomy: true).allowsHitTesting(false) }
                    }
                }
            }
            TerminalListGroup()
        }
    }

    private func picker<Value: Hashable>(_ name: String, selection: Binding<Value>, options: [Value], title: @escaping (Value) -> String) -> some View {
        ChoicePopUp(label: name, options: options.map { (value: $0, title: title($0)) }, selection: selection)
    }
}
