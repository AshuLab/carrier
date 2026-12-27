import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

struct PanelView: View {
    private let timeChanges = TimeFormatChanges()
    let model: PanelModel
    // the sidebar's preferences are read from the defaults, so the sidebar's menus and the Sidebar page of Settings change one value
    @AppStorage(Preference.sidebarGroupBy) private var groupBy
    @AppStorage(Preference.sidebarSessionSort) private var sessionSort
    @AppStorage(Preference.sidebarArchiveSort) private var archiveSort
    @AppStorage(Preference.terminalDrawerHeight) private var terminalDrawerHeight
    // the layout of the window, as Settings > Appearance sets it: the detail's panels are cards, a fixed gap apart and from the sidebar
    @AppStorage(Preference.appearanceCards) private var cards
    @AppStorage(Preference.appearanceCardBorder) private var cardBorder
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let terminalStore = CarrierTerminalStore.shared
    /// What had the keyboard when the command palette opened, to give it back on close.
    @State var paletteReturn: PaletteReturn?
    /// The box over the window is the quick open of the open session's files (⌘⇧O) and not the command palette.
    @State var quickOpenShown = false
    /// Whether the window is full screen, which has no buttons for the header to leave room for.
    @Environment(WindowChrome.self) var chrome
    /// The width of the detail, which the file explorer takes part of.
    @State private var detailWidth: CGFloat = 0
    /// The right panel's width.
    static let inspectorWidth: CGFloat = 316

