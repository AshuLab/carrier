import CarrierCore
import CarrierUI
import SwiftUI

/// The Archive and the Snoozed sections, the same section for two lists: fixed in the sidebar's foot above Settings and outside the scrolling
/// list, there only while Sessions, Archive or Snoozed is the open section and only while it has a session. Its row (the count, and on hover
/// the magnifier, and the sort for the Archive) and, while `open`, its sessions under it, grouped (the Archive by age or by workspace, the
/// Snoozed by the day they come back), with the search field above them, up to about five rows before they scroll. The list slides open and
/// shut. Pressing the row opens and folds its list; the sessions above it stay.
struct FootSection: View {
    let kind: FootKind
    let sessions: Sessions
    @Binding var selection: Selection
    let open: Bool
    /// Pressing the row: opens the list, or folds it back to the row without changing what is selected.
    let toggle: () -> Void
    /// Choosing a session of the list; the shell keeps the section open, so the list the person chose from stays.
    let choose: (SessionKey) -> Void
    /// The last ⌘F: when it asks for Archive, its search field opens and takes the keyboard. The Snoozed has no ⌘F.
    let searchRequest: SearchRequest?
    /// The search field's text while it is open, nil while it is closed; not remembered between launches.
    @State private var query: String?
    @State private var contentHeight: CGFloat = 0
    @FocusState private var searching: Bool
    @AppStorage(Preference.sidebarArchiveListSort) private var sort
    @State private var sortOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The rows flying here: the count waits for each to land and pulses when it does.
    @Environment(SessionFlights.self) private var flights: SessionFlights?
    /// About five rows of a session (a row is about 38 points).
    private static let listHeight: CGFloat = 5 * 38
    /// What the sort menu offers: an archived session has no state to group by.
    private static let sorts: [SessionSort] = [.workspace, .age]

    private var archive: Bool { kind == .archive }

    /// How many sessions the section holds.
    private var held: Int { archive ? archivedCount(sessions.rows) : snoozedCount(sessions.rows) }

    private func openSearch() {
        // nothing to search while the section is empty
        guard held > 0 else { return }
        // the Archive's page is the one that shows what is found, and selecting it unfolds the Archive; the Snoozed is unfolded here, or the
        // field would be asked for and not drawn
        if archive { selection = .archive } else if open == false { toggle() }
        if query == nil { query = "" }
        searching = true
    }

