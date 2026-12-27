import Foundation
import Observation

// What the window's shell holds apart from Carrier's data: what is selected and which side columns are shown
// (docs/specs/macos-app-redesign.md, story 10). The views bind to it; nothing here touches AppKit or SwiftUI.

/// What the sidebar can select.
public enum Selection: Hashable {
    case sessions
    /// A session of any host, by its key (docs/adr/server/0077).
    case session(SessionKey)
    /// The draft of a session that does not exist yet.
    case newSession
    case terminals
    case terminal(id: UUID)
    case archive
    case carrier
    /// The Usage page of the sidebar foot, under Settings: quotas and consumption, not a section with a list of its own.
    case usage
    case epic(repo: String, issue: Int)
    /// One agent's session of an epic, over its timeline; `session` is the execution id of any of its runs.
    case agent(repo: String, issue: Int, session: String)

    /// The page a selection belongs to: an agent's session is part of its epic's.
    public var page: Selection {
        if case .agent(let repo, let issue, _) = self { .epic(repo: repo, issue: issue) } else { self }
    }
}

/// Which of the Sessions, Terminal, Carrier and Archive sections is unfolded; the others are folded.
public enum OpenSection: String { case sessions, terminal, carrier, archive, snoozed }

/// The modifier keys a shortcut can carry.
public struct ShortcutModifiers: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = ShortcutModifiers(rawValue: 1)
    public static let shift = ShortcutModifiers(rawValue: 2)
    public static let option = ShortcutModifiers(rawValue: 4)
    public static let control = ShortcutModifiers(rawValue: 8)
}

/// What a shortcut asks of the window.
public enum ShortcutAction: Equatable {
    case select(Selection)
    /// Search the section that is open.
    case search
    /// Back and forward through the places chosen, as the toolbar's ‹ and › do.
    case back, forward
    /// Open the command palette, or close it when it is open.
    case palette
    /// Open the quick open of the open session's files, or close it when it is open.
    case quickOpen
    /// The session after or before the open one in the order the sidebar shows, stopping at the ends.
    case nextSession, previousSession
    /// Archive the open session.
    case archiveSession
    /// Start a scratch session: New session with Scratch chosen, on a host that offers it (nothing when none does).
    case newScratch
    /// Something in the open conversation; nothing without one.
    case conversation(ConversationAction)
}

/// What a shortcut asks of the open conversation.
public enum ConversationAction: Equatable {
    case focusBox, stopAgent, jumpToLatest, toggleToolFolds, copyLastAnswer
    /// The Stop button in a subagent view's header: not a shortcut, the header is the window's and the conversation holds the host.
    case stopSubagent
    /// The Stop of the Subagents and Processes lists in the window's header: one task (a subagent's or a process's `taskId`), all the subagents of the list, or all the
    /// processes. Also the header's, so the conversation holds the host. Clear hides what ended from the list, in the conversation too.
    case stopTask(String), stopSubagents, stopProcesses
    case clearSubagents, clearProcesses
    /// The global shortcut: focus the message box and start or stop its dictation.
    case dictate
}

/// A request to the open conversation; `count` makes asking twice a change the view can see.
public struct ConversationRequest: Equatable {
    public let action: ConversationAction
    public let count: Int
}

/// The action a key runs, from the shortcut table; a combination no action has, or one without ⌘, ⌃ or ⌥, is nothing. `key` is the character
/// without modifiers.
public func shortcutAction(key: String, modifiers: ShortcutModifiers, in table: ShortcutTable = ShortcutTable()) -> ShortcutAction? {
    KeyCombo(key: key, modifiers: modifiers).flatMap { table.command(for: $0)?.action }
}

/// A request to open the search of a section; `count` makes asking twice a change the views can see.
public struct SearchRequest: Equatable {
    public let section: OpenSection
    public let count: Int
}

/// A request to open or close the command palette or the quick open; `count` makes asking twice a change the view can see.
public struct PaletteRequest: Equatable {
    public let count: Int
}

/// A request to archive the open session; `count` makes asking twice a change the views can see.
public struct ArchiveRequest: Equatable {
    public let session: SessionKey
    public let count: Int
}