    /// Opens or closes the file explorer beside the conversation.
    func showFiles(_ files: FileExplorerModel, _ open: Bool) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { files.isOpen = open }
    }

    var snapshot: PanelSnapshot? {
        if case .running(let snapshot)? = model.state { return snapshot }
        return nil
    }

    /// The live snapshot, or the kept one while Fleet is stopped: for what is only read.
    var shown: ShownSnapshot? { FleetModel.shared.shown(model.state) }

    /// The selected epic when it is in the snapshot.
    var epic: (subject: EpicSubject, header: EpicHeader, now: Int)? {
        guard case .epic(let repo, let issue) = model.shell.selection.page, let snapshot = shown?.snapshot,
            let subject = snapshot.subject(repo: repo, issue: issue)
        else { return nil }
        return (subject, epicHeader(subject), snapshot.now)
    }

    private func resumeCard(_ subject: EpicSubject) -> ResumeCard? {
        guard case .active(let active) = subject, let snapshot else { return nil }
        return CarrierCore.resumeCard(active, canResume: model.epics.canResume, stopping: snapshot.isStopping)
    }

    /// What the engine is asked for: the selected epic's data, nothing with no epic selected.
    private var focus: EpicFocus? {
        guard let epic, snapshot != nil else { return nil }
        let ref = EpicRef(repo: epic.subject.repo, issue: epic.subject.issue)
        var running = false
        if case .active(let active) = epic.subject { running = active.status == .running }
        var focus = epicFocus(ref, running: running, data: model.epics.data[ref], agent: agentId, filesShown: model.epics.filesTabShown)
        focus.openFiles = model.epics.filesTabShown ? model.epics.openFiles[ref] ?? [] : []
        return focus
    }

    /// The header's title and the line under it, as in the mockup: each screen says what it is.
    var title: String {
        if let epic { return "\(epic.subject.repo.split(separator: "/").last ?? "") #\(epic.subject.issue)" }
        switch model.shell.selection {
        case .sessions: return Copy.sidebarSessions()
        case .session: return openSession.map { conversationTitle($0) } ?? model.shell.run.map { runHeader($0, parent: parentRow(of: $0)).title } ?? Copy.epicsPanelSession()
        case .newSession: return Copy.sessionsNew()
        case .terminals: return Copy.epicsPanelTerminal()
        case .terminal(let id): return terminalStore.standaloneTerminal(id: id)?.title() ?? Copy.epicsPanelTerminal()
        case .archive: return Copy.archiveTitle()
        case .usage: return Copy.sidebarUsage()
        case .carrier: return Copy.fleetName()
        default: return Copy.appName()
        }
    }

    /// The sessions' order the window uses: the person's choice when there is one, else By host with more than one host (`effectiveSessionSort`).
    private var effectiveSort: SessionSort {
        effectiveSessionSort(chosen: AppPreferences().isStored(Preference.sidebarSessionSort) ? sessionSort : nil, hostCount: model.sessions.hosts.count)
    }

    /// Chooses the order, which is remembered from then on and shared by the sidebar and the Sessions home.
    private var sortChoice: Binding<SessionSort> { Binding(get: { effectiveSort }, set: { sessionSort = $0 }) }

    /// The filter of the sidebar and the Sessions home, one state held by the model.
    private var sessionFilter: Binding<SessionFilter> { Binding(get: { model.filter }, set: { model.filter = $0 }) }

    /// Whether the open session's explorer is open and fills the window.
    private var explorerFilled: Bool {
        guard let session = openSession, session.unprepared == false else { return false }
        let files = model.files.model(for: session.key)
        return files.isOpen && files.isFilled
    }

    /// The row of the session whose conversation is open.
    var openSession: SessionRow? {
        guard case .session(let key) = model.shell.selection else { return nil }
        return model.sessions.rows.first { $0.key == key }
    }

    /// The row of the session that started the open provider run.
    private func parentRow(of run: OpenRun) -> SessionRow? { model.sessions.rows.first { $0.key == run.parent } }

    var subtitle: String {
        switch model.shell.selection {
        case .carrier: snapshot.map { overviewSubtitle($0, repos: $0.watched?.count ?? $0.repos) } ?? fleetOffSubtitle(FleetFacts(setup: nil, providers: nil, projects: [], config: EngineConfigStore.shared.read(host: HostConnections.shared.thisMac.id)).config)
        case .sessions: sessionsPage(model.sessions.rows, by: effectiveSort, filter: model.filter, hosts: model.sessions.hosts).subtitle
        case .session: openSession.map(conversationSubtitle) ?? model.shell.run.map { runHeader($0, parent: parentRow(of: $0)).subtitle } ?? ""
        case .terminals: terminalsSubtitle(count: terminalStore.standaloneTerminals().count)
        case .terminal(let id): terminalStore.standaloneTerminal(id: id)?.subtitle() ?? ""
        case .archive: archivePage(model.sessions.rows, by: archiveSort, query: "").subtitle
        case .usage: Copy.epicsPanelUsageSubtitle()
        default: ""
        }
    }

    private var isTerminalPage: Bool {
        if case .terminal = model.shell.selection { return true }
        return false
    }

    private var layout: LayoutMetrics { LayoutMetrics(cards: cards, border: cardBorder) }

    /// Where Fleet stands: what the detail of the Fleet section shows follows it.
    private var fleetState: FleetState { FleetModel.shared.state(model.state) }

    private var engineRunning: Bool {
        if case .running? = model.state { return true }
        return false
    }

    @ViewBuilder private func epicPage(_ subject: EpicSubject, now: Int, off: Bool) -> some View {
        @Bindable var shell = model.shell
        @Bindable var epics = model.epics
        let ref = EpicRef(repo: subject.repo, issue: subject.issue)
        let data = model.epics.data[ref]
        let over: Bool = if case .ended = subject { true } else { false }
        EpicView(
            subject: subject, reply: data?.epic, filesChanged: data?.filesChanged.fileCount ?? 0,
            sessions: sessionList(data?.sessions, transcripts: data?.transcripts ?? [:], slices: data?.epic?.slices ?? [], now: now, resumable: over == false, open: agentId.map { agentRunIds($0, in: data?.sessions) } ?? [], off: off),
            sessionsReply: data?.sessions, live: snapshot?.sessions?.filter { $0.repo == ref.repo && $0.issue == ref.issue } ?? [], slots: snapshot?.isStopping == true ? nil : snapshot?.slots, fleetStopping: snapshot?.isStopping == true, now: now, agent: agentId, open: { shell.selection = .agent(repo: ref.repo, issue: ref.issue, session: $0) }, back: { shell.leaveAgent() }, escapes: shell.paletteOpen == false && shell.isTerminalDrawerOpen(for: .epic(repo: ref.repo, issue: ref.issue)) == false, fleetOff: off, subagents: $shell.subagents, subagentHeader: $shell.subagentHeader, filesModel: data?.filesChanged ?? .empty,
            resume: resumeCard(subject).map { ($0, model.epics) },
            canAnswer: model.epics.canAnswer && engineRunning, quotaCan: model.epics.quota,
            fileDiffs: epics.canOpenFiles && off == false ? FileDiffs(open: Binding(get: { epics.openFiles[ref] ?? [] }, set: { epics.openFiles[ref] = $0 }), shown: $epics.filesTabShown, fragments: data?.fragments ?? [:]) : nil,
            onContinueInTerminal: { section, resume in
                continueEpicInTerminal(epic: ref, section: section, resume: resume)
            }
        )
        .id("\(subject.repo)#\(subject.issue)")
    }

    var body: some View {
        let _ = Signposts.render.emitEvent("PanelView body")
        @Bindable var shell = model.shell
        @Bindable var epics = model.epics
        let collapse = Binding(get: { model.collapse }, set: { model.collapse = $0 })
        let layout = layout
        let kept = shown
        let off = kept?.off == true
        // the sidebar and the detail are our own two columns (`SidebarSplit`), not a `NavigationSplitView`: the system's sidebar paints its own glass and leaves a seam, and the
        // window has one surface under both, with the sidebar's own over it while it is solid
        SidebarSplit(shown: shell.sidebarShown, width: SidebarStore().width, resized: { SidebarStore().width = $0 }) { SidebarSurface() } sidebar: {
            SidebarView(snapshot: off ? kept?.snapshot.asOfNow : kept?.snapshot, state: model.state, epicsOff: off, sessions: model.sessions, terminalStore: terminalStore, selection: $shell.selection, open: $shell.open, groupBy: $groupBy, sessionSort: sortChoice, sessionFilter: sessionFilter, collapse: collapse, searchRequest: shell.searchRequest, chooseArchived: shell.chooseArchived, chooseSnoozed: shell.chooseSnoozed, openSettings: { WindowController.shared.showSettings() }, toggleUsage: { shell.toggleUsage() }, newSessionIn: { path, host in
                model.newSession.start(in: path, host: host)
                shell.selection = .newSession
            }, scratch: model.scratchStart, newTerminal: createNewTerminal, closeTerminal: closeStandaloneTerminal, closeGroup: closeTerminalGroup)
                .onSidebarSurface().environment(model.flights)
                .environment(model)
                .onChange(of: shell.open) { SidebarStore().open = shell.open }
                // leaving a session takes what it did as seen; opening one is seen at once, not at the next poll
                .onChange(of: shell.selection) { old, new in
                    if case .session(let key) = old { model.leave(key) } else { model.refreshUnread() }
                    if old == .newSession, new != .newSession { model.newSession.saveAndBlank() }
                }
                // the + or the menu while the draft is open: save current draft first, then start a fresh blank one
                .onChange(of: shell.newSessionRestarted) { model.newSession.saveAndBlank() }
                .onChange(of: terminalStore.displayedTerminals().map(\.id)) { old, new in
                    // the selection leaves a closed terminal first, so the history can forget it
                    reconcileSelectedTerminal(listedAs: old)
                    for gone in Set(old).subtracting(new) { model.shell.terminalRemoved(gone) }
                }
        } detail: {
            // the right panel is ours, not `.inspector`: that one loops AppKit's layout while the window resizes and the app dies with
            // "more Update Constraints passes than there are views"
            // the header is ours: the top row of the page's card (or of the window's surface with no cards), and the room it takes is the page's top safe area, the
            // same for every page
            HStack(spacing: Tokens.Space.none) {
                VStack(spacing: layout.gap) {
                    Group {
                        if let epic {
                            epicPage(epic.subject, now: epic.now, off: off)
                        } else if shell.selection == .sessions {
                            SessionsHomeView(sessions: model.sessions, sort: sortChoice, filter: sessionFilter, newSession: { shell.selection = .newSession }, scratch: model.scratchStart) { shell.selection = .session($0) }
                        } else if shell.selection == .terminals {
                            TerminalsHomeView(
                                store: terminalStore,
                                newTerminal: createNewTerminal,
                                select: { shell.selection = .terminal(id: $0) },
                                closeTerminal: closeStandaloneTerminal,
                                closeGroup: closeTerminalGroup
                            )
                        } else if case .terminal(let id) = shell.selection {
                            TerminalDetailView(
                                store: terminalStore,
                                terminalId: id,
                                newTerminal: createNewTerminal
                            )
                            .id(id)
                        } else if shell.selection == .archive {
                            ArchiveView(rows: model.sessions.rows, sort: $archiveSort) { shell.selection = .session($0) }
                        } else if shell.selection == .usage {
                            UsageView(store: HostConnections.shared.thisMac.usage)
                        } else if shell.selection == .newSession {
                            NewSessionView(model: model.newSession, opened: { shell.selection = .session($0) }, request: shell.conversationRequest)
                        } else if case .session(let key) = shell.selection {
                            ConversationView(key: key, draft: model.newSession, request: shell.conversationRequest, subagents: $shell.subagents, header: $shell.subagentHeader, subagentsList: $shell.subagentsList, processes: $shell.processes, run: $shell.run, forked: { shell.selection = .session($0) }, newSession: { model.startNewSession(quoting: $1, from: $0) }) { plan in
                                model.newSession.restore(plan)
                                shell.selection = .newSession
                            }.id(key)
                                .environment(\.fileExplorer, model.files.model(for: key))
                                .environment(\.promptDraftOrigin, openSession?.title ?? "")
                        } else if shell.selection == .carrier, fleetState == .notSet {
                            // no `engine.json`: the setup is the page, and the page that follows it is chosen by the file the host then has
                            ControlsWhileRunning(state: model.state) { FleetSetupView { WindowController.shared.showSettings($0) } }
                        } else if shell.selection == .carrier, fleetState == .invalid {
                            ControlsWhileRunning(state: model.state) {
                                FleetInvalidView(detail: fleetInvalidDetail(EngineConfigStore.shared.read(host: HostConnections.shared.thisMac.id))) { WindowController.shared.showSettings(.behavior) }
                            }
                        } else {
                            FleetHomeView(state: model.state, selection: $shell.selection, epics: model.epics) { WindowController.shared.showSettings(.server) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // the header is a bar over the page's top: a page that scrolls runs under it, and the system blurs what is under it only while content is there
                    // (the soft edge); a page that does not scroll starts below it
                    .windowHeader { header(pageItems: $0) }
                    // the Terminal page is not a card: the terminal is, inside it, and the header and the tab bar rest on the window
                    .panelCard(isTerminalPage ? LayoutMetrics(cards: false, border: false) : layout, clipsWithoutCards: isTerminalPage == false)
                    if let target = activeDrawerTarget,
                       shell.isTerminalDrawerOpen(for: target.owner),
                       target.isSessionDrawer || terminalStore.tabs(for: target.owner).isEmpty == false {
                        DrawerCeiling { ceiling in
                            TerminalDrawerView(
                                store: terminalStore,
                                owner: target.owner,
                                defaultDirectory: target.defaultDirectory,
                                openDefaultTabIfEmpty: target.isSessionDrawer,
                                dismissIcon: target.isSessionDrawer ? .chevronDown : .close,
                                dismissLabel: target.isSessionDrawer ? Copy.epicsToolbarHideTerminal() : Copy.epicsPanelCloseTerminal(),
                                height: Binding(
                                    get: { CGFloat(terminalDrawerHeight) },
                                    set: { terminalDrawerHeight = Double($0) }
                                ),
                                maxHeight: ceiling,
                                dismissDrawer: {
                                    if target.isSessionDrawer {
                                        setDrawerOpen(false, for: target.owner)
                                    } else {
                                        Task {
                                            guard await terminalStore.closeAll(for: target.owner) else { return }
                                            setDrawerOpen(false, for: target.owner)
                                        }
                                    }
                                },
                                autoHideOnEmpty: {
                                    setDrawerOpen(false, for: target.owner)
                                }
                            )
                        }
                        .id(target.owner)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                // the explorer fills the window: the conversation stays where it is, under it, and is neither seen nor reached
                .opacity(explorerFilled ? 0 : 1)
                .allowsHitTesting(explorerFilled == false)
                .accessibilityHidden(explorerFilled)
                if let session = openSession, session.unprepared == false, model.files.model(for: session.key).isOpen {
                    let files = model.files.model(for: session.key)
                    FileExplorerSlot(
                        model: files, detailWidth: detailWidth, layout: layout,
                        windowButtonsInset: model.shell.sidebarShown ? nil : HeaderMetrics.leadingInset(sidebarShown: false, fullScreen: chrome.isFullScreen)
                    ) { showFiles(files, false) }
                        // one panel per session: what one has under way is not the next one's
                        .id(session.key)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                // only an epic has something to inspect; the other pages are a single column. The panel is a card the height of the detail,
                // like the sidebar on the other side. It stays in the tree and the width of its slot (the gap before it and the card) goes between 0
                // and its own, the card anchored to the slot's left edge so it leaves through the window's right one; a view that came and went with
                // a transition would not move like the sidebar does
                if let epic {
                    let data = model.epics.data[EpicRef(repo: epic.subject.repo, issue: epic.subject.issue)]
                    InspectorTabsView(subject: epic.subject, reply: data?.epic, sessions: data?.sessions, fleetOff: off)
                        .frame(width: Self.inspectorWidth)
                        .panelCard(layout)
                        .padding(.leading, layout.gap)
                        .frame(width: shell.inspectorShown ? Self.inspectorWidth + layout.gap : 0, alignment: .leading)
                        .clipped()
                        .allowsHitTesting(shell.inspectorShown)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { detailWidth = $0 }
            .windowCorners(layout)
            .padding(layout.gap)
            // the header is where the title bar is: the page starts at the window's top, not under the title bar's 32 pt
            .ignoresSafeArea(.container, edges: .top)
            .onChange(of: model.shell.selection) { _, _ in
                if let target = activeDrawerTarget,
                   target.isSessionDrawer == false,
                   shell.isTerminalDrawerOpen(for: target.owner),
                   terminalStore.tabs(for: target.owner).isEmpty {
                    shell.setTerminalDrawerOpen(false, for: target.owner)
                }
            }
        }
        // the columns start at the window's top, under the transparent title bar
        .ignoresSafeArea(.container, edges: .top)
        // over both columns and fixed: the sidebar's button does not move with the sidebar
        .overlay(alignment: .topLeading) { sidebarToggle }
        // reachable whatever Carrier is doing: it is where a stopped Carrier is made ready
        // what the engine answered to a save belongs to the engine that answered: another one, or none, starts clean
        .onChange(of: engineRunning) { ReloadStatus.shared.reset() }
        // a rename started in the sidebar is not kept open while it is hidden, to pop up when it shows again
        .onChange(of: shell.sidebarShown) { terminalStore.renamingTerminal = nil }
        .frame(minWidth: 1100, minHeight: 600)
        // the one surface of the window, under the sidebar, the header and the cards
        .background { PanelBackground() }
        .windowBackdrop()
        .themed()
        .environment(model.actions)
        // the Snooze of a row's context menu is also asked on the Sessions home, which is not under the sidebar
        .onChange(of: focus, initial: true) { model.epics.poller.show(focus) }
        .onChange(of: shell.archiveRequest) {
            guard let key = shell.archiveRequest?.session else { return }
            // the shortcut has no button to be off: a session that works says why it is not archived, as the buttons do in their tooltip
            guard let row = model.sessions.rows.first(where: { $0.key == key }) else { return }
            if let reason = archiveBlock(row) { return tell(reason) }
            Task { if let refusal = await archiveAsking(row, model.actions) { tell(refusal) } }
        }
        .onChange(of: snapshot) {
            if let snapshot {
                model.epics.settleResuming(snapshot)
                EpicAnswers.standard.settle(snapshot) { model.epics.data[$0]?.epic }
                for epic in snapshot.epics where epic.status == .running {
                    let owner = TerminalOwner.epic(repo: epic.repo, issue: epic.issue)
                    if terminalStore.tabs(for: owner).isEmpty == false {
                        terminalStore.forceCloseAll(for: owner)
                    }
                    if shell.isTerminalDrawerOpen(for: owner) {
                        shell.setTerminalDrawerOpen(false, for: owner)
                    }
                }
            }
        }
        // inside `windowSizeShared`, which its sheet reads
        .viewsDiagrams()
        .windowSizeShared()
        .overlay {
            if shell.paletteOpen {
                if quickOpenShown, let session = openSession {
                    let files = model.files.model(for: session.key)
                    QuickOpenView(explorer: files, open: { path in
                        showFiles(files, true)
                        Task { await files.reveal(path) }
                    }, close: closePalette)
                } else {
                    CommandPaletteView(shell: shell, sessions: { model.sessions.rows }, terminals: { terminalStore.sidebarSections() }, pane: paletteReturn?.pane, close: closePalette)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if model.draftUndo.deleted != nil {
                UndoToast(message: Copy.sessionDraftDeleted(), actionTitle: Copy.sessionDraftUndo()) { model.undoDeletedDraft() }
                    .padding(.bottom, Tokens.Space.s18)
            }
        }
        .onChange(of: shell.quickOpenRequest) {
            guard shell.quickOpenRequest != nil else { return }
            // ⌘⇧O closes the quick open, and does nothing over the command palette; a draft and a session whose folder is not prepared have no files
            if shell.paletteOpen {
                if quickOpenShown { closePalette() }
            } else if openSession?.unprepared == false {
                quickOpenShown = true
                openPalette()
            }
        }
        .onChange(of: shell.paletteRequest) {
            // a window reset clears the request, which is not a ⌘P
            guard shell.paletteRequest != nil else { return }
            shell.paletteOpen ? closePalette() : openPalette()
        }
    }
}
