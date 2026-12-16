import AppKit
import CarrierCore
import CarrierTerminal
import Foundation
import Observation

/// Manages the embedded terminal tabs and split panes, one `TerminalSession` per pane id (so reordering or moving a pane keeps its shell and
/// scrollback), search, settings synchronization, workspace persistence, and process close confirmation.
@MainActor
@Observable
final class CarrierTerminalStore {
    private static var _shared: CarrierTerminalStore?

    /// Populated by `WindowController` once chat sessions load so lazy init or live store can prune removed sessions.
    static var lastKnownSessions: KnownSessions?

    static var sharedIfInitialized: CarrierTerminalStore? { _shared }

    static var shared: CarrierTerminalStore {
        if let existing = _shared { return existing }
        let signpost = Signposts.launch.beginInterval("terminal store")
        defer { Signposts.launch.endInterval("terminal store", signpost) }
        let isSelfTest = CommandLine.arguments.contains("--selftest")
        let store = CarrierTerminalStore(
            observesSystemAppearance: true,
            known: lastKnownSessions
        )
        if isSelfTest == false {
            store.onCloseConfirmationNeeded = { _, question in ask(question) }
            store.onNotice = { AppNotifications.react(toTerminal: $0) }
        }
        _shared = store
        return store
    }

    var registry: TerminalRegistry
    /// The terminal list's groups and which terminal is in which (`terminal-sidebar.json`); read only through `sidebarSections`.
    var sidebar = TerminalSidebarLayout()
    /// The terminal whose name is open for typing in the list (F2, Rename, a double-click).
    var renamingTerminal: UUID?
    var appearanceProfile: TerminalAppearanceProfile
    /// What every pane is given for the current look (its `shell` group is the pane's own, see `configuration(for:)`).
    @ObservationIgnored var configuration: TerminalConfiguration
    @ObservationIgnored let fileStore: TerminalWorkspaceFileStore
    @ObservationIgnored let sidebarFileStore: StateFile<TerminalSidebarLayout>
    /// What `terminal-sidebar.json` holds now, so a save that changes nothing writes nothing.
    @ObservationIgnored var lastSavedSidebar = TerminalSidebarLayout()
    /// Set when the file is of a newer schema or cannot be read: it is left as it is, as `terminals.json` is.
    @ObservationIgnored var sidebarWriteBlocked = false
    @ObservationIgnored let preferences: AppPreferences
    @ObservationIgnored let processInspector: any TerminalProcessInspecting
    /// What each pane's last finished command did; `--fixture` seeds it with made-up ones.
    @ObservationIgnored let status = TerminalStatusModel()
    @ObservationIgnored let processSampler: any ProcessSampler
    /// What runs on each pane's tty, sampled while the rows are on screen; `--fixture` swaps it for one that answers from made-up data.
    @ObservationIgnored lazy var process = TerminalProcessModel(sampler: processSampler) { [weak self] in self?.ttyName(of: $0) }
    /// Where the shell hooks are written: `<Carrier folder>/app/cache/terminal-shell`.
    @ObservationIgnored let integrationDirectory: URL
    /// Temporary folder created when this store uses an ephemeral integration directory, removed on teardown/deinit.
    @ObservationIgnored let ephemeralIntegrationRoot: URL?
    @ObservationIgnored let processEnvironment: [String: String]
    @ObservationIgnored let persistDebounceNanoseconds: UInt64

    /// The sessions of the panes shown or shown once, by `paneId`.
    @ObservationIgnored var sessions: [UUID: TerminalSession] = [:]
    /// The text size a pane was zoomed to (⌘+, ⌘-), by `paneId`: in memory, forgotten when the pane closes, kept when the font size preference changes.
    @ObservationIgnored var fontSizeOverrides: [UUID: Double] = [:]
    /// What the store last saw of each session, to tell what changed when one does.
    @ObservationIgnored var observed: [UUID: PaneObservation] = [:]
    /// The panes whose command failed, by exit status: they stay as they ended until Return closes them.
    var held: [UUID: Int32] = [:]
    @ObservationIgnored var persistTask: Task<Void, Never>?
    @ObservationIgnored var defaultsObserver: NSObjectProtocol?
    @ObservationIgnored var accessibilityObserver: NSObjectProtocol?
    @ObservationIgnored var appearanceObserver: NSKeyValueObservation?
    @ObservationIgnored var keyMonitor: Any?
    @ObservationIgnored var lastAppliedAppearance: TerminalAppearanceProfile?
    @ObservationIgnored var hasLoadedOrMutatedPersistence: Bool
    @ObservationIgnored var persistenceWriteBlocked = false
    @ObservationIgnored var missingSessionsInPreviousPoll: Set<SessionKey> = []
    @ObservationIgnored var pendingCloseTargets: Set<TerminalCloseTarget> = []
    @ObservationIgnored var isTornDown = false
    @ObservationIgnored var focusedPaneResolverForTests: (() -> UUID?)?

    /// Asks the person before a pane that a close would stop is closed.
    @ObservationIgnored var onCloseConfirmationNeeded: (@MainActor (TerminalCloseTarget, Question) -> Bool)?
    /// Told when a program in a pane asks for a desktop notification (OSC 9, OSC 777); the app sends it to its notifications.
    @ObservationIgnored var onNotice: (@MainActor (TerminalNoticeInput) -> Void)?

