import CarrierCore
import CarrierUI
import SwiftUI

/// The sidebar: Home, Sessions, Terminal and Carrier stacked in that order, then Settings and Usage as two icon buttons at the foot. The open section takes the room that is
/// left and scrolls its own list; the sections above it are rows at the top and the ones under it rows at the foot (Archive closes Sessions' panel).
/// The rows draw their own fill, selected or hovered, so what is under a section is plain rows and not a `List`.
/// The sidebar draws no surface: it rests on the window's background (`PanelBackground`), or on its own (`SidebarSurface`) while Settings makes it solid. It is laid out at the width
/// it has when shown (`SidebarSplit` fades it out under the detail), full height, with the window's buttons and the sidebar's own button over its top row.
struct SidebarView: View {
    private let timeChanges = TimeFormatChanges()
    let snapshot: PanelSnapshot?
    let state: ConnectionState?
    /// `snapshot` is the kept one of a stopped Fleet.
    var epicsOff = false
    let sessions: Sessions
    let terminalStore: CarrierTerminalStore
    @Binding var selection: Selection
    @Environment(\.sidebarInset) private var inset
    /// Which of Sessions, Terminal, Carrier and Archive is unfolded, nil when all are folded.
    @Binding var open: OpenSection?
    @Binding var groupBy: GroupBy
    @Binding var sessionSort: SessionSort
    @Binding var sessionFilter: SessionFilter
    @Binding var collapse: SidebarCollapse
    /// The last ⌘F, for the open section to show its search.
    let searchRequest: SearchRequest?
    /// Choosing a session from the Archive list.
    let chooseArchived: (SessionKey) -> Void
    /// Choosing a session from the Snoozed list.
    let chooseSnoozed: (SessionKey) -> Void
    /// Settings is a sheet over the window, not a page: the row opens it and is never the selected one.
    let openSettings: () -> Void
    /// Usage is a toggle: from anywhere it opens, on it it goes back to where the window was (`WindowShell.toggleUsage`).
    let toggleUsage: () -> Void
    /// The + of a workspace's header: a new session in that folder.
    let newSessionIn: (String, String) -> Void
    /// The ways into a scratch session.
    let scratch: ScratchStart
    let newTerminal: () -> Void
    let closeTerminal: (UUID) -> Void
    let closeGroup: (UUID) -> Void
    /// Carrier's search: not remembered between launches.
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    /// Whether the open section's list has moved under its row: the row then has a fill and a faint shadow.
    @State private var scrolled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the window is full screen, which has no buttons, so the sidebar's button and the logo after it start further left.
    @Environment(WindowChrome.self) private var chrome

    private var sidebarEpicCount: Int { snapshot.map { sidebarGroups($0, by: groupBy).reduce(0) { $0 + $1.count } } ?? 0 }

    private func carrierRow(epicCount: Int) -> some View {
        CarrierRow(
            state: state, selected: selection == .carrier, unfolded: open == .carrier, hasEpics: epicCount > 0,
            select: { selection = .carrier }, groupBy: $groupBy, searching: $searching
        )
    }

    /// The sections in the order they are stacked, Home before and Settings and Usage after. The open one takes all the room that is left, the
    /// ones above it fold to their row at the top and the ones under it to their row at the foot, so Terminal is one more section as Sessions is.
    private enum Slot: Int, CaseIterable { case sessions, terminal, carrier }

    private var openSlot: Slot? {
        switch open {
        case .sessions, .archive, .snoozed: .sessions
        case .terminal: .terminal
        case .carrier: .carrier
        case nil: nil
        }
    }

    /// With none open, Sessions and Terminal are at the top and Carrier alone at the foot.
    private var above: [Slot] {
        guard let openSlot else { return [.sessions, .terminal] }
        return Slot.allCases.filter { $0.rawValue < openSlot.rawValue }
    }

    private var below: [Slot] {
        guard let openSlot else { return [.carrier] }
        return Slot.allCases.filter { $0.rawValue > openSlot.rawValue }
    }

    @ViewBuilder private func slot(_ slot: Slot, epicCount: Int, pinned: Bool = false) -> some View {
        switch slot {
        case .sessions:
            SessionsRows(
                sessions: sessions, sort: $sessionSort, filter: $sessionFilter, selection: $selection, selected: selection == .sessions,
                select: { selection = .sessions },
                // Archive and Snoozed are panels under the list, not a replacement for it: the sessions stay unfolded while one is open
                open: Binding(get: { open == .sessions || open == .archive || open == .snoozed }, set: { open = $0 ? .sessions : nil }), pinHeader: pinned,
                searchRequest: searchRequest, newSession: { selection = .newSession }, newSessionIn: newSessionIn, scratch: scratch
            )
        case .terminal:
            TerminalRows(
                store: terminalStore,
                selection: $selection,
                selected: selection == .terminals,
                select: { selection = .terminals },
                open: Binding(get: { open == .terminal }, set: { open = $0 ? .terminal : nil }), pinHeader: pinned,
                searchRequest: searchRequest,
                newTerminal: newTerminal,
                closeTerminal: closeTerminal,
                closeGroup: closeGroup
            )
        case .carrier:
            if pinned {
                Section { epicsList(epicCount: epicCount) } header: { carrierRow(epicCount: epicCount).pinnedSectionHeader() }
            } else {
                carrierRow(epicCount: epicCount)
                epicsList(epicCount: epicCount)
            }
        }
    }

