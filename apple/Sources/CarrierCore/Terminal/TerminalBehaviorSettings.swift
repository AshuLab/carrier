import Foundation

/// What a program's bell does in a pane. The names are the terminal package's `BellStyle` (`TerminalBehaviorMappingTests` compares them), which `CarrierCore` cannot import.
public enum TerminalBell: String, CaseIterable, Codable, Sendable {
    case sound, visual, both, off

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .sound: Copy.terminalBell(which: .sound, bundle: bundle, locale: locale)
        case .visual: Copy.terminalBell(which: .visual, bundle: bundle, locale: locale)
        case .both: Copy.terminalBell(which: .both, bundle: bundle, locale: locale)
        case .off: Copy.terminalBell(which: .other, bundle: bundle, locale: locale)
        }
    }
}

/// Whether a program may put text on the clipboard. The names are the package's `ClipboardWrite`.
public enum TerminalClipboardWrite: String, CaseIterable, Codable, Sendable {
    case allow, ask, deny

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .allow: Copy.terminalClipboardWrite(which: .allow, bundle: bundle, locale: locale)
        case .ask: Copy.terminalClipboardWrite(which: .ask, bundle: bundle, locale: locale)
        case .deny: Copy.terminalClipboardWrite(which: .other, bundle: bundle, locale: locale)
        }
    }
}

/// When macOS keeps other apps from reading the keys typed in a pane. The names are the package's `SecureKeyboardEntry`.
public enum TerminalSecureKeyboardEntry: String, CaseIterable, Codable, Sendable {
    case off, passwords, always

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .off: Copy.terminalSecureKeyboardEntry(which: .off, bundle: bundle, locale: locale)
        case .passwords: Copy.terminalSecureKeyboardEntry(which: .passwords, bundle: bundle, locale: locale)
        case .always: Copy.terminalSecureKeyboardEntry(which: .other, bundle: bundle, locale: locale)
        }
    }
}

/// The bell and the safety rows of Settings › Terminal, as the preferences keep them.
/// The defaults are the terminal package's (`TerminalConfiguration.Behavior`): `TerminalDefaultsTests` and `TerminalBehaviorMappingTests` compare them.
public struct TerminalBehaviorSettings: Equatable, Codable, Sendable {
    public var bell: TerminalBell
    public var confirmUnsafePaste: Bool
    public var clipboardWrite: TerminalClipboardWrite
    public var secureKeyboardEntry: TerminalSecureKeyboardEntry
    /// Whether a program that asks for the mouse gets it; off, the mouse always selects and scrolls the terminal.
    public var programsUseMouse: Bool
    /// The Unicode scalars that end a word on a double click, as `TerminalWordSeparators.normalized` keeps them.
    public var wordSeparators: String

    public init(
        bell: TerminalBell = .sound,
        confirmUnsafePaste: Bool = true,
        clipboardWrite: TerminalClipboardWrite = .allow,
        secureKeyboardEntry: TerminalSecureKeyboardEntry = .passwords,
        programsUseMouse: Bool = true,
        wordSeparators: String = TerminalWordSeparators.defaultText
    ) {
        self.bell = bell
        self.confirmUnsafePaste = confirmUnsafePaste
        self.clipboardWrite = clipboardWrite
        self.secureKeyboardEntry = secureKeyboardEntry
        self.programsUseMouse = programsUseMouse
        self.wordSeparators = TerminalWordSeparators.normalized(wordSeparators)
    }
}
