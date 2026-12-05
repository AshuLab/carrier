import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The project's Name field: writes on Return or focus loss, reverts on failure, updates when another process changes `projects.json`, and
/// clears `name` (falling back to the folder's name) when emptied.
struct ProjectNameField: View {
    let stored: String
    let prompt: String
    let commit: (String) async -> Bool
    @State private var draft: String
    @FocusState private var focused: Bool

    init(stored: String, prompt: String, commit: @escaping (String) async -> Bool) {
        self.stored = stored
        self.prompt = prompt
        self.commit = commit
        _draft = State(initialValue: stored)
    }

    var body: some View {
        TextField("", text: $draft, prompt: Text(prompt))
            .settingsField(width: settingsSelectWidth, focused: $focused)
            .onSubmit(save)
            .onChange(of: focused) { _, now in if now == false { save() } }
            .onChange(of: stored) { _, now in if focused == false { draft = now } }
            .onDisappear(perform: save)
            .accessibilityLabel(Copy.projectsName())
    }

    private func save() {
        let next = normalizedProjectName(draft) ?? ""
        let current = normalizedProjectName(stored) ?? ""
        if next == current {
            draft = current
            return
        }
        let written = draft
        Task {
            if await commit(written) {
                draft = next
            } else {
                draft = stored
            }
        }
    }
}

/// A tag capsule with a cross button to remove it.
struct ProjectTagChip: View {
    let tag: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s5) {
            Text(tag).scaledFont(12, weight: .medium).lineLimit(1).truncationMode(.tail)
            Button(action: remove) {
                Glyph(.close, size: 9, bold: true).foregroundStyle(.secondary)
                    .frame(width: 16, height: 16).background(Circle().fill(Color.primary.opacity(0.12))).contentShape(Circle())
            }
            .buttonStyle(.plain).help(Copy.projectsRemoveTag(tag: tag)).accessibilityLabel(Copy.projectsRemoveTagLabel(tag: tag))
        }
        .padding(.leading, Tokens.Space.s10).padding(.trailing, Tokens.Space.s5).padding(.vertical, Tokens.Space.s3)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
    }
}

/// The Auto cell of an icon picker (the terminal list's): what Auto looks like for this row, and the choice that puts it back.
struct IconPickerAuto {
    let name: String
    let glyph: AnyView
    let choose: () -> Void
}

/// The Change… popover for a project's icon: eight colours, 24 marks and Choose image…, matching `AccountEditor`'s 30 pt grid.
/// The terminal list's Change Icon & Color… is the same popover with an Auto cell, its own image shown as a cell, its own words for the upload,
/// no colours for a terminal that wears its group's, and the reason an upload was refused.
struct ProjectIconPopover: View {
    let selectedColor: ProjectColor?
    let selectedMark: AppIcon?
    let hasImage: Bool
    let setColor: (ProjectColor?) -> Void
    let setMark: (AppIcon?) -> Void
    let chooseImage: () -> Void
    let reset: () -> Void
    var showsColor = true
    var auto: IconPickerAuto?
    /// The uploaded image, drawn as the chosen cell after Auto.
    var image: NSImage?
    var chooseImageTitle = Copy.projectsChooseImage()
    var note: String?
    var problem: String?
    /// False when the picture cannot be set (a server that is not this Mac): the button is left out and `note` says why.
    var canChooseImage = true

    private static let tile: CGFloat = 30, gap: CGFloat = 8, columns = 8
    private static let gridWidth = CGFloat(columns) * tile + CGFloat(columns - 1) * gap
    private var grid: [GridItem] { Array(repeating: GridItem(.fixed(Self.tile), spacing: Self.gap), count: Self.columns) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            if showsColor { colors }
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                Text(Copy.projectsMark()).sectionLabel()
                let tint = (hasImage ? nil : selectedColor)?.textColor ?? Color.primary
                LazyVGrid(columns: grid, alignment: .leading, spacing: Self.gap) {
                    if let auto {
                        let on = hasImage == false && selectedMark == nil
                        cell(on: on, name: auto.name, action: auto.choose) { auto.glyph }
                    }
                    if let image {
                        cell(on: true, name: Copy.terminalIconImage(), action: {}) {
                            Image(nsImage: image).resizable().scaledToFit().frame(width: 18, height: 18)
                                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tiny))
                        }
                    }
                    ForEach(projectIconMarks, id: \.self) { choice in
                        let on = hasImage == false && selectedMark == choice
                        cell(on: on, name: projectMarkTitle(choice), action: { setMark(on ? nil : choice) }) { Glyph(choice, size: 15).foregroundStyle(tint) }
                    }
                }
            }
            SettingsDivider()
            if canChooseImage {
                Button(action: chooseImage) {
                    Label(chooseImageTitle, icon: .photo).labelStyle(.titleAndIcon)
                }
                .buttonStyle(SecondaryCapsuleButtonStyle())
                .controlSize(.small)
            }
            if let note { Text(note).scaledFont(11).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true) }
            if let problem { ProblemLine(text: problem, size: 11) }
        }
        .frame(width: Self.gridWidth, alignment: .leading)
    }

    private var colors: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack {
                Text(Copy.projectsColor()).sectionLabel()
                Spacer(minLength: 8)
                if auto == nil, selectedColor != nil || selectedMark != nil || hasImage {
                    Button(Copy.projectsReset(), action: reset).buttonStyle(HoverTextButtonStyle(tint: nil)).scaledFont(11)
                }
            }
            LazyVGrid(columns: grid, alignment: .leading, spacing: Self.gap) {
                ForEach(ProjectColor.allCases, id: \.self) { choice in
                    let on = (auto != nil || hasImage == false) && selectedColor == choice
                    let name = choice.title()
                    Button { setColor(on ? nil : choice) } label: {
                        Circle().fill(choice.swatch)
                            .frame(width: 20, height: 20).padding(Tokens.Space.s5)
                            .overlay(Circle().strokeBorder(Color.primary, lineWidth: 2).opacity(on ? 1 : 0))
                            .frame(width: Self.tile, height: Self.tile)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    /// The cells take the chosen colour, so the marks and the colour read as one; with none chosen they are a plain grey a little stronger than the popover's.
    private var cellFill: Color {
        (hasImage ? nil : selectedColor)?.swatch.opacity(0.3) ?? Color.primary.opacity(0.14)
    }

    private func cell<Content: View>(on: Bool, name: String, action: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            content()
                .frame(width: Self.tile, height: Self.tile)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(cellFill))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(.tint, lineWidth: on ? 2 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
