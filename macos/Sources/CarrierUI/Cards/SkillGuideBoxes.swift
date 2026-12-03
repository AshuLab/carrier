import CarrierCore
import SwiftUI

/// The three boxes of a stage's first step: what Carrier gives the agent, what the person's skill does (the box the person writes, with the accent's edge and a chip that says so) and what Carrier expects back.
/// The boxes are the ones `SkillStage.guideBoxes` makes; each is read aloud as one thing, its title first.
public struct SkillGuideBoxes: View {
    @Environment(\.pieceTheme) private var theme
    let boxes: [SkillGuideBox]

    public init(boxes: [SkillGuideBox]) { self.boxes = boxes }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            ForEach(boxes) { box in
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    HStack(spacing: Tokens.Space.s8) {
                        Text(box.title).scaledFont(12.5, weight: .semibold)
                        if box.written { StatusChip(text: Copy.rolesGuideWritesMark(), tint: theme.accent) }
                    }
                    ForEach(Array(box.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Tokens.Space.s12)
                .settingsCard()
                .overlay { if box.written { RoundedRectangle(cornerRadius: Tokens.Radius.roomy).strokeBorder(theme.accent.opacity(0.6), lineWidth: 1) } }
                .textSelection(.enabled)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
