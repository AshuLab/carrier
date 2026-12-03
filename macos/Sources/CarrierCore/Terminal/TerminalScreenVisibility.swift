import Foundation

/// Why Blocks and Command line are hidden: they exist only in the Carrier style, and only where the shell has Carrier's hooks (Shell integration on).
public enum TerminalHiddenCause: Equatable, Sendable {
    case classic, noIntegration

    /// What the home's card and the screen say, in place of what is hidden.
    public func notice(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .classic: Copy.terminalOnlyCarrierStyle(bundle: bundle, locale: locale)
        case .noIntegration: Copy.terminalNeedsShellIntegration(bundle: bundle, locale: locale)
        }
    }

    /// The button beside the notice: it sets the setting that is the cause (`fix`).
    public func button(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .classic: Copy.terminalSwitchToCarrierStyle(bundle: bundle, locale: locale)
        case .noIntegration: Copy.terminalTurnOnShellIntegration(bundle: bundle, locale: locale)
        }
    }

    /// What the button does: the style becomes Carrier's, or shell integration is turned on.
    public func fix(in preferences: AppPreferences = AppPreferences()) {
        switch self {
        case .classic: preferences.store(.carrier, for: Preference.terminalStyle)
        case .noIntegration: preferences.store(true, for: Preference.terminalShellIntegration)
        }
    }
}

/// The causes that hide the screens that need Carrier's own terminal: none (everything shows), Classic, no shell integration, or both. Nothing hidden is lost: the values stay
/// and the screens come back with the setting.
public func terminalHiddenCauses(style: TerminalStyleChoice, integration: Bool) -> [TerminalHiddenCause] {
    (style == .classic ? [.classic] : []) + (integration ? [] : [.noIntegration])
}

/// Whether a subsection shows while `causes` hide what they hide: every one of a screen that cannot be hidden, and the find bar's, which ⌘F keeps in both styles.
public func terminalSubsectionIsVisible(_ subsection: TerminalSubsection, hidden causes: [TerminalHiddenCause]) -> Bool {
    causes.isEmpty || subsection.screen.canBeHidden == false || subsection == .find
}

/// Whether a row shows: when its subsection does.
public func terminalRowIsVisible(_ row: TerminalSettingsRow, hidden causes: [TerminalHiddenCause]) -> Bool {
    terminalSubsectionIsVisible(row.subsection, hidden: causes)
}

/// Whether a screen is hidden: its card and its screen say why instead of showing it, though the subsections `terminalSubsectionIsVisible` keeps stay (Command line keeps the find bar's).
public func terminalScreenIsHidden(_ screen: TerminalScreen, hidden causes: [TerminalHiddenCause]) -> Bool {
    causes.isEmpty == false && screen.canBeHidden
}

/// Whether the settings search lists a result: not the rows and subsections of a hidden screen (the find bar's are); a screen's own entry always, whose page says why it is hidden.
public func terminalResultIsListed(_ entry: SettingsEntry, hidden causes: [TerminalHiddenCause]) -> Bool {
    guard entry.page == .terminal, let subsection = TerminalSubsection(rawValue: entry.groupID) else { return true }
    return terminalSubsectionIsVisible(subsection, hidden: causes)
}
