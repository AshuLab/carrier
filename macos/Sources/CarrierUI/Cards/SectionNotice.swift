import CarrierCore
import SwiftUI

/// What a screen, a card of the home or a list of results says when something it would show is hidden, with the button or buttons that bring it back: one line of text
/// and a button for each cause, which the person presses to set what is the cause. `compact` stacks the buttons under the text, for a card (and under each other when they do not fit side by side).
public struct SectionNotice: View {
    public struct Button {
        let title: String
        let action: () -> Void

        public init(_ title: String, action: @escaping () -> Void) { (self.title, self.action) = (title, action) }
    }

    let icon: AppIcon
    let text: String
    let buttons: [Button]
    var compact = false

    public init(icon: AppIcon, text: String, buttons: [Button], compact: Bool = false) { (self.icon, self.text, self.buttons, self.compact) = (icon, text, buttons, compact) }

    private var buttonViews: some View {
        ForEach(buttons, id: \.title) { button in
            SwiftUI.Button(button.title, action: button.action).buttonStyle(SecondaryCapsuleButtonStyle()).controlSize(.small).fixedSize()
        }
    }

    public var body: some View {
        let line = HStack(spacing: Tokens.Space.s12) {
            Glyph(icon, size: 14).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(text).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        let actions = HStack(spacing: Tokens.Space.s8) { buttonViews }
        Group {
            if compact {
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    line
                    // two causes can have buttons too wide for a card side by side (Spanish): they stack
                    ViewThatFits(in: .horizontal) {
                        actions
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) { buttonViews }
                    }
                }
            } else {
                HStack(spacing: Tokens.Space.s12) { line; Spacer(minLength: Tokens.Space.s8); actions }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
