import SwiftUI

/// The default look of the context chips, as in Warp: small rounded boxes in the terminal's font, each with its icon
/// and a colour from the theme. A host can use it as is, or draw its own from `session.context`.
/// Order and visibility come from `configuration.input.chips`; a chip with nothing to show is left out.
public struct ContextChipsView: View {
    public let session: TerminalSession

    public init(session: TerminalSession) { self.session = session }

    public var body: some View {
        let configuration = session.configuration
        // The clock chip redraws on the minute; nothing else here needs a timer.
        TimelineView(.everyMinute) { timeline in
            ChipRow(contents: configuration.input.chips.compactMap { content(of: $0, now: timeline.date) }, configuration: configuration)
        }
    }

    /// What a chip shows, or nil to leave it out. The one place a chip's text, icon and colour are decided.
    func content(of chip: ContextChip, now: Date) -> ChipContent? {
        ChipContent.make(chip, configuration: session.configuration, context: session.context, directory: session.workingDirectory, now: now)
    }
}

/// A chip's text, icon (an SF Symbol) and colour.
struct ChipContent {
    var text: String
    var symbol: String?
    var color: RGB
    var dimmed = false
    var help: String

    /// What `chip` shows for a folder and a context, or nil when there is nothing to show (no node, no git repository, no folder): the chips over the command line
    /// and a preview's both come from here.
    static func make(_ chip: ContextChip, configuration: TerminalConfiguration, context: PromptContext, directory: String?, now: Date) -> ChipContent? {
        let theme = configuration.appearance.theme
        let palette = theme.palette
        switch chip {
        case .nodeVersion:
            return context.nodeVersion.map { ChipContent(text: $0, symbol: "hexagon", color: palette[2], help: "Node.js") }
        case .directory:
            return directory.map { ChipContent(text: abbreviatedPath($0), symbol: "folder", color: palette[6], help: $0) }
        case .gitBranch:
            return context.git.map {
                ChipContent(text: $0.branch, symbol: "arrow.triangle.branch", color: palette[2],
                            help: $0.isDetached ? "Detached at \($0.branch)" : "Branch \($0.branch)")
            }
        case .gitChanges:
            return context.git.map {
                // Quiet when clean, yellow when something changed.
                ChipContent(text: "± \($0.changes)", symbol: nil, color: $0.changes == 0 ? theme.foreground : palette[3],
                            dimmed: $0.changes == 0, help: "\($0.changes) changed or untracked files")
            }
        case .time:
            return ChipContent(text: now.formatted(date: .omitted, time: .shortened).lowercased(), symbol: nil,
                               color: palette[1], help: now.formatted(date: .complete, time: .shortened))
        }
    }
}

/// The chips in a row, `chipGap` apart.
struct ChipRow: View {
    let contents: [ChipContent]
    let configuration: TerminalConfiguration

    var body: some View {
        HStack(spacing: configuration.input.chipGap) {
            ForEach(Array(contents.enumerated()), id: \.offset) { ChipBox(content: $0.element, configuration: configuration) }
        }
    }
}

/// One chip: a small rounded box, a hairline border, the terminal's font.
/// Every number is a setting in `configuration.input` (`chip…`).
struct ChipBox: View {
    let content: ChipContent
    let configuration: TerminalConfiguration

    var body: some View {
        let theme = configuration.appearance.theme
        let input = configuration.input
        let ink = Color(rgb: content.color).opacity(content.dimmed ? input.chipDimmedOpacity : 1)
        let shape = RoundedRectangle(cornerRadius: input.chipCornerRadius)
        HStack(spacing: input.chipIconGap) {
            if let symbol = content.symbol { Image(systemName: symbol).imageScale(.small) }
            Text(content.text).lineLimit(1).truncationMode(.head)
        }
        .font(Font(Self.font(configuration)))
        .foregroundStyle(ink)
        .padding(.horizontal, input.chipPaddingX)
        .padding(.vertical, input.chipPaddingY)
        // A wash of the foreground, not a solid mix: over a translucent pane it stays as see-through as the pane.
        .background(Color(rgb: theme.foreground).opacity(input.chipBackgroundOpacity), in: shape)
        .overlay(shape.strokeBorder(Color(rgb: theme.foreground).opacity(input.chipBorderOpacity)))
        .help(content.help)
    }

    /// The chip's text: the terminal's font `chipFontStep` points smaller (never under the least size), in the weight `chipWeight` says.
    /// The weight is asked of the font itself: SwiftUI's `.weight` leaves a font made from an `NSFont` as it is, so it would change nothing.
    static func font(_ configuration: TerminalConfiguration) -> NSFont {
        let look = configuration.appearance
        return look.resolvedFont(size: TerminalConfiguration.Input.smallerSize(look.fontSize, step: configuration.input.chipFontStep), weight: configuration.input.chipWeight)
    }
}

/// `~` for the home folder, and only for it: `/Users/ana2` stays as it is.
public func abbreviatedPath(_ path: String) -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    if path == home { return "~" }
    return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
}

extension Color {
    /// A theme colour in SwiftUI.
    public init(rgb: RGB) { self.init(.sRGB, red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255) }
}
