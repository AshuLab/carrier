import CarrierCore
import SwiftUI

/// The frame of what a stopped epic asks: its mark, title and line, over the content. Minimized it is one line; with no `minimize` it always shows whole, as on a phone, where it is part of the page.
public struct AskFrame<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: AppIcon
    let minimized: Bool
    let minimize: ((Bool) -> Void)?
    let content: Content

    public init(title: String, subtitle: String, icon: AppIcon, minimized: Bool = false, minimize: ((Bool) -> Void)? = nil, @ViewBuilder content: () -> Content) {
        (self.title, self.subtitle, self.icon, self.minimized, self.minimize) = (title, subtitle, icon, minimized, minimize)
        self.content = content()
    }

    public var body: some View {
        Group {
            if minimized { line } else { full }
        }
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.attention.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.panel).strokeBorder(Color.attention.opacity(0.3), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var line: some View {
        Button { minimize?(false) } label: {
            HStack(spacing: Tokens.Space.s10) {
                Glyph(icon, size: 14, bold: true).foregroundStyle(Color.attention).accessibilityHidden(true)
                Text(title).scaledFont(13, weight: .semibold).lineLimit(1)
                Spacer(minLength: Tokens.Space.s8)
                Glyph(.chevronUp, size: 12).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Tokens.Space.s12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.chatApprovalShow(title: title))
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(alignment: .top, spacing: Tokens.Space.s10) {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(title).scaledFont(14, weight: .semibold).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(subtitle).scaledFont(11).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if let minimize { IconButton(icon: .chevronDown, name: Copy.chatApprovalMinimize(), size: .mini) { minimize(true) } }
            }
            content
        }
        .padding(Tokens.Space.s12)
        #if os(macOS)
        .onExitCommand { minimize?(true) }
        #endif
    }
}
