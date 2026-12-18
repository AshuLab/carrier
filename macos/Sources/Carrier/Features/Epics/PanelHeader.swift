import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The window's header, which changes with the page (`WindowHeader`, drawn by us: the window has no native toolbar): ‹ › (or a subagent view's own
/// ‹ Back) and the title at the left (the sidebar's button is not in it: it stays by the window's buttons, `sidebarToggle`); at the right what the page contributes: the epic's links and inspector, a session's capsule and terminal, Usage's check, Carrier's controls,
/// and for the pages that keep their own state (Sessions, Archive, Terminal) what they put there with `windowHeaderTrailing`.
extension PanelView {
    func header(pageItems: AnyView?) -> some View {
        WindowHeader(leadingInset: HeaderMetrics.leadingInset(sidebarShown: model.shell.sidebarShown, fullScreen: chrome.isFullScreen)) {
            navigationButtons
            titleBlock
        } trailing: {
            HStack(spacing: HeaderMetrics.itemGap) {
                trailingItems
                pageItems
            }
        }
    }

    /// The title and the line under it: each screen says what it is; a subagent view says whose it is.
    @ViewBuilder private var titleBlock: some View {
        if let open = model.shell.subagentHeader {
            // a slice card's subagent view wears the same header as a conversation's, with the epic in its subtitle
            let owner = epic?.header.title ?? openSession.map { conversationTitle($0) } ?? ""
            HeaderTitle(title: open.title, subtitle: open.subtitle(of: owner))
        } else {
            HeaderTitle(title: title, subtitle: subtitle)
        }
    }

