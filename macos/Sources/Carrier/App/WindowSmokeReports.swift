import AppKit
import Observation
import CarrierCore
import SwiftUI

/// What `--smoke-window` reads off the open window: which page is selected and how the window is laid out on it.
extension WindowController {
    /// For `--smoke-window`: selects the first epic Carrier reports (running, queued, then finished), so its view is on screen.
    func selectFirstEpic() {
        guard case .running(let snapshot)? = model.state else { return }
        let first = snapshot.epics.first.map { ($0.repo, $0.issue) } ?? snapshot.queue.first.map { ($0.repo, $0.issue) }
            ?? snapshot.done.first.map { ($0.repo, $0.issue) }
        if let (repo, issue) = first { model.shell.selection = .epic(repo: repo, issue: issue) }
    }

    /// For `--fixture-epic`.
    func selectEpic(repo: String, issue: Int) { model.shell.selection = .epic(repo: repo, issue: issue) }
    func selectAgent(_ session: String, repo: String, issue: Int) { model.shell.selection = .agent(repo: repo, issue: issue, session: session) }

    /// For `--smoke-window`: selects the first session the sessions service lists, so its conversation is on screen.
    func selectFirstSession() {
        if let first = model.sessions.rows.first(where: { $0.archived == false }) { model.shell.selection = .session(first.key) }
    }

    /// For `--fixture-open-session`: selects the first session the sessions service lists (the fixture has no gallery pages in its list: the pieces are in the Components window).
    func selectFirstConversation(titled title: String? = nil) {
        let rows = model.sessions.rows.filter { $0.archived == false }
        if let first = rows.first(where: { $0.title == title }) ?? rows.first {
            model.shell.selection = .session(first.key)
        }
    }

    /// For `--smoke-window`: selects the Archive page.
    func selectArchive() { model.shell.selection = .archive }

    func selectFleet() { model.shell.selection = .carrier }

    /// For `--smoke-window`, with the Archive selected: what the page lists and says, then the window's layout as it is with it on screen.
    var archiveStructure: String {
        let page = archivePage(model.sessions.rows, by: SidebarStore().archiveSort)
        let line = "archive: \(page.subtitle.isEmpty ? "no count" : page.subtitle), groups \(page.groups.map(\.title)), \(page.emptyState?.title() ?? "listed"), clear \(page.canClear ? "enabled" : "disabled")"
        return line + "\n" + structure
    }

    /// For `--smoke-window`, after `selectFirstSession`: how the conversation is laid out (read from the constants the view uses) and
    /// what the model makes of the first session's events, which it asks the sessions service for as the view does.
    @MainActor func chatStructure() async -> String {
        var lines = ["chat transcript: \(ConversationView.layout)"]
        if case .session(let key) = model.shell.selection {
            let conversation = ConversationModel(hosts: { HostConnections.shared.client(for: $0) }, key: key)
            let start = Date()
            await conversation.poll()
            let took = Int(Date().timeIntervalSince(start) * 1000)
            let groups = conversation.rows.filter { if case .tools = $0 { true } else { false } }.count
            lines.append("chat feed: \(conversation.rows.count) rows (\(groups) of tool calls) from \(conversation.cursor) events in \(took) ms, options: \(optionsPill(conversation.options) ?? "none")\(conversation.failure.map { ", failed: \($0)" } ?? "")")
        } else {
            lines.append("chat feed: no session to select")
        }
        return lines.joined(separator: "\n")
    }

