import CarrierCore
import CarrierUI
import SwiftUI

/// The Selects of `CarrierUI/` in the states their catalog entries list.
struct PiecesGallerySelects: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            GalleryEntry("SelectMenu", "ChoicePopUp") {
                GalleryState(.normal) { MenuSample(disabled: false) }
                GalleryState(.disabled) { MenuSample(disabled: true) }
                GalleryState(.withIcon) { MenuSample(disabled: false, icons: true) }
            }
            GalleryEntry("SegmentedChoice") {
                GalleryState(.normal) { SegmentSample(icons: false) }
                GalleryState(.withIcon) { SegmentSample(icons: true) }
            }
            GalleryEntry("ValueSlider") {
                GalleryState(.normal) { SliderSample(values: 7, stepped: true) }
                GalleryState(.long) { SliderSample(values: 33, stepped: true) }
                GalleryState(.plain) { SliderSample(values: 0, stepped: false) }
            }
            GalleryEntry("ThemeTile") {
                GalleryState(.normal) { ThemeTileSample(theme: .ocean) }
                GalleryState(.plain) { ThemeTileSample(theme: .carrier) }
            }
            GalleryEntry("ThemeGallery") {
                GalleryState(.normal) { ThemeGallerySample(count: Theme.allCases.count, chosen: 1) }
                GalleryState(.long) { ThemeGallerySample(count: 40, chosen: 0) }
                GalleryState(.atEnd) { ThemeGallerySample(count: 40, chosen: 39) }
                GalleryState(.withLeadingCell) { ThemeGallerySample(count: 0, chosen: 0, leading: true) }
            }
            GalleryEntry("SwatchGrid") {
                GalleryState(.normal) { SwatchGridSample(changed: []) }
                GalleryState(.changes) { SwatchGridSample(changed: [2, 9]) }
            }
            GalleryEntry("SkillPicker", "SkillPickerPanel", "SkillPickerFooter") {
                GalleryState(.normal) { SkillPickerSample(list: PiecesGalleryData.pickerList()) }
                GalleryState(.long) { SkillPickerSample(list: PiecesGalleryData.pickerList(long: true)) }
                GalleryState(.noResults) { SkillPickerSample(list: PiecesGalleryData.pickerList(), query: "/my-new-skill") }
                GalleryState(.empty) { SkillPickerSample(list: .read(SkillListReply(harness: "claude", account: "work", skills: [], approximate: false, at: 0))) }
                GalleryState(.approximate) { SkillPickerSample(list: PiecesGalleryData.pickerList(approximate: true)) }
                GalleryState(.loading) { SkillPickerSample(list: .reading) }
                GalleryState(.failed) { SkillPickerSample(list: .failed) }
                GalleryState(.disabled) { SkillPicker(list: PiecesGalleryData.pickerList(), stage: PiecesGalleryData.pickerStage, which: .publish, label: sample(.label)) { _ in }.disabled(true) }
            }
            GalleryEntry("HostChip", "HostMenu", "HostMenuItem") {
                // the live chip opens its menu under it; the others draw the menu open, over rows it floats above
                GalleryState(.normal) { HostMenuSample(hosts: 3, shown: false) }
                GalleryState(.open) { HostMenuSample(hosts: 3, shown: true) }
                GalleryState(.warning) { HostMenuSample(hosts: 3, unreachable: true, shown: true) }
                GalleryState(.plain) { HostMenuSample(hosts: 1, shown: true) }
                GalleryState(.disabled) { HostMenuSample(hosts: 3, shown: false).disabled(true) }
            }
            GalleryEntry("SelectButtonStyle", "SelectChevron") {
                GalleryState(.normal) { select(disabled: false) }
                GalleryState(.disabled) { select(disabled: true) }
            }
        }
    }

    private func select(disabled: Bool) -> some View {
        Button {} label: { HStack(spacing: Tokens.Space.s6) { Text(sample(.label)); SelectChevron() } }.buttonStyle(SelectButtonStyle()).disabled(disabled)
    }
}

private struct SwatchGridSample: View {
    let changed: Set<Int>
    private let hues: [Color] = [.red, .orange, .yellow, .green, .mint, .teal, .blue, .purple]

    var body: some View {
        SwatchGrid(
            swatches: (0..<16).map { .init(id: "swatch-\($0)", name: "\($0)", color: hues[$0 % 8].opacity($0 < 8 ? 1 : 0.6), changed: changed.contains($0)) }, columns: 8
        ) { index in
            Text(sample(.label) + " " + "\(index)").scaledFont(12).padding(Tokens.Space.s12)
        }
        .frame(width: 320)
    }
}

/// The choices of a select are the caller's, and so is the one chosen.
private func choices() -> [(value: Int, title: String)] { [(0, sample(.choiceOne)), (1, sample(.choiceTwo)), (2, sample(.choiceThree))] }

private struct MenuSample: View {
    let disabled: Bool
    var icons = false
    @Environment(\.pieceTheme) private var theme
    @State private var index = 0
    @State private var value = 0

    var body: some View {
        HStack(spacing: Tokens.Space.s16) {
            SelectMenu(items: choices().map(\.title), icons: marks, selection: $index)
            ChoicePopUp(label: sample(.label), options: choices(), icons: marks, selection: $value)
        }
        .disabled(disabled)
    }