    /// What the selection puts at the right of the header itself; the pages that hold state of their own add theirs after it.
    @ViewBuilder private var trailingItems: some View {
        let shell = model.shell
        if let epic {
            if let open = shell.subagentHeader {
                // a slice card's subagent view: its state in a glass capsule like the conversation's (the session's counts are not this epic's)
                SubagentStateSegment(header: open).glassSurface(in: .capsule)
            } else {
                EpicLinks(prURL: epic.header.prURL, issueURL: epic.header.issueURL)
            }
            IconButton(icon: .sidebarRight, name: Copy.epicsToolbarInspectorHelp(), pressed: shell.inspectorShown, size: .large) { withAnimation(.smooth(duration: 0.25)) { shell.toggleInspector() } }
        }
        if let session = openSession {
            let drawerOpen = shell.isTerminalDrawerOpen(for: .session(session.key))
            // the capsule grows in when the first subagent or process shows up, instead of appearing at once
            // read once per redraw: it walks the host's whole list
            let handed = shell.subagentHeader == nil ? SessionHeaderCluster.handedOver(shell) : nil
            let shown = SessionHeaderCluster.shows(shell, subagent: shell.subagentHeader, handed: handed?.lists)
            Group {
                if let open = shell.subagentHeader {
                    // a subagent view wears the window's header: its title and one capsule: its state, the Subagents and Processes counts and, while it runs, Stop
                    SessionHeaderCluster(shell: shell, subagent: open).transition(SessionHeaderCluster.entrance(reduceMotion: reduceMotion))
                } else if shown {
                    SessionHeaderCluster(shell: shell, handed: handed).transition(SessionHeaderCluster.entrance(reduceMotion: reduceMotion))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: shown)
            let terminal = sessionTerminalAvailable(host: session.host)
            CarrierButtonGroup {
                IconButton(icon: .squareTerminal, name: terminalButtonName(terminal, drawerOpen: drawerOpen, folder: session.folder), pressed: drawerOpen, size: .toolbar) {
                    toggleSessionTerminal(for: session)
                }
                .disabled(terminal != .available)
                if session.unprepared == false {
                    let files = model.files.model(for: session.key)
                    IconButton(icon: .folder, name: files.isOpen ? Copy.explorerHide() : Copy.explorerShow(), pressed: files.isOpen, size: .toolbar) { showFiles(files, files.isOpen == false) }
                }
            }
        }
        if shell.selection == .usage {
            CheckAgainButton(skin: .toolbar, checking: HostConnections.shared.thisMac.usage.isRefreshing, failed: HostConnections.shared.thisMac.usage.error != nil) { AppUsage.refresher.checkAgain() }
                .help(Copy.epicsToolbarCheckUsageHelp())
        }
        if let snapshot, shell.selection == .carrier {
            // the check against GitHub, then what governs Carrier itself (intake and stopping)
            // the engine polls on its own after the answer: the button says so until the next check is scheduled again
            let checking = isChecking(snapshot, asked: checkAsked, now: Date())
            CheckAgainButton(skin: .toolbar, title: Copy.epicsToolbarCheckNow(), checking: checking) {
                checkAsked = CheckAsked(at: Date(), nextCheckAt: snapshot.nextCheckAt)
                MenuControls.shared.checkNow()
            }
            .help(checking ? Copy.epicsToolbarChecking() : Copy.epicsToolbarCheckGithub())
            ToolbarPillButton(title: snapshot.paused ? Copy.lifecycleIntakeResume() : Copy.lifecycleIntakePause(), icon: snapshot.paused ? .playFilled : .pauseFilled) { MenuControls.shared.pauseOrResume() }
                .help(snapshot.paused ? Copy.epicsToolbarResumeIntake() : Copy.epicsToolbarPauseIntake())
            ToolbarPillButton(title: Copy.epicsToolbarStop(), icon: .stopFilled, iconTint: .red) { MenuControls.shared.stopCarrier() }
                .help(Copy.epicsToolbarStopCarrier())
        }
    }

    /// What the terminal button says: why it is off, or what it hides or opens.
    private func terminalButtonName(_ terminal: SessionTerminal, drawerOpen: Bool, folder: String) -> String {
        if case .unavailable(let reason) = terminal { return reason }
        return drawerOpen ? Copy.epicsToolbarHideTerminal() : Copy.epicsToolbarOpenTerminal(path: abbreviatedTerminalPath(folder))
    }

    /// The sidebar's button: over the sidebar's top row or the detail's header, right after the window's buttons, in the same place with the sidebar shown or hidden
    /// (`HeaderMetrics.sidebarToggleLeft`). It is not part of the header, so it does not move when the sidebar is shown or hidden.
    var sidebarToggle: some View {
        IconButton(icon: .sidebar, name: Copy.epicsToolbarSidebarHelp(), size: .large) { model.shell.toggleSidebar() }
            .padding(.leading, HeaderMetrics.sidebarToggleLeft(fullScreen: chrome.isFullScreen))
            .frame(height: HeaderMetrics.height)
            .padding(.top, HeaderMetrics.top)
            // an overlay keeps to the title bar's safe area, and this is measured from the window's top
            .ignoresSafeArea(.container, edges: .top)
    }

    /// What the header's leading end holds, in a glass capsule (`CarrierButtonGroup`): ‹ › over the window's history, or while a subagent view is
    /// open its own ‹ Back, one level up (two with the same name would be one too many).
    @ViewBuilder var navigationButtons: some View {
        let shell = model.shell
        CarrierButtonGroup {
            if shell.subagentHeader != nil {
                IconButton(icon: .chevronLeft, name: epic == nil ? Copy.epicsToolbarBackToConversation() : Copy.epicsToolbarBackToOutput(), size: .large) { shell.leaveSubagent() }
            } else {
                IconButton(icon: .chevronLeft, name: Copy.epicsToolbarBack(), enabled: shell.history.canGoBack, size: .large) { shell.goBack() }
                IconButton(icon: .chevronRight, name: Copy.epicsToolbarForward(), enabled: shell.history.canGoForward, size: .large) { shell.goForward() }
            }
        }
    }
}

/// What the pages put at the right of the header, kept for the header to read. A view is not `Equatable`, so one is never equal to the last: each time a page
/// is drawn it publishes its items again, and only the header (the one reader of `HeaderItems`) is drawn for it, not the page.
struct PageItems: Equatable {
    let view: AnyView
    static func == (_: PageItems, _: PageItems) -> Bool { false }
}

/// What a page that holds state of its own (a search that is open, a filter's popover) puts at the right of the header. The header takes it after the items the
/// selection gives it, so the state stays with the page that owns it.
private struct HeaderTrailingKey: SwiftUI.PreferenceKey {
    static let defaultValue: PageItems? = nil
    static func reduce(value: inout PageItems?, nextValue: () -> PageItems?) { value = nextValue() ?? value }
}

/// The pages' items as the preference gave them last. The header is a bar of the page's safe area, which cannot read a preference of the page it is a bar of, so
/// `windowHeader` copies the preference here and `HeaderHost` reads it.
@MainActor @Observable private final class HeaderItems {
    var page: PageItems?
}

private struct HeaderHost<Header: View>: View {
    let items: HeaderItems
    let header: (AnyView?) -> Header

    var body: some View { header(items.page?.view) }
}

private struct WindowHeaderModifier<Header: View>: ViewModifier {
    @State private var items = HeaderItems()
    let header: (AnyView?) -> Header

    func body(content: Content) -> some View {
        content
            // the system's soft edge under the header: what scrolls beneath it is blurred only while it is there
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top, spacing: Tokens.Space.none) { HeaderHost(items: items, header: header) }
            .onPreferenceChange(HeaderTrailingKey.self) { items.page = $0 }
    }
}

extension View {
    /// The page's items at the right of the window's header.
    func windowHeaderTrailing<Items: View>(@ViewBuilder _ items: () -> Items) -> some View {
        preference(key: HeaderTrailingKey.self, value: PageItems(view: AnyView(items())))
    }

    /// The header as a bar over this view's top: `HeaderMetrics.height` tall, the room it takes is the view's top safe area, so a page that scrolls runs under it
    /// (and the system blurs what is under it while content is there) and one that does not starts below it. `header` is given the items the page published.
    func windowHeader<Header: View>(@ViewBuilder _ header: @escaping (AnyView?) -> Header) -> some View {
        modifier(WindowHeaderModifier(header: header))
    }
}