    /// For `--smoke-window`: shows the draft of a new session and says what it offers, as the view reads it from the sessions service.
    @MainActor func newSessionStructure() async -> String {
        model.shell.selection = .newSession
        await model.newSession.load()
        let draft = model.newSession
        var lines = ["new session: \"\(draft.sentence)\", agents \(draft.agents.map { choice in choice.note().map { "\(choice.name) (\($0))" } ?? choice.name }), agent \(draft.agent ?? "none")"]
        // the worktree half, for the first project: what the host says it is, then the sentence in a new worktree
        // the projects are the draft's host's, as the sheet lists them
        let hostProjects = draft.projects
        if let folder = hostProjects?.rows.first(where: { $0.status == .ready })?.path {
            await draft.choose(folder: folder)
            lines.append("new session folder: \"\(draft.sentence)\", warning \(draft.warning ?? "none"), worktree \(draft.offersWorktree ? "offered" : "not offered")")
            await draft.useWorktree(true)
            if draft.worktree {
                let picker = draft.picker(query: "")
                lines.append("new session worktree: \"\(draft.sentence)\", name \(draft.nameState), branches \(picker?.local.count ?? 0) local and \(picker?.remote.count ?? 0) remote, tabs \(draft.hasStartTabs ? "\(draft.startTab.tabTitle()) open" : "none"), starts from \(draft.startPoint?.ref ?? "nothing"), \(picker?.fetched ?? "no picker")")
                await draft.useWorktree(false)
            }
        }
        // the sheet New session opens: what it lists (the projects that are not hidden, then the person's repositories that are not projects) and what choosing fills
        await draft.openPicker()
        let github = ProjectSheetGithub(defaultParent: draft.projectsPath)
        let known = hostProjects?.rows ?? []
        func sheet(_ query: String) -> ProjectSheetState { projectSheetState(mode: .newSession, query: query, projects: known, github: github, home: draft.home, offersScratch: draft.offersScratch) }
        lines.append("new session sheet: \(sheet("").sections.map { "\($0.title) \($0.items.count)" }), projects \(known.filter { $0.hidden == false }.map(\.name)), folder \(draft.projectsPath)")
        // the card the sheet draws for each host that could not be read: its kind, title and button
        var cards: [String] = []
        for row in AddProjectSheet.hostRowsNow() {
            let problem = row.id == draft.hostId ? hostProjects?.hostReadProblem : await AddProjectSheet.read(row).problem
            if let problem { cards.append("\(row.title): \(problem.kind) \"\(problem.title())\" button \"\(problem.actionTitle())\"") }
        }
        lines.append("new session sheet host problems: \(cards.isEmpty ? "none" : cards.joined(separator: "; "))")
        // a repository (one the host lists, then one it does not) only fills the plan; nothing is cloned
        for text in ["https://github.com/AshuLab/web", "AshuLab/api", "AshuLab/nope"] {
            guard let result = sheet(text).firstResult else { continue }
            await draft.choose(result)
            lines.append("new session repo \(text): \(result.destination?.line ?? "none"), \"\(draft.sentence)\", branches \(draft.picker(query: "")?.local.map(\.name) ?? []), problem \(draft.workspaceProblem ?? "none"), worktree \(draft.offersWorktree ? "offered" : "not offered"), \(draft.sendSteps.count) send steps")
        }
        // New project: only the plan is filled (the draft then offers no worktree)
        draft.choose(newProject: "my-idea")
        lines.append("new session project my-idea: \"\(draft.sentence)\", worktree \(draft.offersWorktree ? "offered" : "not offered")")
        // Scratch (docs/adr/sessions/0105): the sheet offers its button when the host does, and chosen it fills the plan with no folder, branch or worktree
        if sheet("").offersScratch {
            draft.chooseScratch()
            lines.append("new session scratch: sheet offers it, \"\(draft.sentence)\", note \"\(draft.scratchNote ?? "none")\", folder \(draft.folder ?? "none"), worktree \(draft.offersWorktree ? "offered" : "not offered"), \(draft.sendSteps.count) send steps")
        } else {
            lines.append("new session scratch: not offered by \(draft.hostId)")
        }
        // the ways in (the sidebar's row, the page's header, the group's +, ⌥⌘N and the menus): which host each is shown for, and that starting one opens the draft in Scratch
        let ways = HostConnections.shared.shown.map { "\($0.id) \(draft.canStartScratch(on: $0.id) ? "yes" : "no")" }
        draft.clearWorkspace()
        model.shell.selection = .sessions
        model.startScratchSession()
        await draft.load()
        lines.append("new session scratch entry: offered by [\(ways.joined(separator: ", "))], started on \(draft.hostId), selection \(model.shell.selection == .newSession ? "new session" : "elsewhere"), scratch \(draft.inScratch), shortcut \(ShortcutTable().combo(for: .newScratch)?.text ?? "none"), buttons and menus \(model.scratchStart.available ? "shown" : "not shown")")
        draft.clearWorkspace()
        lines.append(scratchMenusReport())
        return lines.joined(separator: "\n")
    }

