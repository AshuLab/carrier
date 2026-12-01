import Foundation

/// Canonical path for the persisted terminal workspace: `<Carrier folder>/app/state/terminals.json`.
public func terminalWorkspaceURL(carrierFolder: String) -> URL {
    URL(fileURLWithPath: CarrierPlaces(folder: carrierFolder).terminals, isDirectory: false)
}

/// Versioned snapshot of all open terminal owners, tabs, split layouts, ratios, focus, and working directories.
public struct PersistedTerminalWorkspace: Equatable, Codable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var workspaces: [TerminalWorkspace]

    public init(schemaVersion: Int = Self.currentSchemaVersion, workspaces: [TerminalWorkspace]) {
        self.schemaVersion = schemaVersion
        self.workspaces = workspaces
    }
}

public extension TerminalRegistry {
    func exportPersistedWorkspace() -> PersistedTerminalWorkspace {
        // Ephemeral `.epic` Continue-in-Terminal drawers are excluded so launch never replays one-shot resume CLIs without scoped envVars.
        let strippedWorkspaces = workspaces.compactMap { workspace -> TerminalWorkspace? in
            if case .epic = workspace.owner {
                return nil
            }
            return TerminalWorkspace(
                owner: workspace.owner,
                tabs: workspace.tabs.map { tab in
                    var copy = tab
                    for paneId in copy.panes.keys {
                        copy.panes[paneId]?.envVars = [:]
                    }
                    return copy
                },
                activeTabId: workspace.activeTabId
            )
        }
        return PersistedTerminalWorkspace(
            schemaVersion: PersistedTerminalWorkspace.currentSchemaVersion,
            workspaces: strippedWorkspaces
        )
    }

    init(
        restoring persisted: PersistedTerminalWorkspace,
        knownSessionIds: Set<String>? = nil,
        fallbackDirectory: String = NSHomeDirectory(),
        directoryExists: (String) -> Bool = isAccessibleTerminalDirectory
    ) {
        self.init()
        guard persisted.schemaVersion == PersistedTerminalWorkspace.currentSchemaVersion else {
            return
        }

        let safeFallback = directoryExists(fallbackDirectory)
            ? fallbackDirectory
            : resolveWorkingDirectory(NSHomeDirectory(), fallback: NSHomeDirectory(), directoryExists: directoryExists)
        var usedTabIds: Set<UUID> = []
        var usedPaneIds: Set<UUID> = []
        var mergedWorkspacesByOwner: [TerminalOwner: TerminalWorkspace] = [:]
        var ownerOrder: [TerminalOwner] = []

        for workspace in persisted.workspaces {
            switch workspace.owner {
            case .terminal:
                break
            case .epic:
                continue
            case .session(let sessionId):
                if let knownSessionIds, knownSessionIds.contains(sessionId) == false {
                    continue
                }
            }

            var cleanTabs: [TerminalTab] = []
            for var tab in workspace.tabs {
                guard usedTabIds.insert(tab.id).inserted else { continue }
                tab.owner = workspace.owner

                var cleanPanes: [UUID: TerminalPane] = [:]
                for (paneKey, rawPane) in tab.panes {
                    guard usedPaneIds.insert(paneKey).inserted else { continue }
                    let resolvedCwd = resolveWorkingDirectory(
                        rawPane.workingDirectory,
                        fallback: safeFallback,
                        directoryExists: directoryExists
                    )
                    let canonicalPane = TerminalPane(
                        id: paneKey,
                        title: rawPane.title,
                        customTitle: rawPane.customTitle,
                        workingDirectory: resolvedCwd,
                        envVars: [:],
                        command: rawPane.command,
                        waitAfterCommand: rawPane.waitAfterCommand
                    )
                    cleanPanes[paneKey] = canonicalPane
                }

                guard cleanPanes.isEmpty == false else { continue }
                tab.panes = cleanPanes
                tab.normalize()
                cleanTabs.append(tab)
            }

            guard cleanTabs.isEmpty == false else { continue }
            if var existing = mergedWorkspacesByOwner[workspace.owner] {
                existing.tabs.append(contentsOf: cleanTabs)
                if existing.activeTabId == nil {
                    existing.activeTabId = workspace.activeTabId
                }
                mergedWorkspacesByOwner[workspace.owner] = existing
            } else {
                mergedWorkspacesByOwner[workspace.owner] = TerminalWorkspace(
                    owner: workspace.owner,
                    tabs: cleanTabs,
                    activeTabId: workspace.activeTabId
                )
                ownerOrder.append(workspace.owner)
            }
        }

        let cleanWorkspaces = ownerOrder.compactMap { mergedWorkspacesByOwner[$0] }
        replaceContents(with: cleanWorkspaces)
    }
}

public typealias TerminalWorkspaceLoadRejection = StateFileRejection
public typealias TerminalWorkspaceLoadResult = StateFileLoad<PersistedTerminalWorkspace>

extension PersistedTerminalWorkspace: VersionedState {}

/// Pure file-store seam for saving and restoring `PersistedTerminalWorkspace`.
/// Pass `fileURL: nil` to disable disk I/O during `--fixture`, `--selftest`, or in-memory tests.
public struct TerminalWorkspaceFileStore: Sendable {
    public let fileURL: URL?
    private let file: StateFile<PersistedTerminalWorkspace>

    public init(
        fileURL: URL?,
        log: @escaping @Sendable (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.fileURL = fileURL
        self.file = StateFile(fileURL: fileURL, label: "terminal workspace", log: log, now: now)
    }

    public func load() -> PersistedTerminalWorkspace? {
        guard case .loaded(let workspace) = loadResult() else { return nil }
        return workspace
    }

    public func loadResult() -> TerminalWorkspaceLoadResult { file.loadResult() }

    @discardableResult
    public func save(_ persisted: PersistedTerminalWorkspace) -> Bool {
        file.save(PersistedTerminalWorkspace(
            schemaVersion: persisted.schemaVersion,
            workspaces: persisted.workspaces.map { workspace in
                TerminalWorkspace(
                    owner: workspace.owner,
                    tabs: workspace.tabs.map { tab in
                        var copy = tab
                        for paneId in copy.panes.keys {
                            copy.panes[paneId]?.envVars = [:]
                        }
                        return copy
                    },
                    activeTabId: workspace.activeTabId
                )
            }
        ))
    }
}
