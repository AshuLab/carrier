import CarrierCore
import SwiftUI

/// A screen a card of a page's home opens: the page's own body (its groups, and the Reset of the toolbar's menu) under the screen's name and line, which the window's toolbar
/// shows in place of the page's. Its way back is the toolbar's, which the screen puts there.
public struct SectionScreen<Content: View>: View {
    let title: String
    let detail: String
    var reset: (() -> Void)?
    @ViewBuilder var content: Content

    public init(title: String, detail: String, reset: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        (self.title, self.detail, self.reset, self.content) = (title, detail, reset, content())
    }

    public var body: some View {
        SettingsPageBody(reset: reset) { content }
            .preference(key: SettingsTitleKey.self, value: SettingsTitle(text: title, subtitle: detail))
    }
}
