import Foundation

/// How a terminal pane draws its blocks (Settings › Terminal › Blocks), as the preferences keep them.
/// The ranges and defaults are the terminal package's (`TerminalConfiguration.Blocks` and `BlockHover`), which `CarrierCore` cannot import:
/// `TerminalDefaultsTests` and `TerminalBlocksMappingTests` compare each with the package's, so they cannot drift apart.
/// A colour that is `nil` follows the theme, and reaches the terminal as `nil`.
public struct TerminalBlocksSettings: Equatable, Codable, Sendable {
    public static let spacingRange: ClosedRange<Double> = 0...24
    public static let statusBarWidthRange: ClosedRange<Double> = 1...6
    public static let opacityRange: ClosedRange<Double> = 0...1
    public static let hoverMarginRange: ClosedRange<Double> = 0...16
    public static let hoverCornerRadiusRange: ClosedRange<Double> = 0...16

    public static let defaultSpacing: Double = 8
    public static let defaultDividerOpacity: Double = 0.12
    public static let defaultStatusBarWidth: Double = 3
    public static let defaultHoverCornerRadius: Double = 6

    public var spacing: Double
    public var showDividers: Bool
    public var dividerOpacity: Double
    public var statusBarSucceeded: Bool
    public var statusBarFailed: Bool
    public var statusBarRunning: Bool
    public var statusBarWidth: Double
    /// The bar's colours; `nil` follows the theme's green, red and yellow.
    public var succeededColor: RGBA?
    public var failedColor: RGBA?
    public var runningColor: RGBA?
    /// The fill of the block under the pointer; `nil` follows the theme.
    public var hoverColor: RGBA?
    public var hoverBorder: Bool
    public var hoverMargin: Double
    public var hoverCornerRadius: Double
    public var tintFailures: Bool
    public var showDuration: Bool
    public var pinCommand: Bool
    /// The bar over a block's header line and over the pinned command (Copy Output, Run Again, More).
    public var showBar: Bool
    /// What a block offers in its bar and its menu; the order is the package's.
    public var copyCommand: Bool
    public var copyOutput: Bool
    public var selectOutput: Bool
    public var runAgain: Bool

    public init(
        spacing: Double = defaultSpacing,
        showDividers: Bool = true,
        dividerOpacity: Double = defaultDividerOpacity,
        statusBarSucceeded: Bool = false,
        statusBarFailed: Bool = true,
        statusBarRunning: Bool = true,
        statusBarWidth: Double = defaultStatusBarWidth,
        succeededColor: RGBA? = nil,
        failedColor: RGBA? = nil,
        runningColor: RGBA? = nil,
        hoverColor: RGBA? = nil,
        hoverBorder: Bool = false,
        hoverMargin: Double = 0,
        hoverCornerRadius: Double = defaultHoverCornerRadius,
        tintFailures: Bool = true,
        showDuration: Bool = true,
        pinCommand: Bool = true,
        showBar: Bool = true,
        copyCommand: Bool = true,
        copyOutput: Bool = true,
        selectOutput: Bool = true,
        runAgain: Bool = true
    ) {
        self.spacing = Self.clampSpacing(spacing)
        self.showDividers = showDividers
        self.dividerOpacity = Self.clampDividerOpacity(dividerOpacity)
        self.statusBarSucceeded = statusBarSucceeded
        self.statusBarFailed = statusBarFailed
        self.statusBarRunning = statusBarRunning
        self.statusBarWidth = Self.clampStatusBarWidth(statusBarWidth)
        self.succeededColor = succeededColor
        self.failedColor = failedColor
        self.runningColor = runningColor
        self.hoverColor = hoverColor
        self.hoverBorder = hoverBorder
        self.hoverMargin = Self.clampHoverMargin(hoverMargin)
        self.hoverCornerRadius = Self.clampHoverCornerRadius(hoverCornerRadius)
        self.tintFailures = tintFailures
        self.showDuration = showDuration
        self.pinCommand = pinCommand
        self.showBar = showBar
        self.copyCommand = copyCommand
        self.copyOutput = copyOutput
        self.selectOutput = selectOutput
        self.runAgain = runAgain
    }

    /// `value` inside `range`; a number that is not finite is the range's lower bound, as the package does.
    public static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
    }

    public static func clampSpacing(_ value: Double) -> Double { clamp(value, spacingRange) }
    public static func clampDividerOpacity(_ value: Double) -> Double { clamp(value, opacityRange) }
    public static func clampStatusBarWidth(_ value: Double) -> Double { clamp(value, statusBarWidthRange) }
    public static func clampHoverMargin(_ value: Double) -> Double { clamp(value, hoverMarginRange) }
    public static func clampHoverCornerRadius(_ value: Double) -> Double { clamp(value, hoverCornerRadiusRange) }
}

public extension RGBA {
    /// A colour from `#rrggbb`; `nil` for anything else, so a stored value that is not a colour follows the theme.
    init?(hexString: String) {
        let digits = hexString.dropFirst()
        // `UInt32(_, radix:)` takes a sign, so the digits are checked one by one
        guard hexString.count == 7, hexString.hasPrefix("#"), digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        self.init(hex: value)
    }
}
