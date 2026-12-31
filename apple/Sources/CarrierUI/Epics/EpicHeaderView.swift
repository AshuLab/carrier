import CarrierCore
import SwiftUI

/// The title block: the state's glyph centred beside the title, and under it a pill with the state in words, the repository,
/// the issue and the pull request as chips, the only links to them, and the labels.
public struct EpicHeaderView: View {
    let header: EpicHeader
    /// GitHub's mark on the repository's chip.
    let mark: Image?
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(header: EpicHeader, mark: Image? = nil) { (self.header, self.mark) = (header, mark) }

    public var body: some View {
        HStack(alignment: .top, spacing: TimelineNode.gap) {
            HeaderGlyph(state: header.state, attention: header.attention)
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                Text(header.title).font(.title2.weight(.bold)).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                FlowLayout(spacing: Tokens.Space.s8) {
                    StatePill(state: header.state, attention: header.attention, text: header.status, help: header.reason)
                    if let url = URL(string: "https://github.com/\(header.repo)") {
                        Button { openURL(url) } label: { Chip(text: header.repo, mark: mark, opens: true) }
                            .buttonStyle(.plain).help(Copy.epicsOpenRepository())
                    }
                    if let url = browserURL(header.issueURL) {
                        Button { openURL(url) } label: { Chip(text: "#\(header.issue)", mark: nil, opens: true) }
                            .buttonStyle(.plain).help(Copy.epicsOpenIssueHelp())
                    }
                    if let label = header.prLabel, let url = header.prURL.flatMap(browserURL) {
                        Button { openURL(url) } label: { Chip(text: label, mark: nil, opens: true) }
                            .buttonStyle(.plain).help(Copy.epicsOpenPullRequestHelp())
                    }
                    if header.single { Badge(Copy.sidebarSingleIssue()) }
                    ForEach(header.labels, id: \.self) { label in
                        Badge(label)
                    }
                }
            }
        }
    }
}

/// The state's glyph at header size: a ring that turns, a disc with a mark or a hollow circle, as wide as the timeline's marks.
private struct HeaderGlyph: View {
    let state: EpicMenuState
    var attention: Attention?

    var body: some View {
        Group {
            switch state {
            case .running: SpinningRing(diameter: TimelineNode.side, lineWidth: 2.5)
            case .needsYou: disc(attention == .error ? .red : .attention, "!", state.shape(attention: attention))
            case .ready: disc(.green, "✓", .ready)
            case .done: disc(.green, "✓", nil)
            case .cancelled: disc(.gray, "✕", nil)
            case .waiting: Circle().strokeBorder(Color.gray, lineWidth: 2)
            }
        }
        .frame(width: TimelineNode.side, height: TimelineNode.side)
        .accessibilityHidden(true)
    }

    private func disc(_ color: Color, _ mark: String, _ shape: StateShape?) -> some View {
        Disc(color: color, mark: mark, shape: shape, size: TimelineNode.side)
    }
}

private struct StatePill: View {
    let state: EpicMenuState
    var attention: Attention?
    let text: String
    var help: String?
    @AppStorage(Preference.appearanceStatesByShape) private var byShape

    var body: some View {
        let tone: BadgeTone = switch state {
        case .running: .info
        case .needsYou: attention == .error ? .danger : .warning
        case .ready, .done: .success
        case .waiting, .cancelled: .neutral
        }
        let shape = byShape ? state.shape(attention: attention) : nil
        Badge(text, tone: tone, icon: shape.map(stateSymbol), dot: shape == nil).help(help ?? text)
    }
}

/// A pill of the header; one that opens GitHub ends in the arrow of an external link, and the repository's starts with its mark.
private struct Chip: View {
    let text: String
    let mark: Image?
    let opens: Bool

    var body: some View {
        Badge {
            HStack(spacing: Tokens.Space.s5) {
                if let mark { mark.renderingMode(.template).resizable().scaledToFit().frame(width: 13, height: 13) }
                Text(text).lineLimit(1)
                if opens { Glyph(.arrowUpRight, size: 9).opacity(0.8) }
            }
        }
    }
}
