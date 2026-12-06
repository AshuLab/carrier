import CarrierCore
import SwiftUI

/// A group of a tab: a small uppercase title over a card of rows, or a section of a native `Form`. `footer` is the longer word about the whole
/// group, under it, so a row's own line can stay short. `card: false` leaves the content on the panel's own background, for content that is
/// cards itself (the statistics' figures).
public struct SettingsGroup<Content: View, Accessory: View>: View {
    var id: String?
    let title: String
    var footer: String?
    var card: Bool
    /// A mark before the title (a host's icon over its projects); set with `icon`.
    var titleIcon: Image?
    /// An action under the card, outside it and before the footer (Add Remote Host under its list); set with `below`.
    var action: AnyView?
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    public init(
        id: String? = nil,
        title: String,
        footer: String? = nil,
        card: Bool = true,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.id = id
        self.title = title
        self.footer = footer
        self.card = card
        self.accessory = accessory()
        self.content = content()
    }
    @Environment(\.settingsForm) private var form

    /// The title, with its mark when it has one.
    private var titleLabel: some View {
        HStack(spacing: Tokens.Space.s6) {
            if let titleIcon { titleIcon.accessibilityHidden(true) }
            Text(title)
        }
    }

    public var body: some View {
        if form && card == false {
            // A grouped form draws its own container behind a section's rows, and a row cannot clear it: the content goes in the header, which is outside it.
            Section {
            } header: {
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    if title.isEmpty == false {
                        HStack {
                            titleLabel
                            Spacer(minLength: 8)
                            accessory
                        }
                    }
                    // the header insets its content by ~10 pt at each side, which the title keeps and the content, as wide as a card, gives back
                    content.environment(\.settingsGroup, id ?? "").padding(.horizontal, -Tokens.Space.s10)
                }
                .padding(.bottom, Tokens.Space.s20) // the room to what comes under it, which the section's own gap does not give
                .settingsAnchored(id, group: id)
            } footer: {
                if action != nil || footer != nil {
                    VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                        if let action { action }
                        if let footer { Text(footer) }
                    }
                }
            }
        } else if form {
            Section {
                content.environment(\.settingsGroup, id ?? "")
            } header: {
                if title.isEmpty == false {
                    HStack {
                        titleLabel
                        Spacer(minLength: 8)
                        accessory
                    }
                    .settingsAnchored(id, group: id)
                }
            } footer: {
                if action != nil || footer != nil {
                    VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                        if let action { action }
                        if let footer { Text(footer) }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                if title.isEmpty == false {
                    HStack {
                        titleLabel.sectionLabel()
                        Spacer(minLength: 8)
                        accessory
                    }
                    .padding(.leading, Tokens.Space.s14).padding(.top, Tokens.Space.s8)
                }
                Group {
                    if card { SettingsTabCard { content } } else { content }
                }
                .environment(\.settingsGroup, id ?? "")
                if let action { action.padding(.horizontal, Tokens.Space.s4) }
                if let footer { Text(footer).scaledFont(11).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s14) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .settingsAnchored(id, group: id)
        }
    }
}

extension SettingsGroup {
    /// The group with a mark before its title: whose the rows are (a host's icon over its projects).
    public func icon(_ image: Image?) -> SettingsGroup {
        var copy = self
        copy.titleIcon = image
        return copy
    }

    /// The group with `action` under its card, outside the grid: a button that adds a row to the list above it, before the footer.
    public func below<Action: View>(@ViewBuilder _ action: () -> Action) -> SettingsGroup {
        var copy = self
        copy.action = AnyView(action())
        return copy
    }
}

extension SettingsGroup where Accessory == EmptyView {
    public init(id: String? = nil, title: String, footer: String? = nil, card: Bool = true, @ViewBuilder content: () -> Content) {
        self.init(id: id, title: title, footer: footer, card: card, accessory: { EmptyView() }, content: content)
    }
}
