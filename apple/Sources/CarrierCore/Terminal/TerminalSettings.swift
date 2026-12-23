import Foundation

public extension RGBA {
    /// Lowercase `#rrggbb` hex string for a colour in a configuration.
    var hexString: String {
        func byte(_ value: Double) -> Int {
            Int((min(max(value, 0), 1) * 255).rounded())
        }
        return String(format: "#%02x%02x%02x", byte(red), byte(green), byte(blue))
    }

    /// WCAG 2.1 relative luminance assuming sRGB components in `[0, 1]`.
    var relativeLuminance: Double {
        func linear(_ component: Double) -> Double {
            let clamped = min(max(component, 0), 1)
            return clamped <= 0.03928 ? clamped / 12.92 : pow((clamped + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG 2.1 contrast ratio in `[1, 21]`.
    func contrastRatio(with other: RGBA) -> Double {
        let l1 = relativeLuminance
        let l2 = other.relativeLuminance
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    func blended(toward target: RGBA, fraction: Double) -> RGBA {
        let t = min(max(fraction, 0), 1)
        return RGBA(
            red: red + (target.red - red) * t,
            green: green + (target.green - green) * t,
            blue: blue + (target.blue - blue) * t,
            alpha: alpha + (target.alpha - alpha) * t
        )
    }
}

/// How a terminal pane works: Carrier's own (a block per command and a command line of its own) or a classic grid with the shell's prompt.
public enum TerminalStyleChoice: String, CaseIterable, Codable, Sendable {
    case carrier
    case classic

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.terminalStyle(style: self == .carrier ? .carrier : .other, bundle: bundle, locale: locale)
    }
}

/// Shape of the terminal's cursor.
public enum TerminalCursorStyleChoice: String, CaseIterable, Codable, Sendable {
    case block
    case bar
    case underline

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .block: Copy.terminalCursorStyle(style: .block, bundle: bundle, locale: locale)
        case .bar: Copy.terminalCursorStyle(style: .bar, bundle: bundle, locale: locale)
        case .underline: Copy.terminalCursorStyle(style: .other, bundle: bundle, locale: locale)
        }
    }
}

/// How the standalone terminals are listed in the sidebar and on the Terminal home: a tile with two lines, or one line.
public enum TerminalListSize: String, CaseIterable, Codable, Sendable {
    case large
    case small

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.terminalListSize(size: self == .large ? .large : .other, bundle: bundle, locale: locale)
    }
}

/// How a terminal group is coloured in the sidebar and on the Terminal home: its title row only, or the title and every terminal under it.
public enum TerminalGroupStyle: String, CaseIterable, Codable, Sendable {
    case header
    case box

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.terminalGroupStyle(style: self == .header ? .header : .other, bundle: bundle, locale: locale)
    }
}

/// How macOS Option keys map to Alt/Meta inside the terminal.
public enum TerminalOptionAsAlt: String, CaseIterable, Codable, Sendable {
    case off = "false"
    case left = "left"
    case right = "right"
    case both = "true"

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .off: Copy.terminalOptionAsAlt(which: .off, bundle: bundle, locale: locale)
        case .left: Copy.terminalOptionAsAlt(which: .left, bundle: bundle, locale: locale)
        case .right: Copy.terminalOptionAsAlt(which: .right, bundle: bundle, locale: locale)
        case .both: Copy.terminalOptionAsAlt(which: .other, bundle: bundle, locale: locale)
        }
    }
}

/// Scrollback history limit given to the terminal (in bytes).
public enum TerminalScrollbackLimit: Int, CaseIterable, Codable, Sendable {
    case mb1 = 1_000_000
    case mb10 = 10_000_000
    case mb50 = 50_000_000
    case mb100 = 100_000_000

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        Copy.terminalMegabytes(size: rawValue / 1_000_000, bundle: bundle, locale: locale)
    }
}

/// Terminal-specific preferences stored alongside Carrier appearance settings for Settings -> Terminal controls.
public struct TerminalSettings: Equatable, Codable, Sendable {
    public static let fontSizeRange: ClosedRange<Double> = 9...24
    public static let paddingRange: ClosedRange<Double> = 0...32
    public static let minimumContrastRange: ClosedRange<Double> = 1...21
    /// Seconds the cursor stays on, then off: the package's `Appearance.cursorBlinkIntervalRange` (`TerminalBehaviorMappingTests` compares them).
    public static let cursorBlinkIntervalRange: ClosedRange<Double> = 0.2...2
    /// The pane's own background: the package's `Appearance.opacityRange` (`TerminalBehaviorMappingTests` compares them).
    public static let opacityRange: ClosedRange<Double> = 0...1

