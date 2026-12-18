#if os(macOS)
import CarrierCore
import SwiftUI

public struct NavigationRow<Trailing: View>: View {
    var id: String?
    let title: String
    let detail: String
    let leading: AnyView?
    /// What is wrong, in words: it takes the place of the detail, in orange (`SettingsTabRow.problem`).
    var problem: String?
    /// The first row of a card has no line above it (a page that is not a form).
    var first = false
    /// A third line in mono for what the row is (a path), and a small control beside the title (chips): `SettingsTabRow`'s.
    var note: String?
    var titleAccessory: AnyView?
    let action: () -> Void
    @ViewBuilder let trailing: Trailing

    public init<Leading: View>(id: String? = nil, title: String, detail: String, leading: Leading, first: Bool = false, problem: String? = nil, note: String? = nil, titleAccessory: AnyView? = nil, action: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.id = id
        self.title = title
        self.detail = detail
        self.first = first
        self.problem = problem
        self.note = note
        self.titleAccessory = titleAccessory
        self.leading = AnyView(leading)
        self.action = action
        self.trailing = trailing()
    }

    public init(id: String? = nil, title: String, detail: String, first: Bool = false, problem: String? = nil, note: String? = nil, titleAccessory: AnyView? = nil, action: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.id = id
        self.title = title
        self.detail = detail
        self.first = first
        self.problem = problem
        self.note = note
        self.titleAccessory = titleAccessory
        self.leading = nil
        self.action = action
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            SettingsTabRow(id: id, title: title, detail: detail, first: first, note: note, problem: problem, leading: leading, titleAccessory: titleAccessory) {
                HStack(spacing: Tokens.Space.s10) {
                    trailing
                    Glyph(.chevronRight, size: 13, bold: true).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
