import Foundation

// The editor of an account of `providers.json` (docs/specs/providers-in-settings.md, docs/adr/0020). The app checks what it cheaply can while the person types
// with the rules of `src/config/providers.ts` (the name's pattern, the range of Auto-compact, absolute paths for the binary, the flags Carrier sets itself);
// the write is a request to the sessions service (ADR 0053), which refuses what the rules refuse, and the rest is the host's, which answers `problem` on the next `providers`.

public enum IdleCompaction: Equatable, CaseIterable {
    case useDefault, never, always

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .useDefault: Copy.providersIdle(which: .useDefault, bundle: bundle, locale: locale)
        case .never: Copy.providersIdle(which: .never, bundle: bundle, locale: locale)
        case .always: Copy.providersIdle(which: .always, bundle: bundle, locale: locale)
        }
    }
}

/// The editor's fields as the person typed them. An empty text is a key that is not there.
public struct AccountDraft: Equatable {
    public var displayName = ""
    public var label = ""
    /// nil is the tool's own mark.
    public var icon: AccountIcon?
    public var color: AccountColor?
    public var command = ""
    public var configDir = ""
    public var autoCompact = ""
    /// One argument per line.
    public var launchArgs = ""
    public var idle = IdleCompaction.useDefault
    /// What a chat or a delegation on the account starts with; empty is the tool's own.
    public var model = ""
    public var effort = ""
    /// Which of those two the file had when the draft was read: an emptied one that it had is written as `null`, which removes it; one it never had is left out of the request.
    private var hadDefaults: Set<String> = []

    public init() {}

    /// The draft of an account as the host says its file has it (`providers`).
    public init(account: HostProviders.Account) {
        displayName = account.displayName ?? ""
        let identity = ProviderIdentity(icon: account.icon, color: account.color, label: account.label)
        label = identity.label ?? ""
        icon = identity.icon
        color = identity.color
        command = account.command ?? ""
        configDir = account.configDir ?? ""
        model = account.model ?? ""
        effort = account.effort ?? ""
        hadDefaults = Set([account.model == nil ? nil : "model", account.effort == nil ? nil : "effort"].compactMap { $0 })
        autoCompact = account.autoCompact?.text ?? ""
        launchArgs = (account.launchArgs ?? []).joined(separator: "\n")
        if let idleCompaction = account.idleCompaction { idle = idleCompaction ? .always : .never }
    }

    /// The two defaults a request carries: a filled one, or an emptied one the file had.
    var writtenDefaults: [String: String] {
        ["model": model, "effort": effort].filter { $0.value.isEmpty == false || hadDefaults.contains($0.key) }
    }

    /// The arguments: the non-empty lines, each trimmed.
    var arguments: [String] {
        launchArgs.split(separator: "\n", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false }
    }

    /// The fields in the order they are shown, with the key of each, which is what a problem is keyed by.
    public static let fields = ["displayName", "label", "icon", "color", "command", "configDir", "autoCompact", "launchArgs", "idleCompaction"]
}

/// "~" or "~/..." or "/...", with no control character: what the schema accepts once `~` is expanded.
private func isAbsolute(_ path: String) -> Bool {
    (path.hasPrefix("/") || path == "~" || path.hasPrefix("~/")) && path.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F }
}

/// The config folder as the file keeps it. The engine takes an absolute path or one that starts with `~/`, and a person can type anything: a
/// path that is neither is taken from the home folder (`work` is `~/work`, `./work` too), so the file is always one the engine reads.
public func normalizedConfigDir(_ text: String) -> String {
    let path = text.trimmingCharacters(in: .whitespaces)
    if path.isEmpty || isAbsolute(path) { return path }
    return "~/" + (path.hasPrefix("./") ? String(path.dropFirst(2)) : path)
}

/// The account of `harness` whose config folder is `configDir` (`~` expanded, trailing slash ignored), so with the same login: its display name,
/// else its key. An account with no folder has the tool's own (`~/.claude`, `~/.codex`). Nil when none is or the folder is empty. `except` is the
/// account being edited. Not a problem: two accounts may share a login for another model or other arguments.
public func accountSharingFolder(configDir: String, harness: String, except name: String? = nil, among accounts: [HostProviders.Account]) -> String? {
    func resolved(_ path: String) -> String { URL(fileURLWithPath: (normalizedConfigDir(path) as NSString).expandingTildeInPath).standardizedFileURL.path }
    guard configDir.trimmingCharacters(in: .whitespaces).isEmpty == false else { return nil }
    let wanted = resolved(configDir)
    let toolFolder = ["claude": "~/.claude", "codex": "~/.codex"][harness]
    let found = accounts.sorted { $0.name < $1.name }.first { other in
        guard other.name != name, other.harness == harness else { return false }
        let own = other.configDir.flatMap { $0.isEmpty ? nil : $0 }
        guard let folder = own ?? toolFolder else { return false }
        return resolved(folder) == wanted
    }
    return found.map { $0.displayName ?? $0.name }
}