    public static let defaultStyle: TerminalStyleChoice = .carrier
    public static let defaultCursorStyle: TerminalCursorStyleChoice = .block
    public static let defaultCursorBlink = true
    public static let defaultCursorBlinkInterval = 0.6
    public static let defaultPaddingX: Double = 10
    public static let defaultPaddingY: Double = 8
    public static let defaultMinimumContrast: Double = 3.0
    public static let defaultConfirmCloseRunningProcess = true
    public static let defaultFontThicken = false
    public static let defaultDimInactivePanes = false
    public static let defaultFocusFollowsMouse = false
    public static let defaultOptionAsAlt: TerminalOptionAsAlt = .off
    public static let defaultCopyOnSelect = false
    public static let defaultScrollbackLimit: TerminalScrollbackLimit = .mb10

    /// Explicit theme override; `nil` follows Carrier's global app theme.
    public var themeOverride: Theme?
    /// Explicit font family override; `nil` follows Carrier's monospace font setting.
    public var fontFamilyOverride: String?
    /// Explicit font size override in points; `nil` follows Carrier's monospace size setting.
    public var fontSizeOverride: Double?
    /// Explicit ligature override; `nil` follows Carrier's monospace ligatures setting.
    public var fontLigaturesOverride: Bool?
    public var fontThicken: Bool
    /// Bold text in the palette's first eight colours is drawn in the bright one.
    public var boldAsBright: Bool
    public var style: TerminalStyleChoice
    /// The program new panes run as their shell, an absolute path; `nil` is the person's login shell.
    public var shellPath: String?
    /// The folder, variables and shell integration of a new terminal.
    public var shell: TerminalShellSettings
    /// How opaque the pane's own background is; `nil` follows Translucent windows (0 with it, 1 without), a number is used as it is.
    public var opacity: Double?
    public var cursorStyle: TerminalCursorStyleChoice
    public var cursorBlink: Bool
    public var cursorBlinkInterval: Double
    /// The fonts tried, in order, for a character the font lacks; an empty list is allowed and is not the default list.
    public var fallbackFonts: [String]
    public var paddingX: Double
    public var paddingY: Double
    public var minimumContrast: Double
    public var dimInactivePanes: Bool
    public var focusFollowsMouse: Bool
    public var optionAsAlt: TerminalOptionAsAlt
    public var copyOnSelect: Bool
    public var scrollbackLimit: TerminalScrollbackLimit
    public var confirmCloseRunningProcess: Bool
    public var colors: TerminalColorsSettings
    public var blocks: TerminalBlocksSettings
    public var input: TerminalInputSettings
    public var behavior: TerminalBehaviorSettings
    /// The numbers that tune how a pane looks; each is a slider row.
    public var look: TerminalLookSettings

    public init(
        themeOverride: Theme? = nil,
        fontFamilyOverride: String? = nil,
        fontSizeOverride: Double? = nil,
        fontLigaturesOverride: Bool? = nil,
        fontThicken: Bool = Self.defaultFontThicken,
        boldAsBright: Bool = false,
        style: TerminalStyleChoice = Self.defaultStyle,
        shellPath: String? = nil,
        shell: TerminalShellSettings = TerminalShellSettings(),
        opacity: Double? = nil,
        cursorStyle: TerminalCursorStyleChoice = Self.defaultCursorStyle,
        cursorBlink: Bool = Self.defaultCursorBlink,
        cursorBlinkInterval: Double = Self.defaultCursorBlinkInterval,
        fallbackFonts: [String] = TerminalFallbackFonts.defaults,
        paddingX: Double = Self.defaultPaddingX,
        paddingY: Double = Self.defaultPaddingY,
        minimumContrast: Double = Self.defaultMinimumContrast,
        dimInactivePanes: Bool = Self.defaultDimInactivePanes,
        focusFollowsMouse: Bool = Self.defaultFocusFollowsMouse,
        optionAsAlt: TerminalOptionAsAlt = Self.defaultOptionAsAlt,
        copyOnSelect: Bool = Self.defaultCopyOnSelect,
        scrollbackLimit: TerminalScrollbackLimit = Self.defaultScrollbackLimit,
        confirmCloseRunningProcess: Bool = Self.defaultConfirmCloseRunningProcess,
        colors: TerminalColorsSettings = TerminalColorsSettings(),
        blocks: TerminalBlocksSettings = TerminalBlocksSettings(),
        input: TerminalInputSettings = TerminalInputSettings(),
        behavior: TerminalBehaviorSettings = TerminalBehaviorSettings(),
        look: TerminalLookSettings = TerminalLookSettings()
    ) {
        self.themeOverride = themeOverride
        self.fontFamilyOverride = Self.cleanFontFamily(fontFamilyOverride)
        self.fontSizeOverride = fontSizeOverride.map(Self.clampFontSize)
        self.fontLigaturesOverride = fontLigaturesOverride
        self.fontThicken = fontThicken
        self.boldAsBright = boldAsBright
        self.style = style
        self.shellPath = shellPath
        self.shell = shell
        self.opacity = opacity.map(Self.clampOpacity)
        self.cursorStyle = cursorStyle
        self.cursorBlink = cursorBlink
        self.cursorBlinkInterval = Self.clampCursorBlinkInterval(cursorBlinkInterval)
        self.fallbackFonts = OrderedSubset.cleaned(fallbackFonts)
        self.paddingX = Self.clampPadding(paddingX)
        self.paddingY = Self.clampPadding(paddingY)
        self.minimumContrast = Self.clampMinimumContrast(minimumContrast)
        self.dimInactivePanes = dimInactivePanes
        self.focusFollowsMouse = focusFollowsMouse
        self.optionAsAlt = optionAsAlt
        self.copyOnSelect = copyOnSelect
        self.scrollbackLimit = scrollbackLimit
        self.confirmCloseRunningProcess = confirmCloseRunningProcess
        self.colors = colors
        self.blocks = blocks
        self.input = input
        self.behavior = behavior
        self.look = look.clamped
    }

