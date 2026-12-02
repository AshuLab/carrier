import Foundation

/// A piece of context the command line shows (Settings › Terminal › Command line). The names and the order of the cases are the terminal package's
/// `ContextChip` (`TerminalInputMappingTests` compares them), which `CarrierCore` cannot import.
public enum TerminalContextChip: String, CaseIterable, Codable, Sendable {
    case nodeVersion, directory, gitBranch, gitChanges, time

    /// Warp's set and order, which is the package's default.
    public static let defaultOrder: [TerminalContextChip] = allCases

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .nodeVersion: Copy.terminalSettingsChipNodeVersion(bundle: bundle, locale: locale)
        case .directory: Copy.terminalSettingsChipDirectory(bundle: bundle, locale: locale)
        case .gitBranch: Copy.terminalSettingsChipGitBranch(bundle: bundle, locale: locale)
        case .gitChanges: Copy.terminalSettingsChipGitChanges(bundle: bundle, locale: locale)
        case .time: Copy.terminalSettingsChipTime(bundle: bundle, locale: locale)
        }
    }

    public func detail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .nodeVersion: Copy.terminalSettingsChipNodeVersionDetail(bundle: bundle, locale: locale)
        case .directory: Copy.terminalSettingsChipDirectoryDetail(bundle: bundle, locale: locale)
        case .gitBranch: Copy.terminalSettingsChipGitBranchDetail(bundle: bundle, locale: locale)
        case .gitChanges: Copy.terminalSettingsChipGitChangesDetail(bundle: bundle, locale: locale)
        case .time: Copy.terminalSettingsChipTimeDetail(bundle: bundle, locale: locale)
        }
    }
}

/// How a pane's command line behaves (Settings › Terminal › Command line), as the preferences keep it.
/// The range and the defaults are the terminal package's (`TerminalConfiguration.Input`): `TerminalDefaultsTests` and `TerminalInputMappingTests`
/// compare them, so they cannot drift apart.
public struct TerminalInputSettings: Equatable, Codable, Sendable {
    public static let historySizeRange: ClosedRange<Int> = 0...100_000
    public static let defaultHistorySize = 10_000

    /// The chips that show, in order; an empty list shows none.
    public var chips: [TerminalContextChip]
    public var historySize: Int
    public var autosuggestions: Bool
    public var completions: Bool

    public init(
        chips: [TerminalContextChip] = TerminalContextChip.defaultOrder,
        historySize: Int = defaultHistorySize,
        autosuggestions: Bool = true,
        completions: Bool = true
    ) {
        self.chips = Self.cleaned(chips)
        self.historySize = Self.clampHistorySize(historySize)
        self.autosuggestions = autosuggestions
        self.completions = completions
    }

    public static func clampHistorySize(_ value: Int) -> Int { min(max(value, historySizeRange.lowerBound), historySizeRange.upperBound) }

    /// The chips with each one once, as the package reads a list.
    public static func cleaned(_ chips: [TerminalContextChip]) -> [TerminalContextChip] {
        var seen = Set<TerminalContextChip>()
        return chips.filter { seen.insert($0).inserted }
    }

    // MARK: The list as a preference keeps it

    /// The names, comma between: no chip at all is the empty string, which is saved (an unset preference is the default list, not an empty one).
    public static func stored(_ chips: [TerminalContextChip]) -> String { chips.map(\.rawValue).joined(separator: ",") }

    /// The list a stored text means: a name this build does not know is skipped and a repeat dropped, as the package does.
    public static func chips(from stored: String) -> [TerminalContextChip] {
        cleaned(stored.split(separator: ",").compactMap { TerminalContextChip(rawValue: String($0)) })
    }

    // MARK: The list as the page draws and edits it

    /// All five chips as the page lists them: the ones that show in their order, then the ones that do not in the package's order.
    public static func listed(_ shown: [TerminalContextChip]) -> [TerminalContextChip] {
        let shown = cleaned(shown)
        return shown + TerminalContextChip.defaultOrder.filter { shown.contains($0) == false }
    }

    /// A chip that shows goes off, one that does not goes on at the end.
    public static func toggling(_ chip: TerminalContextChip, in shown: [TerminalContextChip]) -> [TerminalContextChip] {
        let shown = cleaned(shown)
        return shown.contains(chip) ? shown.filter { $0 != chip } : shown + [chip]
    }

    /// A chip that shows, one place earlier (`-1`) or later (`1`) among the ones that show; any other chip or an end of the list changes nothing.
    public static func moving(_ chip: TerminalContextChip, by step: Int, in shown: [TerminalContextChip]) -> [TerminalContextChip] {
        var shown = cleaned(shown)
        guard let index = shown.firstIndex(of: chip), shown.indices.contains(index + step) else { return shown }
        shown.swapAt(index, index + step)
        return shown
    }
}