/// A name the engine accepts: `optionNamePattern`, `^[a-z][a-z0-9-]{0,39}$`.
public func nameProblem(_ name: String, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    let scalars = Array(name.unicodeScalars)
    let valid = (1...40).contains(scalars.count)
        && ("a"..."z").contains(scalars[0])
        && scalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    return valid ? nil : Copy.providersNameProblem(bundle: bundle, locale: locale)
}

private let refusedFlags = [
    "claude": ["-p", "--model", "--permission-mode", "--output-format", "--resume", "--name", "--add-dir", "--settings", "--autocompact"],
    "codex": ["--model", "--json", "--dangerously-bypass-approvals-and-sandbox", "--sandbox"],
]
private let refusedCodexKeys = ["model_provider", "carrier_marker", "model_auto_compact_token_limit"]

/// What an argument repeats of what Carrier sets (`src/config/launch-args.ts`): the flag, or the Codex config key; nil when none does.
private func refusedLaunchArg(harness: String, _ args: [String], bundle: Bundle?, locale: Locale) -> String? {
    for (index, token) in args.enumerated() {
        if token.hasPrefix("-") {
            let flag = String(token.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)[0])
            if refusedFlags[harness]?.contains(flag) == true { return flag }
        }
        guard harness == "codex" else { continue }
        var pair: String?
        if token == "-c" || token == "--config" {
            pair = index + 1 < args.count ? args[index + 1] : nil
        } else if token.hasPrefix("--config=") {
            pair = String(token.dropFirst("--config=".count))
        } else if token.hasPrefix("-c"), token.count > 2, token.dropFirst(2).first != "-" {
            pair = String(token.dropFirst(2))
        }
        if let key = pair?.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first.map({ $0.trimmingCharacters(in: .whitespaces) }), refusedCodexKeys.contains(key) {
            return Copy.providersConfigKey(key: key, bundle: bundle, locale: locale)
        }
    }
    return nil
}

/// What is wrong with the draft for an account of `harness`, by the key of the field, in words that name it. Empty when the engine would take it.
public func draftProblems(_ draft: AccountDraft, harness: String, bundle: Bundle? = nil, locale: Locale = .current) -> [String: String] {
    var problems: [String: String] = [:]
    let name = draft.displayName.trimmingCharacters(in: .whitespaces)
    if name.count > 60 || name.contains(where: \.isNewline) {
        problems["displayName"] = Copy.providersProblemDisplayName(bundle: bundle, locale: locale)
    }
    let label = draft.label.trimmingCharacters(in: .whitespaces)
    if label.count > ProviderIdentity.labelLimit || label.contains(where: \.isNewline) {
        problems["label"] = Copy.providersProblemLabel(limit: ProviderIdentity.labelLimit, bundle: bundle, locale: locale)
    }
    if draft.command.isEmpty == false, isAbsolute(draft.command) == false {
        problems["command"] = Copy.providersProblemCommand(bundle: bundle, locale: locale)
    }
    if draft.configDir.isEmpty == false {
        if takesConfigFolder(harness) == false {
            problems["configDir"] = Copy.providersProblemNoConfigDir(bundle: bundle, locale: locale)
        } else if draft.configDir.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            problems["configDir"] = Copy.providersProblemConfigDirCharacter(bundle: bundle, locale: locale)
        }
    }
    if draft.autoCompact.isEmpty == false {
        switch harness {
        case "claude":
            if draft.autoCompact != "auto", (Int(draft.autoCompact).map { (100_000...1_000_000).contains($0) } ?? false) == false {
                problems["autoCompact"] = Copy.providersProblemCompactClaude(bundle: bundle, locale: locale)
            }
        case "codex":
            if (Int(draft.autoCompact).map { $0 > 0 } ?? false) == false {
                problems["autoCompact"] = Copy.providersProblemCompactCodex(bundle: bundle, locale: locale)
            }
        default:
            problems["autoCompact"] = Copy.providersProblemCompactAgy(bundle: bundle, locale: locale)
        }
    }
    if let refused = refusedLaunchArg(harness: harness, draft.arguments, bundle: bundle, locale: locale) {
        problems["launchArgs"] = Copy.providersProblemLaunchArgs(refused: refused, bundle: bundle, locale: locale)
    }
    if draft.idle != .useDefault, harness != "claude" {
        problems["idleCompaction"] = Copy.providersProblemIdle(bundle: bundle, locale: locale)
    }
    return problems
}
