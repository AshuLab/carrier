#if os(macOS)
import CarrierCore
import SwiftUI

/// The rows of a subsection that most people never touch, folded under one line at its end: closed until opened, and opened in place, so the rows above do not move. The
/// page keeps whether it is open for as long as the page lives (`FineTuningState`); VoiceOver reads it as expanded or collapsed. The line and the rows are siblings, not one
/// view that holds them, so in a form each is a row of its own and the page can scroll to one by its identifier (a form scrolls only to a row).
public struct FineTuning<Content: View>: View {
    @Binding var isOpen: Bool
    @ViewBuilder var content: Content

    public init(isOpen: Binding<Bool>, @ViewBuilder content: () -> Content) { (_isOpen, self.content) = (isOpen, content()) }

    public var body: some View {
        Group {
            Button {
                isOpen.toggle()
            } label: {
                HStack(spacing: Tokens.Space.s6) {
                    Glyph(.chevronRight, size: 11, bold: true).foregroundStyle(.secondary).rotationEffect(.degrees(isOpen ? 90 : 0)).accessibilityHidden(true)
                    Text(Copy.pieceFineTuning()).scaledFont(12, weight: .medium).foregroundStyle(.secondary)
                    Spacer(minLength: Tokens.Space.none)
                }
                .padding(.vertical, Tokens.Space.s8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? Copy.pieceExpanded() : Copy.pieceCollapsed())
            if isOpen { content }
        }
    }
}
#endif