    /// For `--smoke-window`: the menus that start a scratch session as they are when opened: the File menu's item (its title, key and whether it is hidden), the Dock menu and the menu bar item's menu.
    @MainActor private func scratchMenusReport() -> String {
        var parts: [String] = []
        if let file = NSApp.mainMenu?.items.first(where: { $0.title == Copy.menuItem(which: .file) })?.submenu {
            file.delegate?.menuNeedsUpdate?(file)
            if let item = file.item(withTag: AppDelegate.scratchItemTag) {
                let key = ShortcutTable().combo(for: .newScratch).map { _ in (item.keyEquivalentModifierMask.contains(.option) ? "⌥" : "") + (item.keyEquivalentModifierMask.contains(.command) ? "⌘" : "") + item.keyEquivalent.uppercased() }
                parts.append("File \"\(item.title)\" \(key ?? "no key") \(item.isHidden ? "hidden" : "shown")")
            } else {
                parts.append("File: no item")
            }
        }
        parts.append("Dock \((NSApp.delegate as? AppDelegate)?.dockMenu().items.map(\.title) ?? [])")
        let status = NSMenu()
        let anchor = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        anchor.tag = StatusMenuGroups.anchorTag
        status.addItem(anchor)
        StatusMenuGroups.shared.rebuild(status)
        parts.append("menu bar \(status.items.map(\.title).filter { $0.contains("session") })")
        return "new session scratch menus: " + parts.joined(separator: ", ")
    }

    /// For `--smoke-window`: what the open window looks like, one line each: the minimum content size, where the two columns, the divider and the sidebar's button are
    /// (`columnsReport`), the scroll pockets (the system's blur under a bar over a scroll view), where the window's buttons sit,
    /// how the transcript is laid out and the time to merge 5,000 events.
    var structure: String {
        guard let window else { return "no window" }
        var lines = ["min content size: \(Int(Self.minContent.width)) x \(Int(Self.minContent.height))"]
        lines.append("app: \(NSApp.activationPolicy() == .regular ? "in the Dock" : "no Dock icon"), menus \(NSApp.mainMenu?.items.map(\.title) ?? [])")
        func walk(_ view: NSView) {
            if String(describing: type(of: view)) == "NSScrollPocket" {
                let frame = view.convert(view.bounds, to: nil)
                lines.append("scroll pocket: x \(Int(frame.minX.rounded())) width \(Int(frame.width.rounded())) height \(Int(frame.height.rounded()))")
            }
            view.subviews.forEach(walk)
        }
        if let content = window.contentView { walk(content) }
        lines.append(MainActor.assumeIsolated { columnsReport(window) })
        lines.append("window chrome: \(window.toolbar == nil ? "no toolbar" : "TOOLBAR PRESENT"), \(trafficLightsReport(window))")
        lines.append("sessions: \(model.sessions.rows.count) rows, \(archivedCount(model.sessions.rows)) archived, groups \(sessionGroups(model.sessions.rows).map(\.title))")
        // the sidebar's list as it is built: the hosts, the order and each host's section
        let store = SidebarStore(), hosts = model.sessions.hosts
        let sort = store.effectiveSessionSort(hostCount: hosts.count)
        let layout = sidebarSessions(model.sessions.rows, hosts: hosts, by: sort, folded: store.foldedHosts, hidden: store.hiddenHosts)
        let sections = layout.hosts.map { "\($0.host.name) [\($0.host.status)] \($0.rows.count) sessions\($0.folded ? " folded" : ", \($0.groups.map(\.title))")\($0.attention ? ", needs you dot" : "")" }
        lines.append("sidebar hosts: \(hosts.count), by \(sort.rawValue), pinned \(layout.pinned?.rows.count ?? 0), hidden \(layout.hidden.count), strips \(layout.notAnswering.map(\.name)), sections \(sections)")
        let home = sessionsPage(model.sessions.rows, by: sort, hosts: hosts)
        lines.append("sessions home: \(home.subtitle.isEmpty ? "no count" : home.subtitle), \(home.emptyState?.title() ?? "listed")")
        lines.append("transcript: timeline, no pinned headers")
        let events = longTranscriptEvents(rounds: 556)
        var transcript = Transcript()
        let start = Date()
        transcript.apply(EventsReply(events: events, next: events.count, running: true, structured: true))
        lines.append("transcript merge: \(events.count) events in \(Int(Date().timeIntervalSince(start) * 1000)) ms, \(transcript.work) processed")
        return lines.joined(separator: "\n")
    }

    /// For `--smoke-window`: the window at its smallest, one line per page with how tall the detail's card lays out. A page that asks for
    /// more than the window has (its header's 52 points apart) shows the card and the bottom of the page pushed out of the window.
    @MainActor func minimumSizeReport() async -> String {
        guard let window else { return "no window" }
        window.setContentSize(Self.minContent)
        var lines = ["at the smallest size (\(Int(Self.minContent.width)) x \(Int(Self.minContent.height))), the detail's card height per page:"]
        func splitHeight() -> Int { Int(MainActor.assumeIsolated { columnRows(in: window) }.last?.holder.height ?? 0) }
        let pages: [(String, () -> Void)] = [
            ("sessions", { self.model.shell.selection = .sessions }),
            ("new session", { self.model.shell.selection = .newSession }), ("archive", { self.model.shell.selection = .archive }),
            ("carrier", { self.model.shell.selection = .carrier }), ("terminals", { self.model.shell.selection = .terminals }),
            ("usage", { self.model.shell.selection = .usage }),
            ("first session", { self.selectFirstSession() }),
        ]
        for (name, select) in pages {
            select()
            try? await Task.sleep(for: .milliseconds(700))
            let height = splitHeight()
            lines.append("  \(name): \(height)\(height > Int(Self.minContent.height) + 40 ? "  <- taller than the window" : "")")
        }
        lines.append("  \(trafficLightsReport(window))")
        return lines.joined(separator: "\n")
    }

