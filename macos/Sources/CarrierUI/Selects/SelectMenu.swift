import CarrierCore
import SwiftUI

/// A choice among a few words, the one select of the app's rows: the system's own pop-up menu (a `Picker` in the menu style), which in a form is drawn as
/// the Mac draws it, the chosen word at the right with the up and down chevrons in a small circle, and opens the system's menu with its own check. It takes
/// the room of its word: rows no longer give it a width. Each item may have an icon (an image the caller made, one per item), in the menu and on the face. (AppKit's `NSPopUpButton` in its place drew badly in a form; the SwiftUI picker does not.)
public struct SelectMenu: View {
    let items: [String]
    let icons: [Image?]
    @Binding var selection: Int

    public init(items: [String], icons: [Image?] = [], selection: Binding<Int>) { self.items = items; self.icons = icons; self._selection = selection }

    /// An item's words, with its icon when it has one.
    @ViewBuilder private func item(_ index: Int) -> some View {
        if icons.indices.contains(index), let icon = icons[index] {
            Label { Text(items[index]) } icon: { icon }
        } else {
            Text(items[index])
        }
    }
    @Environment(\.settingsForm) private var form

    public var body: some View {
        if form {
            Picker(selection: $selection) {
                ForEach(items.indices, id: \.self) { item($0).tag($0) }
            } label: { EmptyView() }
            // no tint of the theme's: the window's own tint reaches the picker and colors it, and the system's is neutral
            .pickerStyle(.menu).labelsHidden().fixedSize().tint(nil)
        } else {
            // outside a form the system draws a pop-up in a box: the same face by hand (the words and the circle), over the same system menu and check
            Menu {
                Picker(selection: $selection) {
                    ForEach(items.indices, id: \.self) { item($0).tag($0) }
                } label: { EmptyView() }
                .pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: Tokens.Space.s6) {
                    if icons.indices.contains(selection), let icon = icons[selection] { icon.foregroundStyle(.primary) }
                    Text(items.indices.contains(selection) ? items[selection] : (items.first ?? "")).lineLimit(1)
                    SelectChevron()
                }
            }
            .menuStyle(.button).buttonStyle(SelectButtonStyle()).menuIndicator(.hidden).fixedSize()
        }
    }
}
