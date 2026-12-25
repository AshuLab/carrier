import SwiftUI

/// `SelectMenu` over a value: the choices as (value, title) pairs, the one chosen bound as the value itself. A stored value that is not on the
/// list shows the first choice, as the pages already read an unknown value as their default.
public struct ChoicePopUp<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    let icons: [Image?]
    let groups: Set<Int>
    let action: SelectMenu.Action?
    let capsule: CGFloat?
    @Binding var selection: Value

    public init(
        label: String,
        options: [(value: Value, title: String)],
        icons: [Image?] = [],
        groups: Set<Int> = [],
        action: SelectMenu.Action? = nil,
        capsule: CGFloat? = nil,
        selection: Binding<Value>
    ) {
        self.label = label
        self.options = options
        self.icons = icons
        self.groups = groups
        self.action = action
        self.capsule = capsule
        self._selection = selection
    }

    public var body: some View {
        SelectMenu(
            items: options.map(\.title), icons: icons, groups: groups, action: action, capsule: capsule,
            selection: Binding(
                get: { options.firstIndex { $0.value == selection } ?? 0 },
                set: { selection = options[$0].value }
            )
        )
        .accessibilityLabel(label)
    }
}
