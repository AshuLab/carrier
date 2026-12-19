import CarrierCore
import SwiftUI

/// The capsule at the start of a live line naming what the agent waits on; long names (e.g. an MCP server) are cut on one line.
public struct KindChipView: View {
    let chip: KindChip
    @Environment(\.colorScheme) private var scheme

    public init(chip: KindChip) { self.chip = chip }

    public var body: some View {
        CappedWidth(maxWidth: 160) {
            Badge(tone: tone) {
                HStack(spacing: Tokens.Space.s4) {
                    if let icon = chip.icon {
                        Glyph(icon, size: 9.5)
                    }
                    Text(chip.label()).scaledFont(11, weight: .semibold).lineLimit(1).truncationMode(.tail)
                }
            }
        }
        .fixedSize()
    }

    /// Each kind of call has its own colour in the tokens; the badge makes of it a fill and a word that read in light and in dark.
    private var tone: BadgeTone {
        func pair(_ colors: SchemePair<UInt32>) -> BadgeTone { .color(RGBA(hex: scheme == .dark ? colors.dark : colors.light)) }
        return switch chip.tint {
        case .thought: pair(Tokens.ToolCall.thought)
        case .files: pair(Tokens.ToolCall.files)
        case .shell: pair(Tokens.ToolCall.shell)
        case .mcp: pair(Tokens.ToolCall.mcp)
        case .subagents: pair(Tokens.ToolCall.subagents)
        case .attention: pair(Tokens.Status.attention)
        }
    }
}

/// Proposes at most `maxWidth` even when the parent proposes an unspecified width, so a chip truncates instead of widening the line.
private struct CappedWidth: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let cap = proposal.width.map { min($0, maxWidth) } ?? maxWidth
        return child.sizeThatFits(ProposedViewSize(width: cap, height: proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
