import CarrierCore
import SwiftUI

/// The three groups of a stage's first step, each a group of Settings (a small title over a card of lines): what Carrier gives the agent (In), what the person's skill does (the one the person writes, with the accent's edge and a chip that says so)
/// and what Carrier expects back (Out). They are the ones `SkillStage.guideBoxes` makes; each is read aloud as one thing, its title first.
public struct SkillGuideBoxes: View {
    @Environment(\.pieceTheme) private var theme
    let boxes: [SkillGuideBox]

    public init(boxes: [SkillGuideBox]) { self.boxes = boxes }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s20) {
            ForEach(boxes) { box in
                SettingsGroup(title: box.title, card: false, accessory: { chip(box) }) {
                    SettingsTabCard { lines(box) }
                        .overlay { if box.written { RoundedRectangle(cornerRadius: Tokens.Radius.roomy).strokeBorder(theme.accent.opacity(0.6), lineWidth: 1) } }
                        .textSelection(.enabled)
                        .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func chip(_ box: SkillGuideBox) -> some View {
        switch box.kind {
        case .gives: StatusChip(text: Copy.rolesGuideIn(), tint: .secondary)
        case .writes: StatusChip(text: Copy.rolesGuideWritesMark(), tint: theme.accent)
        case .expects: StatusChip(text: Copy.rolesGuideOut(), tint: .secondary)
        }
    }

    private func lines(_ box: SkillGuideBox) -> some View {
        VStack(spacing: Tokens.Space.none) {
            ForEach(Array(box.lines.enumerated()), id: \.offset) { index, line in
                if index > 0 { SettingsDivider() }
                Text(line).scaledFont(13).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, Tokens.Space.s10)
            }
        }
    }
}