    public static func cleanFontFamily(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), trimmed.isEmpty == false else {
            return nil
        }
        guard trimmed != MonospaceSettings.systemFamily,
              trimmed.unicodeScalars.contains(where: { CharacterSet.newlines.contains($0) || CharacterSet.controlCharacters.contains($0) }) == false
        else {
            return nil
        }
        return trimmed
    }

    public static func clampFontSize(_ value: Double) -> Double {
        guard value.isFinite else { return Double(MonospaceSettings.defaultSize) }
        return min(max(value, fontSizeRange.lowerBound), fontSizeRange.upperBound)
    }

    /// Inside the package's range, and its lower bound for a number that is not finite, as the package does.
    public static func clampCursorBlinkInterval(_ value: Double) -> Double {
        value.isFinite ? min(max(value, cursorBlinkIntervalRange.lowerBound), cursorBlinkIntervalRange.upperBound) : cursorBlinkIntervalRange.lowerBound
    }

    public static func clampOpacity(_ value: Double) -> Double { TerminalBlocksSettings.clamp(value, opacityRange) }

    public static func clampPadding(_ value: Double) -> Double {
        guard value.isFinite else { return defaultPaddingX }
        return min(max(value, paddingRange.lowerBound), paddingRange.upperBound)
    }

    public static func clampMinimumContrast(_ value: Double) -> Double {
        guard value.isFinite else { return defaultMinimumContrast }
        return min(max(value, minimumContrastRange.lowerBound), minimumContrastRange.upperBound)
    }

    public func effectiveTheme(appTheme: Theme) -> Theme {
        themeOverride ?? appTheme
    }

    public func effectiveFontFamily(appMonospace: MonospaceSettings) -> String? {
        Self.cleanFontFamily(fontFamilyOverride ?? appMonospace.family)
    }

    public func effectiveFontSize(appMonospace: MonospaceSettings) -> Double {
        Self.clampFontSize(fontSizeOverride ?? Double(appMonospace.size))
    }

    public func effectiveLigatures(appMonospace: MonospaceSettings) -> Bool {
        fontLigaturesOverride ?? appMonospace.ligatures
    }

    /// Installed font families plus any saved custom override so Settings never drops or hides an existing choice.
    public static func availableFontFamilies(installed: [String], currentOverride: String?) -> [String] {
        guard let current = cleanFontFamily(currentOverride),
              installed.contains(current) == false
        else {
            return installed
        }
        return [current] + installed
    }

    /// Integer point sizes across `fontSizeRange`, retaining any rounded stored override within bounds.
    public static func availableFontSizes(currentOverride: Double?) -> [Int] {
        var sizes = Array(Int(fontSizeRange.lowerBound)...Int(fontSizeRange.upperBound))
        if let currentOverride, currentOverride.isFinite {
            let rounded = Int(clampFontSize(currentOverride).rounded())
            if sizes.contains(rounded) == false {
                sizes.append(rounded)
                sizes.sort()
            }
        }
        return sizes
    }

    public static func minimumContrastLabel(_ value: Double, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let clamped = clampMinimumContrast(value)
        if clamped <= minimumContrastRange.lowerBound + 0.001 {
            return Copy.terminalContrastOff(bundle: bundle, locale: locale)
        }
        return Copy.terminalContrastRatio(ratio: clamped.formatted(.number.precision(.fractionLength(1)).locale(locale)), bundle: bundle, locale: locale)
    }
}
