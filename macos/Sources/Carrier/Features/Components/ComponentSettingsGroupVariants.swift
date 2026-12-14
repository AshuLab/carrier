#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The settings panel's page: a native `Form` as wide as a page of Settings, so margins and controls are the ones the app draws.
/// A tab for each question (what is it made of, what is on its title line, what goes under it, what a row holds), and in it each example under its name and its code.
/// The words say which part they are.
struct ComponentSettingsGroupVariants: View {
    private enum Tab: String, CaseIterable {
        case anatomy = "Anatomy"
        case header = "Title line"
        case under = "Under the card"
        case rows = "Rows"
        case custom = "Custom"
        case long = "Long words"
    }

    @State private var tab = Tab.anatomy
    @State private var on = true
    @State private var choice = false
    @State private var text = ""
    @State private var width: CGFloat = 0

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            SegmentedChoice(options: Tab.allCases.map { (value: $0, title: $0.rawValue, icon: nil) }, selection: $tab)
                .padding(.vertical, Tokens.Space.s12)
            SettingsPageBody {
                switch tab {
                case .anatomy: anatomy
                case .header: header
                case .under: under
                case .rows: rows
                case .custom: custom
                case .long: long
                }
            }
            .environment(\.settingsForm, true)
            // the column of a page of Settings, centered by margins of the form's scroll
            .contentMargins(.horizontal, max(0, (width - 744) / 2), for: .scrollContent)
            // a tab starts at its top
            .id(tab)
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
    }

    // MARK: Tabs

    @ViewBuilder private var anatomy: some View {
        example("All the parts", "title · accessory · rows · footer · .below")
        SettingsGroup(title: sample(.group), footer: sample(.footer), accessory: { accessory }) {
            switchRow(first: true)
            selectRow
        }
        .below { addButton }

        example("The same, when something is wrong", "SettingsTabRow(problem:) · SettingsGroup.problem")
        SettingsGroup(title: sample(.group), footer: sample(.footer)) {
            fieldRow(first: true, problem: sample(.fieldFailed))
            selectRow
        }
        .below { addButton }
        .problem(sample(.saveFailed))
    }

    @ViewBuilder private var header: some View {
        example("Title", "title:")
        SettingsGroup(title: sample(.group)) { switchRow(first: true) }
        example("Title with an icon and an accessory", ".icon · accessory:")
        SettingsGroup(title: sample(.group), accessory: { accessory }) { switchRow(first: true) }
            .icon(Image(systemName: "desktopcomputer"))
        example("No title", "title: \"\"")
        SettingsGroup(title: "") { switchRow(first: true) }
    }

    @ViewBuilder private var under: some View {
        example("Footer", "footer:")
        SettingsGroup(title: sample(.group), footer: sample(.footer)) { selectRow }
        example("Action", ".below")
        SettingsGroup(title: sample(.group)) { selectRow }
            .below { addButton }
        example("Footer and action", "footer: · .below")
        SettingsGroup(title: sample(.group), footer: sample(.footer)) { selectRow }
            .below { addButton }
        example("Action off: the footer says why", ".disabled(true)")
        SettingsGroup(title: sample(.group), footer: sample(.limit)) { selectRow }
            .below { addButton.disabled(true) }
        example("The save failed", ".problem")
        SettingsGroup(title: sample(.group), footer: sample(.footer)) { selectRow }
            .below { addButton }
            .problem(sample(.saveFailed))
    }

    @ViewBuilder private var rows: some View {
        example("One control", "SettingsTabRow: switch · select · field · button · none")
        SettingsGroup(title: sample(.group)) {
            switchRow(first: true)
            selectRow
            fieldRow()
            row { button(sample(.show)) }
            row { EmptyView() }
        }
        example("Wrong value", "SettingsTabRow(problem:)")
        SettingsGroup(title: sample(.group)) { fieldRow(first: true, problem: sample(.fieldFailed)) }
        example("Several controls", "value or state · buttons · switch · delete last")
        SettingsGroup(title: sample(.group)) {
            row(first: true) {
                HStack(spacing: Tokens.Space.s8) {
                    field
                    toggle
                    IconButton(icon: .trash, name: sample(.cancel)) {}
                }
            }
            row {
                HStack(spacing: Tokens.Space.s8) {
                    StatusChip(text: sample(.value), tint: .green)
                    button(sample(.cancel))
                    button(sample(.show))
                }
            }
        }
        example("Something before the words", "leading: · titleAccessory: · note:")
        SettingsGroup(title: sample(.group)) {
            SettingsTabRow(
                title: sample(.row), detail: sample(.rowDetail), first: true, note: "~/projects/carrier", leading: AnyView(tile),
                titleAccessory: AnyView(StatusChip(text: sample(.value), tint: .secondary))
            ) { button(sample(.show)) }
        }
        example("Opens a page", "NavigationRow")
        SettingsGroup(title: sample(.group)) {
            NavigationRow(title: sample(.row), detail: sample(.rowDetail), leading: tile, first: true, action: {}) {
                Text(sample(.value)).scaledFont(12).foregroundStyle(.secondary)
            }
            NavigationRow(title: sample(.row), detail: sample(.rowDetail), action: {}) { EmptyView() }
        }
    }

    @ViewBuilder private var custom: some View {
        example("Wide control under the words", "SettingsStackedRow")
        SettingsGroup(title: sample(.group)) {
            SettingsStackedRow(title: sample(.row), detail: sample(.rowDetail), first: true) {
                TextEditor(text: $text).scaledFont(12, design: .monospaced).scrollContentBackground(.hidden).frame(height: 56).settingsField()
            }
        }
        example("Any view", "content")
        SettingsGroup(title: sample(.group)) { tiles }
        example("Nothing yet", "EmptyStateView (its button replaces .below)")
        SettingsGroup(title: sample(.group)) {
            EmptyStateView(icon: .world, title: sample(.empty), line: sample(.emptyDetail), action: (sample(.add), {}), size: .compact)
        }
        example("Without the card: the content is cards itself", "card: false")
        SettingsGroup(title: sample(.group), card: false) { tiles }
    }

    /// What breaks first: another language, a narrow window or a larger text.
    @ViewBuilder private var long: some View {
        example("Everything long: narrow the window", "title · detail · footer · .below · .problem")
        SettingsGroup(title: sample(.longTitle), footer: sample(.longFooter), accessory: { accessory }) {
            SettingsTabRow(title: sample(.longTitle), detail: sample(.longDetail), first: true) { field }
            SettingsTabRow(title: sample(.longTitle), detail: sample(.longDetail), problem: sample(.longError)) { field }
            SettingsTabRow(title: sample(.row), detail: sample(.longDetail)) { button(sample(.longAdd)) }
        }
        .below { button(sample(.longAdd)) }
        .problem(sample(.longError))
    }

    // MARK: Parts

    /// What the group under it shows, and the code that makes it.
    private func example(_ name: String, _ code: String) -> some View {
        Section {
        } header: {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Divider().padding(.bottom, Tokens.Space.s8)
                Text(name).scaledFont(15, weight: .semibold).foregroundStyle(.primary)
                Text(code).scaledFont(11, design: .monospaced).foregroundStyle(.secondary)
            }
            // apart from the group's own title, which is what comes next
            .padding(.bottom, Tokens.Space.s8)
        }
    }

    private var tiles: some View {
        HStack(spacing: Tokens.Space.s8) {
            ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.primary.opacity(0.07)).frame(height: 56) }
        }
    }
    private var toggle: some View { Toggle(sample(.row), isOn: $on).labelsHidden().toggleStyle(.switch) }
    private var field: some View { TextField("", text: $text, prompt: Text(sample(.value))).accessibilityLabel(sample(.row)).settingsField(width: 210) }
    private var tile: some View { OnboardingTile { Glyph(.world, size: 14) } }
    private var accessory: some View { StatusChip(text: sample(.accessory), tint: .secondary) }
    private var addButton: some View { button(sample(.add)) }
    private var selectRow: some View {
        row { ChoicePopUp(label: sample(.row), options: [(value: false, title: sample(.value)), (value: true, title: sample(.cancel))], selection: $choice) }
    }

    private func row<Control: View>(first: Bool = false, @ViewBuilder control: () -> Control) -> some View {
        SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: first, control: control)
    }
    private func switchRow(first: Bool) -> some View { row(first: first) { toggle } }
    private func fieldRow(first: Bool = false, problem: String? = nil) -> some View {
        SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: first, problem: problem) { field }
    }
    private func button(_ words: String) -> some View { Button(words) {}.buttonStyle(CarrierButtonStyle()) }
}
#endif
