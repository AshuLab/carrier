import CarrierCore
import CarrierUI
import SwiftUI

/// The button beside a stage's title in the Skills group: it opens the stage's sheet, and when the sheet closes the focus comes back to the button.
struct StageInfoButton: View {
    let guide: SkillGuide
    @State private var open = false
    @FocusState private var focused: Bool

    var body: some View {
        IconButton(icon: .info, name: Copy.rolesGuideOpen(stage: guide.title), pressed: open) { open = true }
            .focused($focused)
            .sheet(isPresented: $open, onDismiss: { focused = true }) { SkillGuideSheet(guide: guide).themed() }
    }
}

/// What a stage gives the agent, what the person's skill does and what Carrier expects back: the first of the three steps of a stage's sheet. It only reads and closes (Escape or the close button); Carrier is not asked for anything here.
struct SkillGuideSheet: View {
    let guide: SkillGuide
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(Copy.rolesGuideStep(step: 1, count: 3, name: Copy.rolesGuideFits())).sectionLabel()
                    Text(guide.title).scaledFont(15, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text(guide.detail).scaledFont(12).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                IconButton(icon: .close, name: Copy.rolesGuideClose()) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text(Copy.rolesGuideLead()).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView { SkillGuideBoxes(boxes: guide.boxes) }
        }
        .padding(Tokens.Space.s20)
        .windowSheetSize(maxWidth: 620)
        .accessibilityElement(children: .contain)
    }
}