    /// The two rows at the top of the columns as AppKit sees them, left to right, each with the view that holds it, in points from the window's top-left: the sidebar's top row
    /// and the detail's header are the only places that are a drag area for the window (`windowDragArea`, the `DragView` of CarrierUI), so their frames are the columns' own:
    /// the row is as wide as the sidebar, and the header as wide as the detail's card. SwiftUI's own frames (the divider, the sidebar's button) are not views, so they are not here.
    @MainActor private func columnRows(in window: NSWindow) -> [(row: CGRect, holder: CGRect)] {
        guard let content = window.contentView else { return [] }
        var found: [(CGRect, CGRect)] = []
        func walk(_ view: NSView) {
            if String(describing: type(of: view)) == "DragView", let holder = view.superview?.superview {
                found.append((view.convert(view.bounds, to: content), holder.convert(holder.bounds, to: content)))
            }
            view.subviews.forEach(walk)
        }
        walk(content)
        func flipped(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX, y: content.bounds.height - rect.maxY, width: rect.width, height: rect.height) }
        return found.sorted { $0.0.minX < $1.0.minX }.map { (flipped($0.0), flipped($0.1)) }
    }

    /// One line: what the window has (the width of the sidebar's row, which is the sidebar's, and the x and width of the header, which is where the detail's card is) against
    /// what the layout says it should (`SidebarStore.shownWidth` and the gap: the sidebar stays at the window's left edge, under the detail while hidden), and where the sidebar's button
    /// and what follows it go (`HeaderMetrics`; the button is SwiftUI's, so only its wanted place is here).
    @MainActor func columnsReport(_ window: NSWindow) -> String {
        let width = Double(window.contentView?.bounds.width ?? 0)
        let rows = columnRows(in: window)
        let shown = SidebarStore.shownWidth(wanted: SidebarStore().width, container: width)
        let wantedSidebar = model.shell.sidebarShown ? shown : 0
        func box(_ rect: CGRect?) -> String { rect.map { "x \(Int($0.minX.rounded())) width \(Int($0.width.rounded()))" } ?? "missing" }
        let gap = LayoutMetrics.gap
        // on a card (Sidebar on Solid, with Cards) the row is the gap in from the window's edge
        let preferences = AppPreferences()
        let inset = preferences.value(Preference.appearanceSidebarSolid) && preferences.value(Preference.appearanceCards) ? gap : 0
        let margin = LayoutMetrics.stored().margin
        let header = CGRect(x: wantedSidebar + margin, y: 0, width: width - wantedSidebar - 2 * margin, height: 0)
        return "columns (sidebar \(model.shell.sidebarShown ? "shown" : "hidden"), \(Int(shown)) wide in a window \(Int(width)) wide, stored \(Int(SidebarStore().width))): sidebar row \(box(rows.first?.row)) (wanted x \(Int(inset)) width \(Int(shown - inset))), header \(box(rows.last?.row)) (wanted \(box(header))), sidebar button wanted x \(Int(HeaderMetrics.sidebarToggleLeft(fullScreen: false))), logo and first item x \(Int(HeaderMetrics.afterSidebarToggle(fullScreen: false)))"
    }

    /// Where the window's three buttons sit, left edge and distance of their middle from the top of the window: they are meant to be in line with the header's first item
    /// (`HeaderMetrics.trafficLightsCenterY`), and a button that is not shows here.
    private func trafficLightsReport(_ window: NSWindow) -> String {
        guard let frameView = window.contentView?.superview else { return "no buttons" }
        let places = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }.map { button -> String in
            let frame = button.convert(button.bounds, to: nil)
            return "x \(Int(frame.minX)) middle \(Int(frameView.bounds.height - frame.midY))"
        }
        return "window buttons (wanted x \(Int(HeaderMetrics.trafficLightsLeft)) middle \(Int(HeaderMetrics.trafficLightsCenterY(cards: LayoutMetrics.stored().cards)))): \(places.joined(separator: ", "))"
    }
}
