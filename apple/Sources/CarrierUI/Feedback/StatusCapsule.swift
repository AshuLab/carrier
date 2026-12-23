import CarrierCore
import SwiftUI

/// The glass pill over a screen that says how it stands: being read, a server that does not answer, something that needs the person.
public struct StatusCapsule: View {
    private let text: String
    private let busy: Bool
    private let warning: Bool
    private let action: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ text: String, busy: Bool = false, warning: Bool = false, action: (() -> Void)? = nil) {
        (self.text, self.busy, self.warning, self.action) = (text, busy, warning, action)
    }

    public var body: some View {
        if let action {
            Button(action: action) { pill.frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityHint(Copy.phoneNoticeHint())
        } else {
            pill.frame(minHeight: 44).accessibilityElement(children: .combine)
        }
    }

    private var flat: Color {
        #if os(iOS)
        Color.themeRaised
        #else
        Color.primary.opacity(0.07)
        #endif
    }

    private var pill: some View {
        HStack(spacing: Tokens.Space.s8) {
            if busy {
                ProgressView().controlSize(.small)
            } else {
                Circle().fill(warning ? Color(Tokens.Status.attention) : Color.secondary).frame(width: 8, height: 8).accessibilityHidden(true)
            }
            Text(text).scaledFont(13, weight: .medium).lineLimit(2).multilineTextAlignment(.center).contentTransition(.opacity)
            if action != nil { Glyph(.chevronRight, size: 10).foregroundStyle(.tertiary).accessibilityHidden(true) }
        }
        .padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
        .glassSurface(action == nil ? .regular : .regular.interactive(), flat: flat, in: Capsule())
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: text)
    }
}
