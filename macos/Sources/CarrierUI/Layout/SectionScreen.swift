import CarrierCore
import SwiftUI

/// A screen a card of a page's home opens: the page's own body (its groups, and the Reset of the toolbar's menu) under the screen's name and line, which the window's toolbar
/// shows in place of the page's. Its way back is the toolbar's, which the screen puts there. `restore` is the footer every screen ends with, at the end of what scrolls: a line about what
/// the "Restore section" button does and the button at its right, disabled while `enabled` is false. `pinned` is a `PinnedPreview` (or nothing) above the groups, outside what scrolls: the page must be a form,
/// which scrolls by itself under it.
public struct SectionScreen<Content: View, Pinned: View>: View {
    let title: String
    let detail: String
    var reset: (() -> Void)?
    let restore: (enabled: Bool, action: () -> Void)
    @ViewBuilder var pinned: Pinned
    @ViewBuilder var content: Content

    public init(
        title: String, detail: String, reset: (() -> Void)? = nil, restore: (enabled: Bool, action: () -> Void), @ViewBuilder pinned: () -> Pinned,
        @ViewBuilder content: () -> Content
    ) {
        (self.title, self.detail, self.reset, self.restore, self.pinned, self.content) = (title, detail, reset, restore, pinned(), content())
    }

    public var body: some View {
        VStack(spacing: Tokens.Space.none) {
            pinned
            rows
        }
        .preference(key: SettingsTitleKey.self, value: SettingsTitle(text: title, subtitle: detail))
    }

    private var rows: some View {
        SettingsPageBody(reset: reset) {
            content
            SettingsGroup(title: "", card: false) {
                VStack(spacing: Tokens.Space.s12) {
                    SettingsDivider()
                    HStack(spacing: Tokens.Space.s12) {
                        Text(Copy.pieceRestoreSectionDetail()).scaledFont(11).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Tokens.Space.s8)
                        Button(Copy.pieceRestoreSection(), action: restore.action)
                            .buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).disabled(restore.enabled == false)
                    }
                }
                .padding(.horizontal, Tokens.Space.s10) // as the rows' own text, which the card's padding gives them
            }
        }
    }
}

extension SectionScreen where Pinned == EmptyView {
    public init(title: String, detail: String, reset: (() -> Void)? = nil, restore: (enabled: Bool, action: () -> Void), @ViewBuilder content: () -> Content) {
        self.init(title: title, detail: detail, reset: reset, restore: restore, pinned: { EmptyView() }, content: content)
    }
}