    init(
        fileStore: TerminalWorkspaceFileStore? = nil,
        sidebarFileStore: StateFile<TerminalSidebarLayout>? = nil,
        preferences: AppPreferences = AppPreferences(),
        scheme: ThemeScheme? = nil,
        processSampler: any ProcessSampler = SystemProcessSampler(),
        processInspector: (any TerminalProcessInspecting)? = nil,
        integrationDirectory: URL? = nil,
        processEnvironment: [String: String] = ProcessInfo.processInfo.environment,
        persistDebounceNanoseconds: UInt64 = 250_000_000,
        observesSystemAppearance: Bool = false,
        known: KnownSessions? = nil,
        fallbackDirectory: String = NSHomeDirectory(),
        initialRegistry: TerminalRegistry? = nil
    ) {
        let isEphemeralRun = CommandLine.arguments.contains("--fixture") || CommandLine.arguments.contains("--selftest")
        let resolvedStore = fileStore ?? TerminalWorkspaceFileStore(
            fileURL: isEphemeralRun ? nil : terminalWorkspaceURL(carrierFolder: currentCarrierFolder())
        )
        self.fileStore = resolvedStore
        let resolvedSidebarStore = sidebarFileStore ?? StateFile(
            fileURL: resolvedStore.fileURL?.deletingLastPathComponent().appendingPathComponent(TerminalSidebarLayout.fileName),
            label: "terminal sidebar"
        )
        self.sidebarFileStore = resolvedSidebarStore
        self.preferences = preferences
        self.processSampler = processSampler
        self.processInspector = processInspector ?? SamplerProcessInspector(sampler: processSampler)
        self.processEnvironment = processEnvironment
        let ephemeralRoot: URL?
        let derivedCarrierFolder: URL
        if isEphemeralRun == false, let dir = resolvedStore.fileURL?.deletingLastPathComponent() {
            let app = dir.deletingLastPathComponent() // the store is <folder>/app/state/terminals.json
            derivedCarrierFolder = dir.lastPathComponent == "state" && app.lastPathComponent == "app" ? app.deletingLastPathComponent() : dir
            ephemeralRoot = nil
        } else {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                "carrier-ephemeral-terminal-\(UUID().uuidString)",
                isDirectory: true
            )
            derivedCarrierFolder = root
            ephemeralRoot = integrationDirectory == nil ? root : nil
        }
        self.ephemeralIntegrationRoot = ephemeralRoot
        self.integrationDirectory = integrationDirectory ?? URL(
            fileURLWithPath: CarrierPlaces(folder: derivedCarrierFolder.path).terminalShell, isDirectory: true
        )
        self.persistDebounceNanoseconds = persistDebounceNanoseconds

        let appearance = Self.makeAppearanceState(preferences: preferences, scheme: scheme)
        self.appearanceProfile = appearance.profile
        self.configuration = appearance.configuration
        self.lastAppliedAppearance = appearance.profile

        if let initialRegistry {
            self.registry = initialRegistry
            self.hasLoadedOrMutatedPersistence = true
        } else {
            switch resolvedStore.loadResult() {
            case .loaded(let persisted):
                self.registry = TerminalRegistry(
                    restoring: persisted,
                    known: known,
                    fallbackDirectory: fallbackDirectory
                )
                self.hasLoadedOrMutatedPersistence = true
            case .missing:
                self.registry = TerminalRegistry()
                self.hasLoadedOrMutatedPersistence = false
            case .rejected(.corrupt(backedUp: true)):
                // Corrupt file was safely moved to .bak.<timestamp>; allow saving new layout cleanly.
                self.registry = TerminalRegistry()
                self.hasLoadedOrMutatedPersistence = false
            case .rejected:
                self.registry = TerminalRegistry()
                self.hasLoadedOrMutatedPersistence = false
                self.persistenceWriteBlocked = true
            }
        }

        let known = Set(registry.terminalOrder)
        switch resolvedSidebarStore.loadResult() {
        case .loaded(let persisted):
            self.sidebar = persisted.reconciled(known: known)
            self.lastSavedSidebar = persisted
        case .missing, .rejected(.corrupt(backedUp: true)):
            break
        case .rejected:
            // a newer app's file or one that cannot be read is left as it is; every terminal shows, in no group
            self.sidebarWriteBlocked = true
        }

        if observesSystemAppearance {
            installAppearanceObservers()
            installKeyMonitor()
        }
    }

    isolated deinit {
        removeAppearanceObservers()
        removeKeyMonitor()
        cleanupEphemeralIntegrationDirectory()
    }

    // MARK: - Queries

    var hasLiveSurfaces: Bool { sessions.isEmpty == false }
    func tabs(for owner: TerminalOwner) -> [TerminalTab] { registry.tabs(for: owner) }
    func activeTabId(for owner: TerminalOwner) -> UUID? { registry.activeTabId(for: owner) }
    func activeTab(for owner: TerminalOwner) -> TerminalTab? { registry.activeTab(for: owner) }
    func activePane(for owner: TerminalOwner) -> CarrierCore.TerminalPane? { registry.activePane(for: owner) }
    func tab(id tabId: UUID) -> TerminalTab? { registry.tab(id: tabId) }
    func pane(id paneId: UUID) -> CarrierCore.TerminalPane? { registry.pane(id: paneId) }
    /// The tty of a pane's shell as the sampler names it, nil while the pane has no session.
    func ttyName(of paneId: UUID) -> String? {
        sessions[paneId]?.ttyName.flatMap(shortTTYName)
    }
    func standaloneTerminals() -> [StandaloneTerminalSummary] { registry.standaloneTerminals() }
    func standaloneTerminal(id: UUID) -> StandaloneTerminalSummary? { registry.standaloneTerminal(id: id) }
}