    /// One image per choice, made by the caller, as the Remote Hosts sheet makes its icons.
    private var marks: [Image?] {
        icons ? [AppIcon.code, .clock, .archive].map { Image(nsImage: IconImages.inline($0, side: 14, set: theme.iconSet, weight: theme.iconWeight)).renderingMode(.template) } : []
    }
}

private struct SegmentSample: View {
    let icons: Bool
    @State private var value = 0

    var body: some View {
        let marks: [AppIcon] = [.code, .clock, .archive]
        SegmentedChoice(options: choices().map { (value: $0.value, title: $0.title, icon: icons ? marks[$0.value] : nil) }, selection: $value)
    }
}

/// A slider of 7 values (it marks each), of 33 (it marks none) and one that moves smoothly.
private struct SliderSample: View {
    let values: Int
    let stepped: Bool
    @State private var value = 2.0

    var body: some View {
        ValueSlider(
            value: $value, range: 0...(stepped ? Double(values - 1) : 100), step: stepped ? 1 : nil,
            shown: String(Int(value.rounded())), name: sample(.label), spoken: String(Int(value.rounded()))
        )
        .frame(width: 240)
    }
}

/// A theme's tile in the scheme the gallery shows (its Light and Dark switch sets the colour scheme of what it draws), at the width a cell of the theme gallery gets.
private struct ThemeTileSample: View {
    let theme: Theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View { ThemeTile(theme: theme, scheme: colorScheme == .dark ? .dark : .light).frame(width: 190) }
}

private struct ThemeGallerySample: View {
    let count: Int
    /// The terminal's gallery: a first cell that draws a theme under the words "Same as the app".
    let leading: Bool
    @State private var chosen: Int

    init(count: Int, chosen: Int, leading: Bool = false) {
        self.count = count
        self.leading = leading
        self._chosen = State(initialValue: chosen)
    }

    var body: some View {
        let cells = leading ? terminalThemeCells(app: .ocean, stored: nil).cells : PiecesGalleryData.themeCells(count: count)
        // wider than a column of states, so three columns and half of the next one are not squeezed
        ThemeGallery(cells: cells, chosen: cells[chosen].id) { id in chosen = cells.firstIndex { $0.id == id } ?? chosen }.frame(width: 640)
    }
}

/// The picker's panel drawn open, as a popover draws it, for an engine that can create a skill (its New skill and Create rows): the live picker is the first sample of each state's button, and the panel filters and moves with the keyboard as it does there.
private struct SkillPickerSample: View {
    let list: SkillListState
    var query = ""

    /// the foot of a list that was read: whose it is, how many skills and when, with Refresh; none for a list that is being read or could not be
    private var footer: SkillPickerFooter? {
        guard case .read = list else { return nil }
        return SkillPickerFooter(line: SkillListLine(list).text, refreshing: false) {}
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            SkillPicker(list: list, stage: PiecesGalleryData.pickerStage, which: .publish, label: sample(.label), create: { _ in }, footer: footer) { _ in }
            SkillPickerPanel(list: list, stage: PiecesGalleryData.pickerStage, which: .publish, query: query, footer: footer, create: { _ in }) { _ in }
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        }
    }
}

/// The chip with its menu: the live chip opens it with `.hostMenu`; `shown` draws the menu open as it floats over rows, so it can be seen without a click.
/// The icons are made by the caller, as the Remote Hosts sheet makes its host icons.
private struct HostMenuSample: View {
    let hosts: Int
    var unreachable = false
    let shown: Bool
    @Environment(\.pieceTheme) private var theme
    @State private var open = false
    @State private var chosen = "0"

    private var items: [HostMenuItem] {
        let icons: [AppIcon] = [.code, .clock, .archive]
        let titles = [sample(.account), sample(.group), sample(.row)]
        return (0..<hosts).map { index in
            let down = unreachable && index == hosts - 1
            return HostMenuItem(
                id: "\(index)", icon: Image(nsImage: IconImages.inline(icons[index], side: 15, set: theme.iconSet, weight: theme.iconWeight)).renderingMode(.template),
                title: titles[index], detail: down ? sample(.problem) : sample(.tag), isEnabled: down == false)
        }
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: Tokens.Space.s8) {
            HostChip(icon: items[0].icon, name: items.first { $0.id == chosen }?.title ?? sample(.account), isOpen: shown || open) { open.toggle() }
                .hostMenu(isPresented: $open, label: sample(.label), items: items, chosen: chosen, addTitle: sample(.action), choose: { chosen = $0 }, add: {})
                .zIndex(1)
            if shown {
                ZStack(alignment: .top) {
                    // what the menu floats over: rows of a list, so the glass has something to blur
                    VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                        ForEach(0..<6, id: \.self) { _ in Text(sample(.detail)).scaledFont(12).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .frame(width: 280, alignment: .leading)
                    HostMenu(label: sample(.label), items: items, chosen: chosen, addTitle: sample(.action), choose: { chosen = $0 }, add: {}, dismiss: {})
                }
            }
        }
        .frame(width: 280, alignment: .trailing)
    }
}
