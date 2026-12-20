import Foundation

// The Fleet starting rows (drawn on Behavior) and the Programs rows (drawn on Server › Programs).

/// The row a view has to draw for.
/// The raw value is what the row is known by in Settings (its anchor), whatever its title says.
public enum EngineRowID: String, CaseIterable, Equatable {
    case serverStartOnOpen, startOnOpen, confirmStop
    case carrier, node, git, gh, path
    case orchestratorProfile
}

public struct EngineRow: Equatable {
    public let id: EngineRowID
    public let title: String
    public var detail: String
    /// The quiet monospaced line under the detail: a path, or "Not found" in its place.
    public var note: String?
    /// The `carrier` row only: the person set their own, so the row offers to go back to the one the app finds by itself, the engine inside the app (`.embedded`) or the Homebrew one.
    public var offersDefault: CarrierSource?
    /// What is wrong with the value, shown in orange in the place of the detail
    public var problem: String?
}

/// What the Programs group says about, all of it read by the caller: the paths and versions are inputs so the model is tested without a window.
public struct EnginePrograms: Equatable {
    public var carrier: String?
    /// Which `carrier` it is: the person's own ("Use another…" on the `carrier` row), the engine inside the app, or Homebrew's.
    public var carrierSource: CarrierSource?
    /// This app has an engine inside, so that is the default the row goes back to.
    public var hasEmbedded: Bool
    public var carrierVersion: String?
    public var setup: SetupSettings
    public var nodeVersion: String?
    /// Something runs at the `carrier` path: a script exists, anything else is executable.
    public var carrierRuns: Bool
    /// The versions have been read; false while `--version` is still running.
    public var versionsRead: Bool

    public init(
        carrier: String?, carrierSource: CarrierSource?, hasEmbedded: Bool = false, carrierVersion: String?, setup: SetupSettings, nodeVersion: String?, carrierRuns: Bool = true,
        versionsRead: Bool = true
    ) {
        self.carrier = carrier
        self.carrierSource = carrierSource
        self.hasEmbedded = hasEmbedded
        self.carrierVersion = carrierVersion
        self.setup = setup
        self.nodeVersion = nodeVersion
        self.carrierRuns = carrierRuns
        self.versionsRead = versionsRead
    }
}

public struct EngineGroup: Equatable {
    public let id: String
    public let title: String
    public let rows: [EngineRow]
}

/// What the app chooses about starting This Mac's server when the app opens (drawn in Server › Startup).
public func serverStartOnOpenRow(bundle: Bundle? = nil, locale: Locale = .current) -> EngineRow {
    EngineRow(id: .serverStartOnOpen, title: Copy.engineServerStartOnOpenTitle(bundle: bundle, locale: locale), detail: Copy.engineServerStartOnOpenDetail(bundle: bundle, locale: locale))
}