@Observable public final class WindowShell {
    /// Choosing the Sessions home or a session opens Sessions, an epic or the Carrier home opens the card, Archive opens its list; the
    /// rest leave it. `chooseArchived` puts Archive back after choosing a session from its list.
    public var selection: Selection = .newSession {
        didSet {
            history.visit(selection)
            if selection == .newSession, navigating == false {
                if oldValue == .newSession { newSessionRestarted += 1 }
                // told before any view reads the draft, with the place the window was at: the draft takes its host from it
                newSessionOpening?(oldValue)
            }
            subagents = []
            subagentHeader = nil
            // what the open conversation pushed to the header stays when the same session is chosen again: the conversation is not made anew, so it would not push it again
            if oldValue != selection {
                subagentsList = .empty
                processes = nil
                run = nil
            }
            // Usage remembers where the window came from, and forgets it the moment the window goes anywhere else
            if selection == .usage {
                if oldValue != .usage { placeBeforeUsage = oldValue }
            } else {
                placeBeforeUsage = nil
            }
            switch selection {
            case .sessions, .session, .newSession: open = .sessions
            case .terminals, .terminal: open = .terminal
            case .carrier, .epic, .agent: open = .carrier
            case .archive: open = .archive
            case .usage: break
            }
        }
    }
    /// Where the window was when it came to Usage, nil when it is not on Usage or has nowhere to go back to.
    @ObservationIgnored public private(set) var placeBeforeUsage: Selection?

    /// The Usage button of the sidebar's foot is a toggle: from anywhere it opens Usage, and on Usage it goes back to where the window was. Going anywhere else
    /// in between (a section, a session, ‹) makes Usage the place the window left, so the next click opens it again. The place that is gone (an archived session) is
    /// not gone back to, and the draft of a new session is kept, as ‹ keeps it.
    public func toggleUsage() {
        guard selection == .usage else { selection = .usage; return }
        navigate(to: placeBeforeUsage ?? .newSession)
    }

    /// A session that was archived or deleted while it is on screen has nothing to show: the window goes to a new session, where the next task starts.
    public func sessionRemoved(_ key: SessionKey) {
        if placeBeforeUsage == .session(key) { placeBeforeUsage = nil }
        if selection == .session(key) { selection = .newSession }
        history.forget(.session(key))
    }

    /// The places the selection has been at; ‹ and › in the window's toolbar walk it. Every change of the selection is a visit.
    public private(set) var history = SelectionHistory()

    /// ‹: the selection goes to the one before. The history is already there, so the selection's visit adds nothing.
    /// The draft of a new session is kept: going back to it is not opening it, which starts it blank.
    public func goBack() {
        history.back()
        navigate(to: history.current)
    }

    /// Out of an agent's session, always to its epic's timeline: as ‹ when that is the place before, so › opens the session again.
    public func leaveAgent() {
        guard case .agent = selection else { return }
        if history.previous == selection.page { goBack() } else { selection = selection.page }
    }

    /// ›: the selection goes to the one after.
    public func goForward() {
        history.forward()
        navigate(to: history.current)
    }

    @ObservationIgnored private var navigating = false

    private func navigate(to place: Selection) {
        navigating = true
        selection = place
        navigating = false
    }

    /// A terminal that was closed leaves the history, as a session that is gone does.
    public func terminalRemoved(_ id: UUID) {
        if placeBeforeUsage == .terminal(id: id) { placeBeforeUsage = nil }
        history.forget(.terminal(id: id))
    }

    /// The call of the subagent view open over the open conversation, or over an epic's Agent output; empty with none open. Back leaves it, and so
    /// does leaving the session. It is a list for the views that bind it, and holds one call.
    public var subagents: [String] = []
    /// What the window's header says of the last one, set by the conversation, which has the events; nil with none open.
    public var subagentHeader: SubagentHeader?
    /// The open session's subagents, set by the conversation, for the header's Subagents button; empty on any other page.
    public var subagentsList: SubagentsList = .empty
    /// The open session's background processes, set by the conversation, for the header's Processes button; nil with none and on any other page.
    public var processes: ProcessesCard?
    /// The open session when it is a provider run, set by the conversation: the header names it, as no row of the list does; nil for any other.
    public var run: OpenRun?
    /// Called as New session opens, with the selection it left: how the draft chooses its host (`NewSessionModel.opened(from:)`).
    @ObservationIgnored public var newSessionOpening: ((Selection) -> Void)?
    /// Called by the Scratch shortcut: the app picks the host, fills the draft and opens New session, which only it can do.
    @ObservationIgnored public var scratchRequested: (() -> Void)?
    /// Counts the times New session was asked for while its draft was already open (the + or ⌘N on it): the draft starts over each time. Coming
    /// back to it from another page does not count: the draft is as the person left it.
    public private(set) var newSessionRestarted = 0
    /// The unfolded section; nil when all are folded.
    public var open: OpenSection?
    public var sidebarShown = true
    public var inspectorShown = true
    /// Terminal owners (chat sessions or epics) whose bottom embedded-terminal drawer is currently expanded.
    public var terminalDrawerOwners: Set<TerminalOwner> = []
    /// The last ⌘F, for the open section's search to show itself.
    public private(set) var searchRequest: SearchRequest?
    /// The last request to the open conversation.
    public private(set) var conversationRequest: ConversationRequest?
    /// The last ⌘P, for the window to open or close the palette.
    public private(set) var paletteRequest: PaletteRequest?
    /// The last ⇧⌘O, for the window to open or close the quick open of the open session's files; none when the open page is not a session.
    public private(set) var quickOpenRequest: PaletteRequest?
    /// Whether the command palette is over the window: set by the view that draws it; while it is, the key monitor leaves the other shortcuts alone.
    public var paletteOpen = false
    /// The last ⇧⌘A, for the window to archive that session through the host.
    public private(set) var archiveRequest: ArchiveRequest?

