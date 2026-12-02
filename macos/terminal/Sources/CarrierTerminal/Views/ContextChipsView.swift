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
            HStack(spacing: 6) {
                ForEach(configuration.input.chips, id: \.self) { chip in
                    if let content = content(of: chip, now: timeline.date) {
                        ChipBox(content: content, configuration: configuration)
                    }
                }
            }
        }
    }

    /// What a chip shows, or nil to leave it out. The one place a chip's text, icon and colour are decided.
    func content(of chip: ContextChip, now: Date) -> ChipContent? {
        let palette = session.configuration.appearance.theme.palette
        switch chip {
        case .nodeVersion:
            return session.context.nodeVersion.map { ChipContent(text: $0, symbol: "hexagon", color: palette[2], help: "Node.js") }
        case .directory:
            return session.workingDirectory.map {
                ChipContent(text: abbreviatedPath($0), symbol: "folder", color: palette[6], help: $0)
            }
        case .gitBranch:
            return session.context.git.map {
                ChipContent(text: $0.branch, symbol: "arrow.triangle.branch", color: palette[2],
                            help: $0.isDetached ? "Detached at \($0.branch)" : "Branch \($0.branch)")
            }
        case .gitChanges:
            return session.context.git.map {
                // Quiet when clean, yellow when something changed.
                ChipContent(text: "± \($0.changes)", symbol: nil,
                            color: $0.changes == 0 ? session.configuration.appearance.theme.foreground : palette[3],
                            dimmed: $0.changes == 0, help: "\($0.changes) changed or untracked files")
            }
        case .time:
            return ChipContent(text: now.formatted(date: .omitted, time: .shortened).lowercased(), symbol: nil,
                               color: palette[1], help: now.formatted(date: .complete, time: .shortened))
        }
    }
}

/// A chip's text, icon (an SF Symbol) and colour.
struct ChipContent {
    var text: String
    var symbol: String?
    var color: RGB
    var dimmed = false
    var help: String
}

/// One chip: a small rounded box, a hairline border, the terminal's font.
struct ChipBox: View {
    let content: ChipContent
    let configuration: TerminalConfiguration

    var body: some View {
        let theme = configuration.appearance.theme
        let ink = Color(rgb: content.color).opacity(content.dimmed ? 0.55 : 1)
        HStack(spacing: 4) {
            if let symbol = content.symbol { Image(systemName: symbol).imageScale(.small) }
            Text(content.text).lineLimit(1).truncationMode(.head)
        }
        .font(Font(configuration.appearance.resolvedFont(size: max(configuration.appearance.fontSize - 2, 9))).weight(.semibold))
        .foregroundStyle(ink)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        // A wash of the foreground, not a solid mix: over a translucent pane it stays as see-through as the pane.
        .background(Color(rgb: theme.foreground).opacity(0.04), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(rgb: theme.foreground).opacity(0.12)))
        .help(content.help)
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