/// What the app chooses about starting and stopping Fleet (drawn at the top of Fleet › Behavior).
public func fleetStartingRows(configured: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> [EngineRow] {
    [
        EngineRow(
            id: .startOnOpen, title: Copy.engineStartOnOpenTitle(bundle: bundle, locale: locale),
            detail: configured ? Copy.engineStartOnOpenDetail(bundle: bundle, locale: locale) : Copy.engineStartOnOpenNotConfigured(bundle: bundle, locale: locale)
        ),
        EngineRow(id: .confirmStop, title: Copy.engineConfirmStopTitle(bundle: bundle, locale: locale), detail: Copy.engineConfirmStopDetail(bundle: bundle, locale: locale)),
    ]
}

/// The `carrier` row and the `PATH` row drawn on Server › Programs alongside the Onboarding-style `node`, `git` and `gh` rows.
public func carrierProgramRow(_ programs: EnginePrograms, bundle: Bundle? = nil, locale: Locale = .current) -> EngineRow {
    let nodeFound = programs.setup.node.isEmpty == false
    let offered: CarrierSource? = programs.carrierSource == .own ? (programs.hasEmbedded ? .embedded : .homebrew) : nil
    var row = EngineRow(id: .carrier, title: carrierProgram, detail: "", note: programs.carrier ?? Copy.engineNotFound(bundle: bundle, locale: locale), offersDefault: offered)
    if let carrier = programs.carrier {
        let version = carrierNeedsNode(carrier) && nodeFound == false
            ? (detail: nil, problem: nil) : versionLine(programs.carrierVersion, read: programs.versionsRead, program: carrierProgram, bundle: bundle, locale: locale)
        let which: String? = switch programs.carrierSource {
        case .own: Copy.engineOwnCarrier(bundle: bundle, locale: locale)
        case .embedded: Copy.engineEmbeddedCarrier(bundle: bundle, locale: locale)
        case .homebrew: Copy.engineHomebrewCarrier(bundle: bundle, locale: locale)
        case nil: nil
        }
        row.detail = [which, version.detail].compactMap { $0 }.joined(separator: " · ")
        row.problem = programs.carrierRuns ? version.problem : Copy.engineNothingRuns(bundle: bundle, locale: locale)
    }
    return row
}

public func pathEnvironmentRow(_ setup: SetupSettings, bundle: Bundle? = nil, locale: Locale = .current) -> EngineRow {
    EngineRow(
        id: .path, title: pathVariable,
        detail: setup.path.isEmpty ? Copy.enginePathMissing(bundle: bundle, locale: locale) : Copy.enginePathDetail(bundle: bundle, locale: locale),
        note: enginePath(detected: setup.path, node: setup.node)
    )
}

/// Summary and health for the Programs navigation row on Server.
public func serverProgramsRowSummary(
    carrier: String?, carrierRuns: Bool, carrierVersion: String?, tools: [OnboardingToolRow], bundle: Bundle? = nil, locale: Locale = .current
) -> (detail: String, needsAttention: Bool) {
    let carrierReady = carrier != nil && carrierRuns
    let node = tools.first { $0.id == .node }
    let git = tools.first { $0.id == .git }
    let gh = tools.first { $0.id == .gh }
    // the executable inside the app runs with no Node
    let nodeRuns = carrier.map(carrierIsEmbeddedExecutable) != true

    let needsAttention = carrierReady == false
        || (nodeRuns && (node?.status.needsAttentionForServer ?? false))
        || (git?.status.needsAttentionForServer ?? false)

    let carrierLabel = carrierVersion.map { "\(carrierProgram) \($0.trimmingCharacters(in: CharacterSet(charactersIn: "v")))" } ?? carrierProgram
    var parts = [carrierLabel]
    if let node {
        if case .ready(let info) = node.status, let v = info.version {
            parts.append("Node.js \(v.trimmingCharacters(in: CharacterSet(charactersIn: "v")))")
        } else {
            parts.append("Node.js")
        }
    }
    if let git {
        if case .ready(let info) = git.status, let v = info.version { parts.append("git \(v)") } else { parts.append("git") }
    }
    if gh != nil { parts.append("gh") }
    let detail = parts.isEmpty ? Copy.serverProgramsSummary(bundle: bundle, locale: locale) : parts.joined(separator: " · ")
    return (detail, needsAttention)
}

private extension OnboardingToolStatus {
    var needsAttentionForServer: Bool {
        switch self {
        case .missing, .tooOld: true
        case .checking, .ready, .notSignedIn, .serverUnavailable: false
        }
    }
}

/// Legacy grouping helper kept for unit tests covering `carrier`, `node`, and `PATH` formatting.
public func programRows(_ programs: EnginePrograms, bundle: Bundle? = nil, locale: Locale = .current) -> [EngineRow] {
    let setup = programs.setup
    let nodeFound = setup.node.isEmpty == false
    var nodeRow = EngineRow(id: .node, title: nodeProgram, detail: "", note: nodeFound ? setup.node : Copy.engineNotFound(bundle: bundle, locale: locale))
    if nodeFound {
        let version = versionLine(programs.nodeVersion, read: programs.versionsRead, program: nodeProgram, bundle: bundle, locale: locale)
        nodeRow.detail = version.detail ?? ""
        let tooOld = programs.nodeVersion.flatMap(parseNodeVersion).flatMap { $0.isSupported ? nil : Copy.engineNodeTooOld(minimum: nodeMinimumMajor, bundle: bundle, locale: locale) }
        nodeRow.problem = tooOld ?? version.problem
    }
    return [carrierProgramRow(programs, bundle: bundle, locale: locale), nodeRow, pathEnvironmentRow(setup, bundle: bundle, locale: locale)]
}

/// What a row says of a version: still reading, the version, or that the program did not answer (a problem).
private func versionLine(_ version: String?, read: Bool, program: String, bundle: Bundle?, locale: Locale) -> (detail: String?, problem: String?) {
    guard read else { return (Copy.engineVersionReading(bundle: bundle, locale: locale), nil) }
    guard let version else { return (nil, Copy.engineVersionNoAnswer(program: program, bundle: bundle, locale: locale)) }
    return (Copy.engineVersion(version: String(version.trimmingPrefix("v")), bundle: bundle, locale: locale), nil)
}

/// The programs' names are the commands, not words: the same in every language.
private let carrierProgram = "carrier", nodeProgram = "node", pathVariable = "PATH"
