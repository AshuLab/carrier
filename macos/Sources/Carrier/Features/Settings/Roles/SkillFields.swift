import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The skill of a stage as a field, with the label of where its name comes from before it: what the file resolves to, which the person types over (`CommitField`); an empty field is the role's default again.
/// With `picks` (the engine announces `skillList` and the role is in the file) it is a picker over the account's skill list instead (`SkillPicker`), which also takes a typed name; a choice is saved as a typed name is.
struct SkillField: View {
    @Environment(\.pieceTheme) private var theme
    let stage: ResolvedStage
    let which: SkillStage
    let label: String
    /// the stage picks from the account's list, whose state is `list` (nil before anything was asked); else it is a text field
    var picks = false
    var list: SkillListState?
    /// whether the list holds the skill, as a dot at the start; nil where there is nothing to say
    var answer: SkillAnswer?
    /// opens the stage's sheet to write a skill (with the name typed, if any); nil where the engine cannot create one
    var create: ((String?) -> Void)?
    let commit: (String) async -> Bool

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            SkillDot(answer: answer)
            StatusChip(text: stage.skill.origin.text(), tint: stage.skill.origin == .solve ? .secondary : theme.accent)
            if picks {
                SkillPicker(list: list, stage: stage, which: which, label: "\(stage.stage.title), \(label)", create: create) { writes in Task { _ = await commit(writes) } }
            } else {
                CommitField(label: "\(stage.stage.title), \(label)", text: stage.typed, width: 160, mono: true, commit: commit)
            }
        }
    }
}

/// Whether the list holds the skill of a stage: one small dot, green found, orange a named skill the list lacks, grey for what cannot be told (an approximate list, a list that could not be read), for a skill that is off and for a Solve
/// default the list lacks, and a ring while the list is read. Why is in its tip and in what VoiceOver reads; with "Tell states apart by shape" on it is the state's symbol in its colour (`Disc`).
struct SkillDot: View {
    let answer: SkillAnswer?

    var body: some View {
        if let answer {
            let text = answer.text()
            Group {
                switch answer.dot {
                case .reading: ProgressView().controlSize(.mini)
                case .green: Disc(color: .green, mark: "", symbol: .check, size: 9)
                case .orange: Disc(color: .orange, mark: "", symbol: .close, size: 9)
                case .grey: Disc(color: .gray, mark: "", symbol: .dots, size: 9)
                }
            }
            .frame(width: 12, height: 12)
            .help(text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
        }
    }
}

/// The last row of a role's Skills group, editable or not: it opens the guide to writing a skill on GitHub. Where the engine can create a skill the row is also the way in to a new one,
/// for each of the role's stages, and the guide is its secondary link.
struct SkillsGuideRow: View {
    /// the stages a skill can be written for, with the titles the group gives them; empty where the engine cannot create one
    var stages: [(stage: SkillStage, title: String)] = []
    var new: (SkillStage) -> Void = { _ in }

    var body: some View {
        SettingsTabRow(id: "skills-guide", title: Copy.rolesSkillsGuideTitle(), detail: Copy.rolesSkillsGuideDetail()) {
            HStack(spacing: Tokens.Space.s8) {
                if stages.isEmpty == false {
                    Menu {
                        ForEach(stages, id: \.stage) { item in
                            Button { new(item.stage) } label: { Label(Copy.rolesSkillsNewFor(stage: item.title), icon: .plus).labelStyle(.titleAndIcon) }
                        }
                    } label: { Label(Copy.rolesPickerNew(), icon: .plus).labelStyle(.titleAndIcon) }
                        .menuStyle(.button).buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).fixedSize()
                }
                guide
            }
        }
    }

    @ViewBuilder private var guide: some View {
        let open = Button { if let url = browserURL(skillGuideURL) { NSWorkspace.shared.open(url) } } label: { Label(Copy.rolesSkillsGuideButton(), icon: .externalLink).labelStyle(.titleAndIcon) }
        if stages.isEmpty { open.buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small) } else { open.buttonStyle(HoverTextButtonStyle(tint: nil)) }
    }
}

/// The skill of a stage as a value for an engine that cannot change it: its name in the box of a field, with the label of where the name comes from before it and, first, the dot of the list's answer.
struct SkillValue: View {
    @Environment(\.pieceTheme) private var theme
    let stage: ResolvedStage
    var answer: SkillAnswer?

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            SkillDot(answer: answer)
            Group {
                StatusChip(text: stage.skill.origin.text(), tint: stage.skill.origin == .solve ? .secondary : theme.accent)
                Text(stage.shown()).scaledFont(11.5, design: .monospaced).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled).help(stage.shown()) // a namespaced name is longer than the box: the whole of it in the tip, and it can be copied
                    .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5).frame(width: 124, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(Color.primary.opacity(0.06)))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Copy.rolesSkill())
            .accessibilityValue(stage.spoken())
        }
    }
}