    var body: some View {
        let held = held
        let title = archive ? Copy.archiveTitle() : Copy.snoozedTitle()
        let search = archive ? Copy.archiveSearch() : Copy.snoozedSearch()
        VStack(spacing: Tokens.Space.s2) {
            SidebarSectionRow(
                title: title, icon: archive ? .archive : .clock, selected: archive && selection == .archive, keepActions: sortOpen || query != nil,
                action: toggle, actions: {
                    let landed = held - (flights?.arriving(kind) ?? 0)
                    if landed > 0 {
                        Text("\(landed)").sidebarFont(.detail, weight: .semibold).monospacedDigit().foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                            .padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s1)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                            .animation(.snappy(duration: 0.2), value: landed)
                            .accessibilityLabel(archive ? Copy.archiveCount(count: held) : Copy.snoozedCount(count: held))
                    }
                }, hoverActions: {
                    IconButton(
                        icon: .search, name: search, enabled: held > 0, why: archive ? Copy.archiveNoneToSearch() : Copy.snoozedNoneToSearch(),
                        shortcut: archive ? "⌘F" : nil, pressed: query != nil
                    ) {
                        if query == nil { openSearch() } else { query = nil }
                    }
                    // the Snoozed is ordered by when its sessions come back: there is nothing to choose
                    if archive {
                        IconButton(icon: .dots, name: Copy.archiveSort()) { sortOpen.toggle() }
                            .popover(isPresented: $sortOpen, arrowEdge: .bottom) {
                                ChoiceMenu(
                                    title: Copy.archiveSort(), options: Self.sorts.map { ($0.menuTitle, $0) }, selection: $sort, close: { sortOpen = false }
                                )
                            }
                    }
                }
            )
            .help(title)
            // VoiceOver loses the chevron that folded it: the row says what pressing it does
            .accessibilityAction(named: archive ? (open ? Copy.archiveFold() : Copy.archiveUnfold()) : (open ? Copy.snoozedFold() : Copy.snoozedUnfold()), toggle)
            // where the rows fly to: the center of the row's icon
            .onGeometryChange(for: CGPoint.self, of: { proxy in
                let frame = proxy.frame(in: .named(SidebarSpace.name))
                return CGPoint(x: frame.minX + SidebarMetrics.inset + 9, y: frame.midY)
            }) { flights?.destinations[kind] = $0 }
            .onDisappear { flights?.destinations[kind] = nil }
            // a row has landed in it: the box takes the hit (a dip and a spring back) and flushes with the accent for a moment
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.accentColor.opacity(0)).keyframeAnimator(initialValue: Impact(), trigger: flights?.landed[kind] ?? 0) { fill, impact in
                fill.overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.accentColor.opacity(0.3 * impact.glow)))
            } keyframes: { _ in
                KeyframeTrack(\.glow) {
                    CubicKeyframe(1, duration: 0.1)
                    CubicKeyframe(0, duration: 0.6)
                }
            })
            .keyframeAnimator(initialValue: Impact(), trigger: flights?.landed[kind] ?? 0) { row, impact in
                row.scaleEffect(impact.scale).offset(y: impact.dip)
            } keyframes: { _ in
                KeyframeTrack(\.dip) {
                    CubicKeyframe(3, duration: 0.09)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                }
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1.025, duration: 0.09)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
            }
            if open {
                VStack(spacing: Tokens.Space.s2) {
                    if query != nil {
                        // not `Binding($query)`: its getter force-unwraps and crashes once the query is nil
                        SidebarSearchField(
                            placeholder: search, text: Binding(get: { query ?? "" }, set: { query = $0 }), focus: $searching,
                            close: { query = nil }
                        )
                    }
                    let groups = archive ? archivedGroups(sessions.rows, by: sort, query: query ?? "", hosts: sessions.hosts) : snoozedGroups(sessions.rows, query: query ?? "", hosts: sessions.hosts)
                    switch SidebarListState(shown: groups.count, of: held, query: query ?? "") {
                    case .empty:
                        // the Snoozed is only drawn with a session in it, so it has no empty state
                        if archive { EmptyStateView(state: .nothingArchived, size: .compact) }
                    case .noMatch(let typed): EmptyStateView.noResults(query: typed, clear: { query = "" })
                    case .rows: list(groups)
                    }
                }
                .transition(reduceMotion ? .opacity : .reveal)
            }
        }
        // opening and folding slide the list; a pointer-driven open (the row, the chevron, ⌘F) and a shell-driven one look the same
        .animation(.smooth(duration: 0.25), value: open)
        // the field is only drawn while unfolded, so a query must not outlive it: the magnifier would look pressed with no field
        .onChange(of: open) { if open == false { query = nil } }
        .onChange(of: searchRequest) { if archive && searchRequest?.section == .archive { openSearch() } }
    }

    private func list(_ groups: [SessionGroup]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Space.s1) {
                ForEach(groups, id: \.title) { group in
                    Text(group.title).sidebarFont(.group).foregroundStyle(.secondary).lineLimit(1)
                        .padding(.horizontal, SidebarMetrics.inset).padding(.top, Tokens.Space.s4)
                    ForEach(group.rows, id: \.key) { row in
                        SessionRowView(row: row, showsWorkspace: true, host: sessions.pill(for: row), restores: archive, wakes: !archive)
                            .padding(.vertical, Tokens.Space.s2)
                            .selectableSidebarRow(selected: selection == .session(row.key)) { choose(row.key) }
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
        }
        // as tall as its rows up to about five, then it scrolls
        .frame(height: min(contentHeight, Self.listHeight))
    }
}

/// What a row landing in a section does to its box, as keyframes: how far it is pressed in, how much it grows and how much of the accent shows.
private struct Impact {
    var glow = 0.0
    var dip = 0.0
    var scale = 1.0
}
