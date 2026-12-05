import CarrierCore
import SwiftUI

/// What a page is made of: its groups, as a native `Form` where the page is one (`SettingsPage.usesForm`) and a column of cards elsewhere. A page
/// with many controls gives `reset`: the toolbar's menu runs it after asking.
public struct SettingsPageBody<Content: View>: View {
    var reset: (() -> Void)?
    /// What the Reset of this screen alone does, for a page that has screens.
    var section: (() -> Void)?
    @ViewBuilder var content: Content

    public init(reset: (() -> Void)? = nil, section: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.reset = reset; self.section = section; self.content = content()
    }
    @Environment(\.settingsForm) private var form
    @Environment(\.settingsReset) private var resetter
    @State private var owner = UUID()

    public var body: some View {
        Group {
            if form {
                Form { content }.formStyle(.grouped).scrollContentBackground(.hidden)
            } else {
                VStack(alignment: .leading, spacing: Tokens.Space.s12) { content }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear { if let reset { resetter?.set(owner, reset, section: section) } }
        .onDisappear { resetter?.clear(owner) }
    }
}
