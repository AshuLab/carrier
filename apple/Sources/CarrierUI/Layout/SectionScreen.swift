import CarrierCore
import SwiftUI

/// A screen a card of a page's home opens: the page's own body (its groups, and the Resets of the toolbar's menu) under the screen's name and line, which the window's toolbar
/// shows in place of the page's. Its way back is the toolbar's, which the screen puts there. `reset` is the page's Reset and `restore` the screen's own, both in the toolbar's menu:
/// the screen has no button of its own for them.
public struct SectionScreen<Content: View>: View {
    let title: String
    let detail: String
    var reset: (() -> Void)?
    let restore: () -> Void
    @ViewBuilder var content: Content

    public init(title: String, detail: String, reset: (() -> Void)? = nil, restore: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        (self.title, self.detail, self.reset, self.restore, self.content) = (title, detail, reset, restore, content())
    }

    public var body: some View {
        rows.preference(key: SettingsTitleKey.self, value: SettingsTitle(text: title, subtitle: detail))
    }

    private var rows: some View {
        SettingsPageBody(reset: reset, section: restore) { content }
    }
}