    /// Carrier's epics, under its row while Carrier is the open section.
    @ViewBuilder private func epicsList(epicCount: Int) -> some View {
            if let snapshot, open == .carrier {
                LazyVStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                    if searching {
                        SidebarSearchField(placeholder: Copy.sidebarSearchEpics(), text: $query, focus: $searchFocused, close: { searching = false })
                    }
                    let queried = query.trimmingCharacters(in: .whitespaces).isEmpty == false
                    let groups = sidebarGroups(snapshot, by: groupBy, query: query, off: epicsOff)
                    switch SidebarListState(shown: groups.reduce(0) { $0 + $1.count }, of: epicCount, query: query) {
                    case .empty: EmptyStateView(state: .noEpics, size: .compact)
                    case .noMatch(let typed): EmptyStateView.noResults(query: typed, clear: { query = "" })
                    case .rows: EmptyView()
                    }
                    ForEach(groups.indices, id: \.self) { index in
                        let group = groups[index]
                        // while a query is typed every group is open, so there is nothing to toggle
                        let expanded = queried || !collapse.isCollapsed(group, by: groupBy, query: query)
                        Button {
                            if queried == false { collapse.toggle(group, by: groupBy) }
                        } label: {
                            HStack {
                                Text(group.title)
                                Spacer(minLength: 0)
                                Text(group.countLabel()).monospacedDigit()
                                Glyph(.chevronRight, size: 11).rotationEffect(.degrees(expanded ? 90 : 0))
                                    .opacity(queried ? 0 : 1)
                            }
                            .sidebarFont(.group).foregroundStyle(.secondary)
                            .frame(height: 22).padding(.horizontal, SidebarMetrics.inset)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CarrierButtonStyle(.bare))
                        .padding(.top, SidebarMetrics.groupTop)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(expanded ? Copy.sidebarFoldGroup() : Copy.sidebarUnfoldGroup())
                        if expanded {
                            // a row is its group's: with one id in both, the lazy stack draws an epic that changes group as it was in the old one
                            ForEach(group.rows.map { (id: "\(group.id) \($0.repo)#\($0.issue)", row: $0) }, id: \.id) { _, row in
                                SidebarRowView(row: row, off: epicsOff).selectableSidebarRow(selected: selection.page == row.selection) { selection = row.selection }
                            }
                        }
                    }
                }
                .transition(reduceMotion ? .opacity : .reveal)
            }
    }

    var body: some View {
        let epicCount = sidebarEpicCount
        // the Archive and the Snoozed are only there once something is in them
        let hasArchive = archivedCount(sessions.rows) > 0
        let hasSnoozed = snoozedCount(sessions.rows) > 0
        VStack(spacing: Tokens.Space.none) {
            // the top row, as tall as the window's header and at the same height: the window's buttons and the sidebar's button over its left end (the window puts the one, the
            // window's overlay the other), then the logo, centred in the sidebar's width (`SidebarTopRow`), and the update at the right edge; it drags the window
            SidebarTopRow(leading: HeaderMetrics.afterSidebarToggle(fullScreen: chrome.isFullScreen) - inset) {
                BrandLogo().allowsHitTesting(false)
                UpdatePill(updater: AppUpdater.shared)
            }
            .windowDragArea()
            .padding(.top, HeaderMetrics.top)
            VStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                ForEach(above, id: \.self) { slot($0, epicCount: epicCount) }
            }
            .padding(.horizontal, SidebarMetrics.edge)
            if let openSlot {
                // the open section's list scrolls in the room between the rows above and the rows under it
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: SidebarMetrics.rowGap, pinnedViews: [.sectionHeaders]) {
                        slot(openSlot, epicCount: epicCount, pinned: true)
                    }
                    .padding(.horizontal, SidebarMetrics.edge).padding(.bottom, Tokens.Space.s8)
                }
                .onScrollGeometryChange(for: Bool.self, of: { $0.contentOffset.y > 1 }, action: { _, moved in scrolled = moved })
                .environment(\.sidebarScrolled, scrolled)
                .frame(maxHeight: .infinity)
                // Snoozed and Archive are the foot of Sessions' panel, only there while Sessions (or one of them) is the open section: archived and
                // snoozed sessions are noise otherwise. Each is only there with a session in it; only one is unfolded at a time.
                if openSlot == .sessions && (hasSnoozed || hasArchive) {
                    VStack(spacing: Tokens.Space.s2) {
                        if hasSnoozed {
                            FootSection(
                                kind: .snoozed, sessions: sessions, selection: $selection, open: open == .snoozed,
                                toggle: { open = open == .snoozed ? .sessions : .snoozed }, choose: chooseSnoozed, searchRequest: searchRequest
                            )
                            .transition(reduceMotion ? .opacity : .reveal)
                        }
                        if hasArchive {
                            FootSection(
                                kind: .archive, sessions: sessions, selection: $selection, open: open == .archive,
                                toggle: { open = open == .archive ? .sessions : .archive }, choose: chooseArchived, searchRequest: searchRequest
                            )
                            .transition(reduceMotion ? .opacity : .reveal)
                        }
                    }
                    .padding(.horizontal, SidebarMetrics.edge).padding(.vertical, Tokens.Space.s8)
                }
            } else {
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: SidebarMetrics.rowGap) {
                ForEach(below, id: \.self) { slot($0, epicCount: epicCount) }
            }
            .padding(.horizontal, SidebarMetrics.edge).padding(.vertical, Tokens.Space.s8)
            // icon buttons at the two ends, no words: the name is the tooltip and the accessible label
            // the call grows upward when it asks for something, and the two buttons stay on its last line
            HStack(alignment: .bottom, spacing: Tokens.Space.s8) {
                IconButton(icon: .settings, name: Copy.sidebarSettings(), action: openSettings).frame(height: CallFace.height)
                CallBar()
                IconButton(icon: .chartBar, name: Copy.sidebarUsage(), pressed: selection == .usage, action: toggleUsage).frame(height: CallFace.height)
            }
            .padding(.horizontal, SidebarMetrics.edge).padding(.vertical, Tokens.Space.s8)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // the sidebar starts at the window's top, where its first row is; the title bar over it is transparent
        .ignoresSafeArea(.container, edges: .top)
        .coordinateSpace(.named(SidebarSpace.name))
        // the rows that archiving sends to the Archive fly over everything else
        .overlay { FlightsLayer() }
        // the open section's list slides open and shut, and the rows move between the top, the list and the foot with it
        .animation(.smooth(duration: 0.25), value: open)
        .animation(reduceMotion ? nil : .smooth(duration: SessionFlights.sectionEntry), value: hasArchive)
        .animation(reduceMotion ? nil : .smooth(duration: SessionFlights.sectionEntry), value: hasSnoozed)
        // with nothing left in a section it goes, and it comes back folded
        .onChange(of: hasArchive) { if hasArchive == false && open == .archive { open = .sessions } }
        .onChange(of: hasSnoozed) { if hasSnoozed == false && open == .snoozed { open = .sessions } }
        .onChange(of: searching) { if searching { searchFocused = true } else { query = "" } }
        .onChange(of: searchRequest) {
            if searchRequest?.section == .carrier && epicCount > 0 && open == .carrier {
                searching = true
                searchFocused = true
            }
        }
    }
}

