import CarrierCore
import SwiftUI

/// A choice among a few words, the one select of the app's rows: the system's own pop-up menu (a `Picker` in the menu style), which in a form is drawn as
/// the Mac draws it, the chosen word at the right with the up and down chevrons in a small circle, and opens the system's menu with its own check. It takes
/// the room of its word: rows no longer give it a width. Each item may have an icon (an image the caller made, one per item), in the menu and on the face. (AppKit's `NSPopUpButton` in its place drew badly in a form; the SwiftUI picker does not.)
public struct SelectMenu: View {
    /// An item after the choices, under a line: it does something (Add Remote Host…) and is never the chosen one. Only a select outside a form has it.
    public struct Action {
        let title: String
        let icon: Image?
        let perform: () -> Void

        public init(title: String, icon: Image? = nil, perform: @escaping () -> Void) { self.title = title; self.icon = icon; self.perform = perform }
    }

    let items: [String]
    let icons: [Image?]
    /// The items a new group starts at: a line over each.
    let groups: Set<Int>
    let action: Action?
    /// Outside a form, the face is a glass capsule of this height, the whole of it the button: a select beside a large field.
    let capsule: CGFloat?
    @Binding var selection: Int

    public init(items: [String], icons: [Image?] = [], groups: Set<Int> = [], action: Action? = nil, capsule: CGFloat? = nil, selection: Binding<Int>) {
        self.items = items; self.icons = icons; self.groups = groups; self.action = action; self.capsule = capsule; self._selection = selection
    }

    /// An item's words, with its icon when it has one.
    @ViewBuilder private func item(_ index: Int) -> some View {
        if icons.indices.contains(index), let icon = icons[index] {
            Label { Text(items[index]) } icon: { icon }
        } else {
            Text(items[index])
        }
    }
    private var choices: some View {
        ForEach(items.indices, id: \.self) { index in
            if groups.contains(index) { Divider() }
            item(index).tag(index)
        }
    }
    @Environment(\.settingsForm) private var form

    public var body: some View {
        if form {
            Picker(selection: $selection) {
                choices
            } label: { EmptyView() }
            // no tint of the theme's: the window's own tint reaches the picker and colors it, and the system's is neutral
            .pickerStyle(.menu).labelsHidden().fixedSize().tint(nil)
        } else {
            // outside a form the system draws a pop-up in a box: the same face by hand (the words and the circle), over the same system menu and check
            Menu {
                Picker(selection: $selection) {
                    choices
                } label: { EmptyView() }
                .pickerStyle(.inline).labelsHidden()
                if let action {
                    Divider()
                    Button(action: action.perform) {
                        if let icon = action.icon { Label { Text(action.title) } icon: { icon } } else { Text(action.title) }
                    }
                }
            } label: {
                HStack(spacing: Tokens.Space.s6) {
                    if icons.indices.contains(selection), let icon = icons[selection] { icon.foregroundStyle(.primary) }
                    Text(items.indices.contains(selection) ? items[selection] : (items.first ?? "")).lineLimit(1)
                    SelectChevron()
                }
            }
            .menuStyle(.button).buttonStyle(SelectButtonStyle(capsule: capsule)).menuIndicator(.hidden).fixedSize()
        }
    }
}
