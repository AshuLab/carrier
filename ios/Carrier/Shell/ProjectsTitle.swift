import CarrierUI
import SwiftUI

extension View {
    /// The Projects tab's title: large and heavy on the same row as the search and filter pill at the right, with the line of what a filter keeps under it only while one is on.
    /// The bar is inline and the title is drawn as its leading item, so the pill shares its row; `.navigationTitle` stays for the back button of the pages pushed over it.
    func projectsTitle(_ title: String, subtitle: String? = nil) -> some View { modifier(ProjectsTitle(title: title, subtitle: subtitle)) }
}

private struct ProjectsTitle: ViewModifier {
    let title: String
    let subtitle: String?
    @Environment(\.sideMenu) private var menu

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                SideMenuItem(menu: menu)
                ToolbarItem(placement: .topBarLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.system(size: 34, weight: .heavy)).lineLimit(1).fixedSize()
                        if let subtitle { Text(subtitle).scaledFont(13, weight: .semibold).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
    }
}
