import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The project's Name field, the title of its page: writes on Return or focus loss, reverts on failure, updates when another process changes `projects.json`, and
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
            .scaledFont(22, weight: .bold)
            .settingsField(focused: $focused)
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
    /// Nil on a page that cannot change the project: the chip is its words alone.
    let remove: (() -> Void)?

    var body: some View {
        Badge {
            HStack(spacing: Tokens.Space.s5) {
                Text(tag).lineLimit(1).truncationMode(.tail)
                if let remove {
                    IconButton(icon: .close, name: Copy.projectsRemoveTag(tag: tag), size: .mini, action: remove).foregroundStyle(.secondary)
                        .tagChipEnd()
                }
            }
        }
    }
}

/// Add tag as one more chip, the shape of `ProjectTagChip`: a field where its words would be and, where its cross is, a round button that adds what was typed. Return does the same.
struct ProjectAddTagChip: View {
    @Binding var text: String
    let submit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Badge {
            HStack(spacing: Tokens.Space.s5) {
                // the text gives the chip the width of what is typed (or of the prompt while it is empty), so the field grows with the tag
                // (a tag longer than 28 characters scrolls inside the field instead of growing the chip past the window). It also draws the
                // words at rest: AppKit draws a field's text a point lower at rest than while it is edited, so the field draws only while focused.
                Text(String((text.isEmpty ? Copy.projectsAddTag() : text).prefix(28))).lineLimit(1).fixedSize()
                    .foregroundStyle(text.isEmpty ? AnyShapeStyle(.placeholder) : focused ? AnyShapeStyle(.clear) : AnyShapeStyle(.foreground))
                    .accessibilityHidden(true)
                    .overlay {
                        TextField("", text: $text)
                            .textFieldStyle(.plain)
                            .autocorrectionDisabled()
                            .focused($focused)
                            .foregroundStyle(focused ? AnyShapeStyle(.foreground) : AnyShapeStyle(.clear))
                            .accessibilityLabel(Copy.projectsAddTag())
                            .onSubmit(submit)
                    }
                IconButton(icon: .check, name: Copy.projectsAddTag(), size: .mini, action: submit)
                    .foregroundStyle(.primary)
                    .tagChipEnd()
            }
        }
    }
}

private extension View {
    /// The round button at the end of a tag chip keeps the same air to the right as above and below it: the capsule's own side padding is for words.
    func tagChipEnd() -> some View { padding(.trailing, -Tokens.Space.s6) }
}

/// The Auto cell of an icon picker (the terminal list's): what Auto looks like for this row, and the choice that puts it back.
struct IconPickerAuto {
    let name: String
    let glyph: AnyView
    let choose: () -> Void
}

/// A set of named colours the icon popover can offer: all its cases, each with the bright step of its swatch and the step a glyph is drawn in. `ProjectColor` (eight) is a project's and a terminal's;
/// `HostColor` (15) is a host's.
protocol IconPickerColor: CaseIterable, Hashable {
    func title(bundle: Bundle?, locale: Locale) -> String
    var swatch: Color { get }
    var textColor: Color { get }
}

extension ProjectColor: IconPickerColor {}
extension HostColor: IconPickerColor {}

/// The Change… popover for a project's icon: eight colours (15 for a host, by the `Hue` type it is given), 24 marks and Choose image…, matching `AccountEditor`'s 30 pt grid.
/// The terminal list's Change Icon & Color… is the same popover with an Auto cell, its own image shown as a cell, its own words for the upload,
/// no colours for a terminal that wears its group's, and the reason an upload was refused.
struct ProjectIconPopover<Hue: IconPickerColor>: View {
    let selectedColor: Hue?
    let selectedMark: AppIcon?
    let hasImage: Bool
    let setColor: (Hue?) -> Void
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
    /// The marks it offers: a project's twenty-four, or fewer for a thing that has its own set (a host's).
    var marks = projectIconMarks
    /// What each mark is called, for its tooltip and VoiceOver.
    var markName: (AppIcon) -> String = { projectMarkTitle($0) }
    /// Whether an image can be uploaded: a host's icon is only from its built-in set.
    var allowsImage = true
    /// The words of a first color cell with no color (a dashed circle, on while `selectedColor` is nil), for what wears none until one is given (a host).
    var colorAuto: String?

    /// How many cells the color grid draws: the no-color cell when it has one, then every color of `Hue`.
    var colorCells: Int { (colorAuto == nil ? 0 : 1) + Hue.allCases.count }

    // computed: a generic type has no stored statics
    private static var tile: CGFloat { 30 }
    private static var gap: CGFloat { 8 }
    private static var columns: Int { 8 }
    private static var gridWidth: CGFloat { CGFloat(columns) * tile + CGFloat(columns - 1) * gap }
    private var grid: [GridItem] { Array(repeating: GridItem(.fixed(Self.tile), spacing: Self.gap), count: Self.columns) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            if showsColor { colors }
            if marks.isEmpty == false || auto != nil {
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
                        ForEach(marks, id: \.self) { choice in
                            let on = hasImage == false && selectedMark == choice
                            cell(on: on, name: markName(choice), action: { setMark(on ? nil : choice) }) { Glyph(choice, size: 15).foregroundStyle(tint) }
                        }
                    }
                }
            }
            if allowsImage {
                SettingsDivider()
                Button(action: chooseImage) {
                    Label(chooseImageTitle, icon: .photo).labelStyle(.titleAndIcon)
                }
                .buttonStyle(CarrierButtonStyle())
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
                    Button(Copy.projectsReset(), action: reset).buttonStyle(CarrierButtonStyle(.ghost)).scaledFont(11)
                }
            }
            LazyVGrid(columns: grid, alignment: .leading, spacing: Self.gap) {
                if let colorAuto {
                    Button { setColor(nil) } label: {
                        Circle().strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                            .frame(width: 20, height: 20).padding(Tokens.Space.s5)
                            .overlay(Circle().strokeBorder(Color.primary, lineWidth: 2).opacity(selectedColor == nil ? 1 : 0))
                            .frame(width: Self.tile, height: Self.tile)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(colorAuto).accessibilityLabel(colorAuto).accessibilityAddTraits(selectedColor == nil ? .isSelected : [])
                }
                ForEach(Array(Hue.allCases), id: \.self) { choice in
                    let on = (auto != nil || hasImage == false) && selectedColor == choice
                    let name = choice.title(bundle: nil, locale: .current)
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
