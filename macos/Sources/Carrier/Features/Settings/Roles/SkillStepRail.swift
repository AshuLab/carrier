import CarrierCore
import CarrierUI
import SwiftUI

/// The three steps of a new skill as one strip: a number (a check once it is done), the step's name and a line, the step the person is on in the accent's tint. A step that is done goes back when pressed; the others only say where the person is.
struct SkillStepRail: View {
    @Environment(\.pieceTheme) private var theme
    /// 1, 2 or 3
    let current: Int
    let back: (Int) -> Void

    private let steps: [(name: String, caption: String)] = [
        (Copy.rolesGuideFits(), Copy.rolesNewStepCaption(which: .fits)),
        (Copy.rolesNewStepName(which: .write), Copy.rolesNewStepCaption(which: .write)),
        (Copy.rolesNewStepName(which: .create), Copy.rolesNewStepCaption(which: .create)),
    ]

    var body: some View {
        HStack(spacing: Tokens.Space.none) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index > 0 { SettingsDivider(vertical: true) }
                segment(number: index + 1, name: step.name, caption: step.caption)
            }
        }
        .settingsCard()
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.roomy))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func segment(number: Int, name: String, caption: String) -> some View {
        let done = number < current
        let face = HStack(alignment: .top, spacing: Tokens.Space.s10) {
            mark(number: number, done: done)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(name).scaledFont(13, weight: .semibold).foregroundStyle(number > current ? .secondary : .primary)
                Text(caption).scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(number == current ? theme.accent.opacity(0.16) : Color.clear)
        .contentShape(Rectangle())
        let spoken = Copy.rolesNewStepSpoken(step: number, count: 3, name: name, state: done ? .done : number == current ? .current : .todo)
        if done {
            Button { back(number) } label: { face }.buttonStyle(.plain).accessibilityLabel(spoken)
        } else {
            face.accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(number == current ? .isSelected : [])
        }
    }

    private func mark(number: Int, done: Bool) -> some View {
        ZStack {
            Circle().fill(done ? Color.green : number == current ? theme.accent : Color.secondary.opacity(0.18))
            if done { Glyph(.check, size: 11, bold: true).foregroundStyle(.white) } else {
                Text("\(number)").scaledFont(11, weight: .bold).foregroundStyle(number == current ? Color.white : Color.secondary)
            }
        }
        .frame(width: 22, height: 22)
    }
}
