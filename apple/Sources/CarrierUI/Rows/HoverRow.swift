#if os(macOS)
import CarrierCore
import SwiftUI

/// A row that is a button: it takes a faint fill under the pointer, or `fill` when it is the chosen one.
public struct HoverRow<Content: View>: View {
    let action: () -> Void
    var fill: Color?
    @ViewBuilder let content: (Bool) -> Content

    public init(
        action: @escaping () -> Void,
        fill: Color? = nil,
        @ViewBuilder content: @escaping (Bool) -> Content
    ) {
        self.action = action
        self.fill = fill
        self.content = content
    }
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    public var body: some View {
        Button(action: action) {
            content(hovering && enabled).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(fill ?? (hovering && enabled ? Color.secondary.opacity(0.14) : .clear)))
        .onHover { hovering = $0 }
    }
}

/// A choice in a small popover's list: its words, and a check on the chosen one. Its fill under the pointer reaches past the words, which stay
/// in line with what is above and below.
public struct CheckRow: View {
    let title: String
    let chosen: Bool
    let action: () -> Void

    public init(_ title: String, chosen: Bool, action: @escaping () -> Void) { (self.title, self.chosen, self.action) = (title, chosen, action) }

    public var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer(minLength: Tokens.Space.none)
                if chosen { Glyph(.check) }
            }
            .padding(.horizontal, Tokens.Space.s6).padding(.vertical, Tokens.Space.s3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.carrier(.bare))
        .padding(.horizontal, -Tokens.Space.s6)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
#endif