extension EnvironmentValues {
    /// Whether the open section's list has moved under its pinned row.
    @Entry var sidebarScrolled = false
}

extension View {
    /// The row of the open section while it is pinned at the top of the scroll: once the list has moved under it, it gets a fill (the color
    /// the sidebar rests on, or a material where that is translucent) and a faint shadow, so the rows slide under it and not through it.
    func pinnedSectionHeader() -> some View { modifier(PinnedSectionHeader()) }
}

private struct PinnedSectionHeader: ViewModifier {
    @Environment(\.sidebarScrolled) private var scrolled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.windowBackdrop) private var backdrop
    @Environment(\.sidebarBackdrop) private var solid
    /// How far the fade reaches under the row.
    private static let fade: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(.top, Tokens.Space.s8)
            .background {
                Group {
                    // what the sidebar rests on: its color, or a material while it is translucent
                    if backdrop.blurs {
                        Color.clear.glassSurface(material: .thinMaterial, flat: .clear, edge: false, in: Rectangle())
                    } else {
                        Rectangle().fill(Color(backdrop.color))
                    }
                }
                    // reaches the edges of the column, past the padding the list has, and a little under the row; short of the line at the edge of a solid sidebar, which it would cover
                    .padding(.horizontal, (solid == nil ? Tokens.Space.none : Tokens.Space.s1) - SidebarMetrics.edge).padding(.bottom, -Self.fade)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .opacity(scrolled ? 1 : 0)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: scrolled)
    }
}

/// The sidebar's top row: the logo in the middle of the sidebar's width, the update pill (when there is one) at the right edge. The logo never goes nearer the window's buttons than
/// `leading` (what they and the sidebar's button take), nor under the pill: in a sidebar too narrow to centre it, it keeps to the room that is left, and gives up its badge when that
/// is not enough (`BrandLogo` is asked for that room).
private struct SidebarTopRow: Layout {
    let leading: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let logo = subviews.first else { return }
        let pill = subviews.count > 1 ? subviews[1] : nil
        let pillWidth = pill?.sizeThatFits(.unspecified).width ?? 0
        let right = bounds.maxX - HeaderMetrics.edge - (pillWidth > 0 ? pillWidth + HeaderMetrics.itemGap : 0)
        let start = bounds.minX + leading
        let size = logo.sizeThatFits(ProposedViewSize(width: max(0, right - start), height: nil))
        let x = min(max(start, bounds.midX - size.width / 2), max(start, right - size.width))
        logo.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(size))
        pill?.place(at: CGPoint(x: bounds.maxX - HeaderMetrics.edge, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
    }
}