    public init(open: OpenSection? = .sessions) { self.open = open }

    /// Choosing a session from the Archive list: selecting it unfolds Sessions, so Archive is put back and the list chosen from stays.
    public func chooseArchived(_ key: SessionKey) {
        selection = .session(key)
        open = .archive
    }

    /// A row of the header's Provider runs or Sessions list opens that session in the window.
    public func openHandedOver(_ id: String, host: String) { selection = .session(SessionKey(host: host, id: id)) }

    /// The same from the Snoozed list: the session opens and the Snoozed section stays open.
    public func chooseSnoozed(_ key: SessionKey) {
        selection = .session(key)
        open = .snoozed
    }

    /// Opens a subagent from the header's Subagents list, replacing any open subagent at the conversation's level; choosing the one already
    /// open changes nothing.
    public func jumpToSubagent(_ call: String) {
        guard subagents.last != call else { return }
        subagents = [call]
    }
    /// Back: from the subagent view to the conversation.
    public func leaveSubagent() { _ = subagents.popLast() }

    public func toggleSidebar() { sidebarShown.toggle() }
    public func toggleInspector() { inspectorShown.toggle() }

    public func isTerminalDrawerOpen(for owner: TerminalOwner) -> Bool {
        terminalDrawerOwners.contains(owner)
    }

    public func setTerminalDrawerOpen(_ open: Bool, for owner: TerminalOwner) {
        if open {
            terminalDrawerOwners.insert(owner)
        } else {
            terminalDrawerOwners.remove(owner)
        }
    }

    public func toggleTerminalDrawer(for owner: TerminalOwner) {
        setTerminalDrawerOpen(isTerminalDrawerOpen(for: owner) == false, for: owner)
    }

    /// Runs a shortcut: a selection as a click on it would, ⌘F as a request to the open section (nothing with both folded). The
    /// session shortcuts read `sessions` in the order `sort` gives the sidebar (By host walks the hosts' sections, hidden and folded hosts included); with none open, next picks the first and previous the last.
    public func perform(_ action: ShortcutAction, sessions: [SessionRow] = [], sort: SessionSort = .workspace, hosts: [HostLabel] = []) {
        switch action {
        case .select(let next): selection = next
        case .search:
            if let open { searchRequest = SearchRequest(section: open, count: (searchRequest?.count ?? 0) + 1) }
        case .palette: paletteRequest = PaletteRequest(count: (paletteRequest?.count ?? 0) + 1)
        case .quickOpen:
            if case .session = selection { quickOpenRequest = PaletteRequest(count: (quickOpenRequest?.count ?? 0) + 1) }
        case .newScratch: scratchRequested?()
        case .back: goBack()
        case .forward: goForward()
        case .nextSession, .previousSession:
            let keys = sidebarSessions(sessions, hosts: hosts, by: sort).rows.map(\.key)
            let step = action == .nextSession ? 1 : -1
            var current: Int?
            if case .session(let key) = selection { current = keys.firstIndex(of: key) }
            let target = current.map { $0 + step } ?? (step > 0 ? 0 : keys.count - 1)
            if keys.indices.contains(target) { selection = .session(keys[target]) }
        case .archiveSession:
            if case .session(let key) = selection, sessions.contains(where: { $0.key == key && $0.archived == false }) {
                archiveRequest = ArchiveRequest(session: key, count: (archiveRequest?.count ?? 0) + 1)
            }
        case .conversation(let action):
            // the draft of a new session has a message box too, which takes the two actions that are about a box
            let asked: Bool
            switch selection {
            case .session: asked = true
            case .newSession: asked = action == .focusBox || action == .dictate
            default: asked = false
            }
            if asked { conversationRequest = ConversationRequest(action: action, count: (conversationRequest?.count ?? 0) + 1) }
        }
    }

    /// Back to how a freshly opened window starts.
    public func reset(open: OpenSection? = .sessions) {
        selection = .newSession
        history = SelectionHistory()
        self.open = open
        sidebarShown = true
        inspectorShown = true
        terminalDrawerOwners = []
        searchRequest = nil
        paletteRequest = nil
        quickOpenRequest = nil
        paletteOpen = false
        conversationRequest = nil
        archiveRequest = nil
    }
}
