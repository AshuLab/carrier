import CarrierCore
import SwiftUI

public enum EmptyStateActionStyle {
    case secondary
    case accentGlass
}

/// Icon, title and one line, centred in the space it is given; neutral colours.
public struct EmptyStateView: View {
    let icon: AppIcon
    let title: String
    let line: String
    /// An optional button under the line, for a state the person can get out of by themselves.
    let action: (title: String, run: () -> Void)?
    /// A second way out, beside the first or under it when the two do not fit.
    let other: (title: String, run: () -> Void)?
    /// The icon before the button's words.
    let actionIcon: AppIcon?
    let actionStyle: EmptyStateActionStyle
    /// For a state inside a card (a host with no projects): a smaller tile and less room, sized by its content and not by its container.
    let compact: Bool
    /// The colour of the tile's symbol: the quiet grey, or red for a state that is a problem.
    let tint: Color

    public init(
        icon: AppIcon,
        title: String,
        line: String,
        action: (title: String, run: () -> Void)? = nil,
        other: (title: String, run: () -> Void)? = nil,
        actionIcon: AppIcon? = nil,
        actionStyle: EmptyStateActionStyle = .secondary,
        compact: Bool = false,
        tint: Color = .secondary
    ) {
        self.icon = icon
        self.title = title
        self.line = line
        self.action = action
        self.other = other
        self.actionIcon = actionIcon
        self.actionStyle = actionStyle
        self.compact = compact
        self.tint = tint
    }

    public var body: some View {
        VStack(spacing: Tokens.Space.s5) {
            Glyph(icon, size: compact ? 20 : 26)
                .foregroundStyle(tint)
                .frame(width: compact ? 40 : 54, height: compact ? 40 : 54)
                .background(RoundedRectangle(cornerRadius: compact ? Tokens.Radius.tile : Tokens.Radius.panel).fill(tint.opacity(0.12)))
                .padding(.bottom, compact ? Tokens.Space.s4 : Tokens.Space.s10)
            Text(title).font(compact ? .subheadline.weight(.semibold) : .headline)
            // wraps to as many lines as it needs, whatever height it is given; never narrower than 200, or the window's smallest size
            // (asked with no width) would be one word a line
            Text(line).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(minWidth: 200, maxWidth: 280)
            if let action {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Space.s8) { buttons(action) }
                    VStack(spacing: Tokens.Space.s8) { buttons(action) }
                }
                .padding(.top, Tokens.Space.s8)
            }
        }
        .padding(compact ? Tokens.Space.s16 : Tokens.Space.s22)
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity)
    }

    @ViewBuilder private func buttons(_ action: (title: String, run: () -> Void)) -> some View {
        switch actionStyle {
        case .secondary:
            Button(action: action.run) {
                if let actionIcon { Label(action.title, icon: actionIcon).labelStyle(.titleAndIcon) } else { Text(action.title) }
            }
            .buttonStyle(SecondaryCapsuleButtonStyle())
        case .accentGlass:
            AccentGlassPillButton(title: action.title, icon: actionIcon, action: action.run)
        }
        if let other { Button(other.title, action: other.run).buttonStyle(SecondaryCapsuleButtonStyle()) }
    }
}

/// An empty state's shape (the tile, a title, a line) while what it will show is still on its way: the spinner takes the symbol's
/// place. It appears after a quarter of a second, so a load that is quick never flashes it.
public struct LoadingStateView: View {
    let title: String
    let line: String

    public init(title: String, line: String) { self.title = title; self.line = line }
    @State private var shown = false

    public var body: some View {
        VStack(spacing: Tokens.Space.s5) {
            ProgressView().controlSize(.regular)
                .frame(width: 54, height: 54)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.secondary.opacity(0.12)))
                .padding(.bottom, Tokens.Space.s10)
            Text(title).font(.headline)
            Text(line).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 280)
        }
        .padding(Tokens.Space.s22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(shown ? 1 : 0)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeIn(duration: 0.2)) { shown = true }
        }
        .accessibilityElement(children: .combine)
    }
}
